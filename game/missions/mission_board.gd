class_name MissionBoard
extends Node3D

signal character_notice(character: Character, text: String)
signal mission_completed(character: Character)
signal mission_revealed(character: Character, done: bool, text: String)

const GROUP := &"mission_board"
const LANTERN := "lantern"
const WELL := "well"
const STALL := "stall"
const DOOR := "door"
const MUD := "mud"
const PERSON := "person"
const KINDS := {
	"light":
	{"text": "Allumez la lanterne marquée.", "verb": "Allumer", "spot": LANTERN, "dark": false},
	"draw": {"text": "Tirez un seau au puits.", "verb": "Puiser", "spot": WELL, "dark": false},
	"remedy":
	{
		"text": "Déposez un remède devant la porte %s.",
		"verb": "Déposer",
		"spot": DOOR,
		"dark": false,
	},
	"smash":
	{"text": "Crevez la lanterne marquée.", "verb": "Crever", "spot": LANTERN, "dark": true},
	"steal":
	{
		"text": "Volez une fiole à l'atelier de l'Apothicaire.",
		"verb": "Voler",
		"spot": STALL,
		"dark": true,
	},
	"frame":
	{
		"text": "Glissez de fausses empreintes devant la porte %s.",
		"verb": "Glisser",
		"spot": DOOR,
		"dark": true,
	},
	"erase":
	{
		"text": "Effacez les empreintes de boue marquées.",
		"verb": "Effacer",
		"spot": MUD,
		"dark": true,
	},
	"tail":
	{
		"text": "Filez %s pendant 20 s sans vous faire voir.",
		"verb": "",
		"spot": PERSON,
		"dark": true,
	},
}
const VOWELS := ["a", "e", "i", "o", "u", "y", "h", "à", "â", "é", "è", "ê", "î", "ô", "û"]
const CRIER := "Le crieur"
const ALL_DONE := "Cette nuit, chacun a rempli sa mission."
const FAILED := "%s n'a pas rempli sa mission."
const FAILED_MANY := "%s n'ont pas rempli leur mission."
const FAILED_YOU := "Vous n'avez pas rempli votre mission."
const FAILED_WITH_YOU := "%s et vous n'avez pas rempli votre mission."
const TAIL_PROGRESS := " Filature : %d / %d s."
const TAIL_SEEN := "%s vous a vu : la filature reprend de zéro."
const TAIL_LOST := "Votre cible est morte : mission levée."
const STOLEN := "Une fiole a disparu de votre atelier : votre pouvoir est perdu pour cette nuit."
const STOLEN_UNCHARGED := "Une fiole a disparu de votre atelier."
const REMEDY_FOUND := "Quelqu'un a déposé un remède devant votre porte cette nuit."
const REVEAL := "%s montre sa mission de la nuit (%s) : « %s »"
const REVEAL_YOU := "Vous montrez votre mission de la nuit (%s) : « %s »"
const REVEAL_STATE := {true: "remplie", false: "pas remplie"}
const NO_MISSION := "Vous n'aviez pas de mission cette nuit."
const ALREADY_SHOWN := "Vous avez déjà montré votre mission."
const NEAR_HOME := "près de chez %s"
const NEAR_OWN_HOME := "près de chez vous"
const UNDERGROUND := "dans les souterrains"
const UNDERGROUND_Y := -1.5
const BEFORE_DAWN := "à %d:%02d avant l'aube"
const REMEDY_SCENE := preload("res://assets/prop_remedy.gltf")
const REMEDY_SCALE := 1.5
const MARKER_COLOR := Color(0.95, 0.85, 0.45, 0.55)
const MARKER_HEIGHT := 30.0

@export var district: District
@export var clue_board: ClueBoard
@export var cycle: DayNightCycle
@export var stall_position := Vector3(22, 0, 14)
@export var reach := 3.0
@export var steps_needed := 4
@export var min_step_seconds := 0.45
@export var dark_share := 1.0 / 3.0
@export var spot_candidates := 6
@export var tail_seconds := 20.0
@export var tail_range := 10.0

var night := false
var homes := {}

var _missions := {}
var _last_step := {}
var _rng := RandomNumberGenerator.new()
var _marker: MeshInstance3D
var _last_night := {}
var _revealed: Array[Character] = []
var _remedies: Array[Node3D] = []
var _remedy_for: Array[Character] = []
var _forced := {}


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	_marker = _build_marker()
	add_child(_marker)
	_marker.hide()


