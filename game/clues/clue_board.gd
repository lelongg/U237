class_name ClueBoard
extends Node3D

signal character_notice(character: Character, text: String)

const GROUP := &"clue_board"
const BODY := "body"
const MUD := "mud"
const GLOW := "glow"
const POISON := "poison"
const FORCED := "forced"
const MOMENTS := ["en début de nuit", "au milieu de la nuit", "en fin de nuit"]
const FLOOR_OFFSET := 0.88

@export var cycle: DayNightCycle
@export var mud_spacing := 4.0
@export var inspect_radius := 2.5
@export var nights_kept := 2

var night := 0
var dark := false

var _clues: Array[Dictionary] = []
var _last_mud := {}
var _poisoners: Array[Apothecary] = []
var _gates: Array[NightGate] = []
var _unbuilt: Array[Dictionary] = []


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")


func _physics_process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(Carrier.GROUP):
		var carrier := node as Carrier
		if not _last_mud.has(carrier):
			_last_mud[carrier] = Vector3.INF
			carrier.killed.connect(_on_killed)
			carrier.form_changed.connect(_on_form_changed.bind(carrier))
		if carrier.state == Carrier.State.MONSTER:
			_drop_mud(carrier)
	for node in get_tree().get_nodes_in_group(Apothecary.GROUP):
		var apothecary := node as Apothecary
		if apothecary not in _poisoners:
			_poisoners.append(apothecary)
			apothecary.poisoned.connect(_on_poisoned)
	for node in get_tree().get_nodes_in_group(NightGate.GROUP):
		var gate := node as NightGate
		if gate not in _gates:
			_gates.append(gate)
			gate.forced.connect(_on_gate_forced.bind(gate))
	_build_decals()
	_inspect()


func set_phase(phase: DayNightCycle.Phase, day: int) -> void:
	dark = phase == DayNightCycle.Phase.NIGHT
	if not dark:
		return
	night = day
	for clue in _clues.duplicate():
		if clue["night"] <= night - nights_kept:
			clue["node"].queue_free()
			_clues.erase(clue)


func summary(character: Character) -> String:
	var found := _clues.filter(func(c: Dictionary) -> bool: return character in c["found_by"])
	if found.is_empty():
		return ""
	var lines: PackedStringArray = ["Indices trouvés"]
	for clue: Dictionary in found:
		lines.append("• " + clue["text"])
	return "\n".join(lines)


func found_count(character: Character) -> int:
	return _clues.filter(func(c: Dictionary) -> bool: return character in c["found_by"]).size()


func place_at(kind: String, floor_spot: Vector3, heading := 0.0) -> void:
	_add(
		kind,
		floor_spot + Vector3.UP * FLOOR_OFFSET,
		"Indice posé à la main, %s." % _moment(),
		heading
	)


func dump_state() -> Dictionary:
	var state := {
		"total": _clues.size(),
		"found": 0,
		BODY: 0,
		MUD: 0,
		GLOW: 0,
		POISON: 0,
		FORCED: 0,
		"decals": 0,
	}
	for clue in _clues:
		state["decals"] += 1 if clue["node"].has_node("Decals") else 0
		state[clue["kind"]] += 1
		state["found"] += clue["found_by"].size()
	return state


func _on_killed(victim: Character) -> void:
	var title := victim.role_title if victim.role_title else "?"
	_add(
		BODY,
		victim.global_position,
		"Le Rongeur a tué %s (%s) ici, %s." % [victim.display_name, title, _moment()]
	)


func _on_poisoned(victim: Character) -> void:
	var title := victim.role_title if victim.role_title else "?"
	_add(
		POISON,
		victim.global_position,
		"%s (%s) est mort empoisonné ici, %s." % [victim.display_name, title, _moment()]
	)


func _on_gate_forced(_by: Character, gate: NightGate) -> void:
	_add(
		FORCED,
		gate.global_position + Vector3.UP * FLOOR_OFFSET,
		"Une grille a été forcée ici, %s." % _moment()
	)


func _on_form_changed(form: Character.Form, carrier: Carrier) -> void:
	if not carrier.night:
		return
	var what := (
		"quelqu'un a mué ici"
		if form == Character.Form.MONSTER
		else "quelqu'un a repris forme humaine ici"
	)
	_add(
		GLOW, carrier.character.global_position, "Poussière de Lueur : %s, %s." % [what, _moment()]
	)


func _drop_mud(carrier: Carrier) -> void:
	var pos := carrier.character.global_position
	var last: Vector3 = _last_mud[carrier]
	if last.distance_to(pos) < mud_spacing:
		return
	_last_mud[carrier] = pos
	var motion := carrier.character.velocity
	if last.is_finite():
		motion = pos - last
	var heading := atan2(-motion.x, -motion.z)
	_add(MUD, pos, "Empreintes boueuses du Rongeur, %s." % _moment(), heading)


func _add(kind: String, pos: Vector3, text: String, heading := 0.0) -> void:
	var spot := Vector3(pos.x, pos.y - FLOOR_OFFSET, pos.z)
	_place(kind, spot, night, text, heading)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_place_remote.rpc(kind, spot, night, heading)


@rpc("authority", "call_remote", "reliable")
func _place_remote(kind: String, spot: Vector3, clue_night: int, heading: float) -> void:
	_place(kind, spot, clue_night, "", heading)


func _place(kind: String, spot: Vector3, clue_night: int, text: String, heading: float) -> void:
	var marker := Node3D.new()
	marker.name = kind.capitalize()
	add_child(marker, true)
	marker.global_position = spot
	_unbuilt.append({"kind": kind, "node": marker, "heading": heading})
	_clues.append({"kind": kind, "node": marker, "text": text, "night": clue_night, "found_by": []})


func _build_decals() -> void:
	var space := get_world_3d().direct_space_state
	for entry in _unbuilt:
		if is_instance_valid(entry["node"]):
			ClueDecals.build(entry["kind"], entry["node"], space, entry["heading"])
	_unbuilt.clear()


func _inspect() -> void:
	if dark or not multiplayer.is_server():
		return
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var looker := node as Character
		if not looker.alive or not looker.has_node("PlayerInput"):
			continue
		for clue in _clues:
			if looker in clue["found_by"]:
				continue
			var offset: Vector3 = clue["node"].global_position - looker.global_position
			offset.y = 0
			if offset.length() <= inspect_radius:
				clue["found_by"].append(looker)
				character_notice.emit(looker, "Indice : " + clue["text"])


func _moment() -> String:
	var when := ""
	if cycle and cycle.phase == DayNightCycle.Phase.NIGHT:
		var elapsed := 1.0 - cycle.time_left / cycle.settings.night_seconds
		when = MOMENTS[clampi(int(elapsed * MOMENTS.size()), 0, MOMENTS.size() - 1)]
	return "nuit %d, %s" % [night, when] if when else "nuit %d" % night
