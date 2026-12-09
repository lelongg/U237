class_name ClueBoard
extends Node3D

signal character_notice(character: Character, text: String)

const GROUP := &"clue_board"
const BODY := "body"
const MUD := "mud"
const POISON := "poison"
const KIND_TITLES := {
	BODY: "Corps des victimes", MUD: "Empreintes boueuses", POISON: "Morts empoisonnés"
}
const MOMENTS := ["en début de nuit", "au milieu de la nuit", "en fin de nuit"]
const FLOOR_OFFSET := 0.88
const ERASE_LABEL := "Effacer (G)"
const SUMMARY_LINES := 4

@export var cycle: DayNightCycle
@export var mud_spacing := 4.0
@export var inspect_radius := 2.5
@export var nights_kept := 2
@export var erase_radius := 2.5
@export var erase_seconds := 3.0

var enabled := true
var disabled_kinds: Array = []
var night := 0
var dark := false
var erased := 0

var _clues: Array[Dictionary] = []
var _last_mud := {}
var _poisoners: Array[Apothecary] = []
var _unbuilt: Array[Dictionary] = []
var _erasing := {}


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")


func _physics_process(delta: float) -> void:
	_tick_erasing(delta)
	for node in get_tree().get_nodes_in_group(Carrier.GROUP):
		var carrier := node as Carrier
		if not _last_mud.has(carrier):
			_last_mud[carrier] = Vector3.INF
			carrier.killed.connect(_on_killed)
		if carrier.state == Carrier.State.MONSTER or carrier.muddy_left > 0.0:
			_drop_mud(carrier)
	for node in get_tree().get_nodes_in_group(Apothecary.GROUP):
		var apothecary := node as Apothecary
		if apothecary not in _poisoners:
			_poisoners.append(apothecary)
			apothecary.poisoned.connect(_on_poisoned)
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
	var counts := {}
	for clue: Dictionary in found:
		counts[clue["text"]] = counts.get(clue["text"], 0) + 1
	var texts: Array = counts.keys()
	var lines: PackedStringArray = ["Indices trouvés"]
	if texts.size() > SUMMARY_LINES:
		lines.append("… et %d plus anciens" % (texts.size() - SUMMARY_LINES))
		texts = texts.slice(texts.size() - SUMMARY_LINES)
	for text: String in texts:
		lines.append("• " + text + (" (×%d)" % counts[text] if counts[text] > 1 else ""))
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


func plant_mud(floor_spot: Vector3, heading: float) -> void:
	_add(
		MUD,
		floor_spot + Vector3.UP * FLOOR_OFFSET,
		"Empreintes boueuses du Rongeur, %s." % _moment(),
		heading
	)


func mud_positions() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for clue in _clues:
		if clue["kind"] == MUD and is_instance_valid(clue["node"]):
			spots.append(clue["node"].global_position)
	return spots


func erase_near(pos: Vector3) -> int:
	if not multiplayer.is_server():
		return 0
	var count := _erase_at(pos)
	if count > 0 and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_erase_remote.rpc(pos)
	return count


func dump_state() -> Dictionary:
	var state := {
		"total": _clues.size(),
		"found": 0,
		BODY: 0,
		MUD: 0,
		POISON: 0,
		"decals": 0,
		"erased": erased,
		"erasing": _erasing.size(),
	}
	state["mud_spots"] = []
	for clue in _clues:
		if clue["kind"] == MUD:
			state["mud_spots"].append(Character.vec_to_array(clue["node"].global_position))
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


func _drop_mud(carrier: Carrier) -> void:
	if not carrier.leaves_mud():
		return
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
	if not enabled or kind in disabled_kinds:
		return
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
			if (
				offset.length() <= inspect_radius
				and looker.on_level_of(clue["node"].global_position)
			):
				clue["found_by"].append(looker)
				character_notice.emit(looker, "Indice : " + clue["text"])


func _moment() -> String:
	var when := ""
	if cycle and cycle.phase == DayNightCycle.Phase.NIGHT:
		var elapsed := 1.0 - cycle.time_left / cycle.settings.night_seconds
		when = MOMENTS[clampi(int(elapsed * MOMENTS.size()), 0, MOMENTS.size() - 1)]
	return "nuit %d, %s" % [night, when] if when else "nuit %d" % night


func erase_label(character: Character) -> String:
	return ERASE_LABEL if _can_erase(character) or _erasing.has(character) else ""


func erase_timer(character: Character) -> Array:
	if not _erasing.has(character):
		return []
	return [maxf(0.0, _erasing[character]), erase_seconds, true]


func start_erase(character: Character) -> void:
	if not multiplayer.is_server() or not _can_erase(character):
		return
	_erasing[character] = erase_seconds
	character.frozen = true
	_show_crouch(character.name, true)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_show_crouch.rpc(character.name, true)


func _can_erase(character: Character) -> bool:
	if character == null or not character.alive or character.frozen or _erasing.has(character):
		return false
	if character.chained != Character.Chain.NONE:
		return false
	var carrier := character.get_node_or_null("Carrier") as Carrier
	if carrier == null or carrier.state != Carrier.State.HUMAN:
		return false
	return not _mud_near(character.feet_position()).is_empty()


func _mud_near(pos: Vector3) -> Array[Dictionary]:
	var near: Array[Dictionary] = []
	for clue in _clues:
		if clue["kind"] != MUD:
			continue
		var offset: Vector3 = clue["node"].global_position - pos
		offset.y = 0
		if (
			offset.length() <= erase_radius
			and Character.same_level(pos, clue["node"].global_position)
		):
			near.append(clue)
	return near


func _tick_erasing(delta: float) -> void:
	for character: Character in _erasing.keys():
		var carrier := character.get_node_or_null("Carrier") as Carrier
		var broken := (
			not is_instance_valid(character)
			or not character.alive
			or not character.frozen
			or carrier == null
			or carrier.state != Carrier.State.HUMAN
		)
		_erasing[character] -= delta
		if not broken and _erasing[character] > 0.0:
			continue
		_erasing.erase(character)
		if not is_instance_valid(character):
			continue
		var online := not multiplayer.multiplayer_peer is OfflineMultiplayerPeer
		if not broken:
			character.frozen = false
			var count := _erase_at(character.feet_position())
			character_notice.emit(character, "Vous avez effacé %d empreintes de boue." % count)
			if online:
				_erase_remote.rpc(character.feet_position())
		_show_crouch(character.name, false)
		if online:
			_show_crouch.rpc(character.name, false)


func _erase_at(pos: Vector3) -> int:
	var gone := _mud_near(pos)
	for clue in gone:
		_clues.erase(clue)
		clue["node"].queue_free()
	erased += gone.size()
	return gone.size()


@rpc("authority", "call_remote", "reliable")
func _erase_remote(pos: Vector3) -> void:
	_erase_at(pos)


@rpc("authority", "call_remote", "reliable")
func _show_crouch(character_name: StringName, on: bool) -> void:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.name == character_name:
			c.human_visual.crouching = on