func assign_homes(characters: Array[Character], seed_value: int) -> void:
	_rng.seed = seed_value
	homes.clear()
	var free: Array = district.homes.duplicate()
	var chosen: Array[Vector3] = []
	var homeless: Array[Character] = []
	for c in characters:
		var role := c.get_node_or_null("Role") as Role
		var own := free.filter(
			func(h: Dictionary) -> bool: return role != null and h["occupant"] == role.role_id
		)
		if own.is_empty():
			homeless.append(c)
			continue
		free.erase(own[0])
		homes[c] = own[0]
		chosen.append(own[0]["inside"])
	for c in homeless:
		if free.is_empty():
			break
		var best := 0
		var best_score := -INF
		for i in free.size():
			var spot: Vector3 = free[i]["inside"]
			var score := _distance_to_set(spot, chosen) + _rng.randf()
			if score > best_score:
				best_score = score
				best = i
		var home: Dictionary = free.pop_at(best)
		homes[c] = home
		chosen.append(home["inside"])


func home_of(character: Character) -> Vector3:
	return homes[character]["inside"] if homes.has(character) else character.global_position


func door_of(character: Character) -> Vector3:
	return homes[character]["door"] if homes.has(character) else character.global_position


func _physics_process(delta: float) -> void:
	if not night or not multiplayer.is_server():
		return
	for c: Character in _missions:
		var mission: Dictionary = _missions[c]
		if mission["kind"] == "tail" and not mission["done"]:
			_tick_tail(c, mission, delta)


func force_kind(character_name: String, kind: String, target_name := "") -> void:
	_forced[character_name] = [kind, target_name]


func send_home(characters: Array[Character]) -> void:
	for c in characters:
		if c.alive and homes.has(c):
			var spot: Vector3 = homes[c]["inside"] + Vector3.UP
			c.teleport(spot.x, spot.y, spot.z)
	for node in get_tree().get_nodes_in_group(HouseDoor.GROUP):
		(node as HouseDoor).set_closed(true)


func deal(characters: Array[Character], seed_value: int) -> void:
	_rng.seed = seed_value
	_missions.clear()
	_last_step.clear()
	_last_night.clear()
	_revealed.clear()
	_remedy_for.clear()
	var living := characters.filter(func(c: Character) -> bool: return c.alive)
	var taken: Array[Vector3] = []
	var has_mud := clue_board != null and not clue_board.mud_positions().is_empty()
	var apothecary := living.any(func(c: Character) -> bool: return _is_apothecary(c))
	for c: Character in _shuffled(living):
		var available := {DOOR: living.size() > 1, PERSON: living.size() > 1, MUD: has_mud}
		available["steal"] = apothecary and not _is_apothecary(c)
		var kind := _pick_kind(available)
		var others := living.filter(func(o: Character) -> bool: return o != c and homes.has(o))
		if _forced.has(String(c.name)):
			var forced: Array = _forced[String(c.name)]
			kind = forced[0]
			if not String(forced[1]).is_empty():
				others = others.filter(
					func(o: Character) -> bool: return String(o.name) == forced[1]
				)
		var choice := _pick_spot(kind, others, taken, home_of(c))
		if choice.is_empty():
			kind = "draw"
			choice = {"at": District.WELL_POSITION}
		if KINDS[kind]["spot"] not in [MUD, PERSON]:
			choice["at"] = _on_navmesh(choice["at"])
		taken.append(choice["at"])
		var info: Dictionary = KINDS[kind]
		var text: String = info["text"]
		if choice.has("target"):
			var who := (choice["target"] as Character).display_name
			text = text % (_of(who) if info["spot"] == DOOR else who)
		_missions[c] = {
			"kind": kind,
			"text": text,
			"verb": info["verb"],
			"at": choice["at"],
			"steps": 0,
			"done": false,
			"target": choice.get("target"),
			"lantern": choice.get("lantern", -1),
			"tailed": 0.0,
		}
		if kind == "light":
			_set_lantern(choice["lantern"], false)
		character_notice.emit(
			c, "Couvre-feu ! Chacun rentre chez soi. Votre mission secrète : " + text
		)


func set_night(value: bool) -> void:
	night = value
	if value:
		for remedy in _remedies:
			if is_instance_valid(remedy):
				remedy.queue_free()
		_remedies.clear()
	elif district:
		for i in district.lantern_lights.size():
			district.set_lantern_lit(i, true)


func dawn(characters: Array[Character]) -> String:
	if _missions.is_empty():
		return ""
	var failed: PackedStringArray = []
	for c in characters:
		if c.alive and _missions.has(c) and not _missions[c]["done"]:
			failed.append(c.display_name)
	for c: Character in _missions:
		_last_night[c] = {"text": _missions[c]["text"], "done": _missions[c]["done"]}
	_revealed.clear()
	for c in _remedy_for:
		if is_instance_valid(c) and c.alive:
			character_notice.emit(c, REMEDY_FOUND)
	_remedy_for.clear()
	_missions.clear()
	if failed.is_empty():
		return ALL_DONE
	if Match.LOCAL_LABEL in failed:
		failed.remove_at(failed.find(Match.LOCAL_LABEL))
		return FAILED_WITH_YOU % ", ".join(failed) if not failed.is_empty() else FAILED_YOU
	if failed.size() == 1:
		return FAILED % failed[0]
	return FAILED_MANY % (", ".join(failed.slice(0, -1)) + " et " + failed[-1])


func reveal(character: Character, only_done := false) -> bool:
	if only_done and not (_last_night.has(character) and _last_night[character]["done"]):
		return false
	if not _last_night.has(character) or not character.alive:
		character_notice.emit(character, NO_MISSION)
		return false
	if character in _revealed:
		character_notice.emit(character, ALREADY_SHOWN)
		return false
	_revealed.append(character)
	var last: Dictionary = _last_night[character]
	mission_revealed.emit(character, last["done"], last["text"])
	return true


func describe_spot(spot: Vector3) -> PackedStringArray:
	return [_place_of(spot), _time_left()]


func _place_of(spot: Vector3) -> String:
	if spot.y < UNDERGROUND_Y:
		return UNDERGROUND
	var best: Character = null
	var best_distance := INF
	for c: Character in homes:
		var distance := Vector2(spot.x, spot.z).distance_to(
			Vector2(homes[c]["door"].x, homes[c]["door"].z)
		)
		if distance < best_distance:
			best = c
			best_distance = distance
	if best == null:
		return ""
	if best.display_name == Match.LOCAL_LABEL:
		return NEAR_OWN_HOME
	return NEAR_HOME % best.display_name


func _time_left() -> String:
	if cycle == null:
		return ""
	var left := ceili(cycle.time_left)
	return BEFORE_DAWN % [left / 60, left % 60]


func mission_of(character: Character) -> Dictionary:
	return _missions.get(character, {})


func in_reach(character: Character) -> bool:
	var mission := mission_of(character)
	if mission.is_empty() or mission["done"] or not night or not character.alive:
		return false
	if character.form != Character.Form.HUMAN:
		return false
	if not character.on_level_of(mission["at"]):
		return false
	var offset: Vector3 = mission["at"] - character.global_position
	offset.y = 0
	return offset.length() <= (tail_range if mission["kind"] == "tail" else reach)


func step(character: Character) -> bool:
	if not in_reach(character) or _missions[character]["kind"] == "tail":
		return false
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if now - _last_step.get(character, -INF) < min_step_seconds:
		return false
	_last_step[character] = now
	var mission: Dictionary = _missions[character]
	mission["steps"] += 1
	ActionFeedback.send(get_tree(), &"mission_step", character)
	if mission["steps"] >= steps_needed:
		_complete(character, mission)
	return true


func complete(character_name: String) -> void:
	for c: Character in _missions:
		if String(c.name) == character_name and not _missions[c]["done"]:
			_complete(c, _missions[c])


func move_to_mission(character_name: String) -> void:
	for c: Character in _missions:
		if String(c.name) == character_name:
			var spot: Vector3 = _missions[c]["at"] + Vector3(0.8, 1, 0)
			c.teleport(spot.x, spot.y, spot.z)


func move_to_door(character_name: String, owner_name: String) -> void:
	var mover: Character = null
	var spot := Vector3.ZERO
	for c: Character in homes:
		if String(c.name) == character_name:
			mover = c
		if String(c.name) == owner_name:
			spot = (homes[c]["door"] as Vector3).lerp(homes[c]["inside"], 0.1) + Vector3.UP
	if mover:
		mover.teleport(spot.x, spot.y, spot.z)


func move_human_to_mission() -> void:
	for c: Character in _missions:
		if c.has_node("PlayerInput"):
			move_to_mission(String(c.name))
			return


func hud_state(character: Character) -> Dictionary:
	var mission := mission_of(character)
	if mission.is_empty() or not night:
		return {}
	var at: Vector3 = mission["at"]
	var text: String = mission["text"]
	if mission["kind"] == "tail" and not mission["done"]:
		text += TAIL_PROGRESS % [int(mission["tailed"]), int(tail_seconds)]
	return {
		"mission": text,
		"mission_done": mission["done"],
		"mission_at": [at.x, at.y, at.z],
		"mission_verb": mission["verb"] if in_reach(character) else "",
		"mission_steps": [mission["steps"], steps_needed],
	}


func show_local(state: Dictionary) -> void:
	var shown: bool = state.has("mission_at") and not state.get("mission_done", false)
	_marker.visible = shown
	if shown:
		var at: Array = state["mission_at"]
		_marker.global_position = Vector3(at[0], at[1] + MARKER_HEIGHT / 2.0, at[2])


func dump_state() -> Dictionary:
	var state := {"night": night, "homes": homes.size(), "marker": _marker.visible}
	state["lanterns_out"] = district.lanterns_out() if district else 0
	state["remedies"] = (
		_remedies.filter(func(r: Node3D) -> bool: return is_instance_valid(r)).size()
	)
	state["revealed"] = _revealed.size()
	state["last_night"] = _last_night.size()
	var doors := get_tree().get_nodes_in_group(HouseDoor.GROUP)
	state["doors"] = doors.size()
	state["open_doors"] = (
		doors.filter(func(d: Node) -> bool: return not (d as HouseDoor).closed).size()
	)
	var debris := 0
	var debris_low := 0.0
	for d: HouseDoor in doors:
		var door_state := d.dump_state()
		if door_state["debris"] > 0:
			debris += door_state["debris"]
			debris_low = door_state["debris_low"]
	state["door_debris"] = debris
	state["door_debris_low"] = debris_low
	var done := 0
	var humans_done := 0
	for c: Character in _missions:
		var m: Dictionary = _missions[c]
		done += 1 if m["done"] else 0
		humans_done += 1 if m["done"] and c.has_node("PlayerInput") else 0
		state[String(c.name)] = {
			"kind": m["kind"],
			"dark": KINDS[m["kind"]]["dark"],
			"steps": m["steps"],
			"done": m["done"],
			"tailed": snappedf(m["tailed"], 0.1),
			"target": String((m["target"] as Character).name) if m["target"] else "",
			"at": [snappedf(m["at"].x, 0.01), snappedf(m["at"].z, 0.01)],
			"distance":
			snappedf(
				Vector2(m["at"].x, m["at"].z).distance_to(
					Vector2(c.global_position.x, c.global_position.z)
				),
				0.1
			),
		}
	state["missions"] = _missions.size()
	state["done"] = done
	state["humans_done"] = humans_done
	return state


func _complete(character: Character, mission: Dictionary) -> void:
	mission["done"] = true
	mission["steps"] = steps_needed
	match mission["kind"]:
		"frame":
			if clue_board:
				clue_board.plant_mud(mission["at"], _rng.randf() * TAU)
		"erase":
			if clue_board:
				clue_board.erase_near(mission["at"])
		"light":
			_set_lantern(mission["lantern"], true)
			Sfx.broadcast_at(&"ignite", mission["at"])
		"smash":
			_set_lantern(mission["lantern"], false)
			Sfx.broadcast_at(&"splinter", mission["at"])
		"steal":
			_steal_vial()
		"remedy":
			_set_remedy(mission["at"], _rng.randf() * TAU)
			if mission["target"]:
				_remedy_for.append(mission["target"])
	character_notice.emit(character, "Mission accomplie.")
	ActionFeedback.send(get_tree(), &"mission_done", character)
	mission_completed.emit(character)


func _pick_kind(available: Dictionary) -> String:
	var dark := _rng.randf() < dark_share
	var pool: Array = KINDS.keys().filter(
		func(k: String) -> bool:
			return (
				KINDS[k]["dark"] == dark
				and available.get(KINDS[k]["spot"], true)
				and available.get(k, true)
			)
	)
	return pool[_rng.randi() % pool.size()]


func _tick_tail(character: Character, mission: Dictionary, delta: float) -> void:
	var target := mission["target"] as Character
	if target == null or not is_instance_valid(target) or not target.alive:
		mission["done"] = true
		character_notice.emit(character, TAIL_LOST)
		return
	mission["at"] = target.feet_position()
	if not in_reach(character):
		return
	if target.can_see(character, tail_range):
		if mission["tailed"] >= 1.0:
			character_notice.emit(character, TAIL_SEEN % target.display_name)
		mission["tailed"] = 0.0
		mission["steps"] = 0
		return
	mission["tailed"] += delta
	mission["steps"] = mini(int(mission["tailed"] / tail_seconds * steps_needed), steps_needed)
	if mission["tailed"] >= tail_seconds:
		_complete(character, mission)


func _is_apothecary(character: Character) -> bool:
	return character.get_node_or_null("Role") is Apothecary


func _steal_vial() -> void:
	for node in get_tree().get_nodes_in_group(Apothecary.GROUP):
		var apothecary := node as Apothecary
		if not apothecary.character.alive:
			continue
		var was_charged := apothecary.charged
		apothecary.charged = false
		character_notice.emit(apothecary.character, STOLEN if was_charged else STOLEN_UNCHARGED)


func _set_lantern(index: int, lit: bool) -> void:
	_show_lantern(index, lit)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_show_lantern.rpc(index, lit)


@rpc("authority", "call_remote", "reliable")
func _show_lantern(index: int, lit: bool) -> void:
	if district:
		district.set_lantern_lit(index, lit)


func _set_remedy(at: Vector3, yaw: float) -> void:
	_show_remedy(at, yaw)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_show_remedy.rpc(at, yaw)


@rpc("authority", "call_remote", "reliable")
func _show_remedy(at: Vector3, yaw: float) -> void:
	var remedy: Node3D = REMEDY_SCENE.instantiate()
	remedy.name = "Remedy"
	add_child(remedy, true)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	remedy.global_position = hit["position"] if hit else at
	remedy.rotation.y = yaw
	remedy.scale = Vector3.ONE * REMEDY_SCALE
	_remedies.append(remedy)


func _pick_spot(kind: String, others: Array, taken: Array[Vector3], home: Vector3) -> Dictionary:
	var options: Array[Dictionary] = []
	match KINDS[kind]["spot"]:
		LANTERN:
			for i in district.lanterns.size():
				var p := district.lanterns[i]
				options.append({"at": Vector3(p.x, 0, p.z), "lantern": i})
		WELL:
			options.append({"at": District.WELL_POSITION})
		STALL:
			options.append({"at": stall_position})
		DOOR:
			for o: Character in others:
				options.append({"at": homes[o]["door"] * Vector3(1, 0, 1), "target": o})
		MUD:
			for p in clue_board.mud_positions():
				options.append({"at": p})
		PERSON:
			for o: Character in others:
				options.append({"at": o.feet_position(), "target": o})
	if KINDS[kind]["spot"] != PERSON:
		options = options.filter(
			func(o: Dictionary) -> bool: return _distance_to_set(o["at"], taken) > reach
		)
	if options.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score := -INF
	for i in mini(spot_candidates, options.size()):
		var option: Dictionary = options[_rng.randi() % options.size()]
		var score: float = (
			_distance_to_set(option["at"], taken) + option["at"].distance_to(home) * 0.5
		)
		if score > best_score:
			best_score = score
			best = option
	return best


static func _of(person: String) -> String:
	return ("d'" if person.left(1).to_lower() in VOWELS else "de ") + person


func _on_navmesh(spot: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return spot
	var snapped := NavigationServer3D.map_get_closest_point(map, spot)
	return Vector3(snapped.x, 0, snapped.z)


func _distance_to_set(spot: Vector3, others: Array[Vector3]) -> float:
	var nearest := 1000.0
	for o in others:
		nearest = minf(nearest, Vector2(spot.x, spot.z).distance_to(Vector2(o.x, o.z)))
	return nearest


func _shuffled(items: Array) -> Array:
	var result := items.duplicate()
	for i in range(result.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap: Variant = result[i]
		result[i] = result[j]
		result[j] = swap
	return result


func _build_marker() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.35
	mesh.bottom_radius = 0.35
	mesh.height = MARKER_HEIGHT
	mesh.radial_segments = 8
	mesh.rings = 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = MARKER_COLOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = material
	var marker := MeshInstance3D.new()
	marker.name = "MissionMarker"
	marker.mesh = mesh
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return marker
