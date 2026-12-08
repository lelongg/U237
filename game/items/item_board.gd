class_name ItemBoard
extends Node3D

signal character_notice(character: Character, text: String)
signal item_found(character: Character, id: StringName)

const GROUP := &"item_board"
const AMULET := &"amulet"
const MAYOR_SEAL := &"mayor_seal"
const HERBS := &"herbs"
const CHALK := &"chalk"
const ITEMS := {
	AMULET: ["Amulette de sel", "elle vous sauvera d'une attaque du Rongeur."],
	MAYOR_SEAL: ["Sceau du bourgmestre", "votre voix comptera double au prochain conseil."],
	HERBS: ["Herbes fumantes", "30 s sans empreintes, invisible à la vision thermique."],
	CHALK: ["Craie", "marquez une porte d'une croix que tous verront au matin."],
}
const WEIGHTS := {AMULET: 2, MAYOR_SEAL: 2, HERBS: 3, CHALK: 3}
const USE_LABELS := {HERBS: "Herbes fumantes (U)", CHALK: "Marquer la porte (U)"}
const SEARCH_LABEL := "Fouiller (T)"
const NOTHING := "Vous fouillez : rien ici."
const FOUND := "Vous trouvez : %s. Secret et à usage unique : %s"
const FULL := "Vous trouvez : %s, mais vos poches sont pleines."
const SAVED := "L'amulette de sel s'effrite : le Rongeur vous a manqué !"
const MISSED := "Votre proie a survécu : une amulette de sel l'a protégée."
const SMOKED := "Vous brûlez les herbes : 30 s sans traces, invisible à la vision thermique."
const SMOKE_GONE := "La fumée des herbes se dissipe."
const CHALKED := "Croix tracée : la porte la portera à l'aube, à la vue de tous."
const SEAL_SPENT := "Votre sceau du bourgmestre a doublé votre voix."
const FRISK := "Fouille de %s : %s."
const FRISK_EMPTY := "rien"
const POCKETS := "Objets : %s"
const MARKER_COLOR := Color(0.55, 1.0, 0.45, 0.9)
const SHEEN_COLOR := Color(1.0, 0.85, 0.5, 1.0)
const SHEEN_SIZE := 1.3

@export var district: District
@export var cycle: DayNightCycle
@export var council: Council
@export var search_seconds := 3.0
@export var search_reach := 1.6
@export var items_per_character := 2
@export var pocket_size := 3
@export var smoke_seconds := 30.0
@export var herbalist_range := 10.0

var spots: Array[Dictionary] = []
var pockets := {}
var found := 0
var searches := 0
var last_frisk := ""
var local_items: Array = []
var disabled_items: Array = []

var _searching := {}
var _smoke := {}
var _chalk_pending: Array[HouseDoor] = []
var _chalk_shown: Array[HouseDoor] = []
var _markers: Array[MeshInstance3D] = []
var _marker_material: StandardMaterial3D
var _sheen: MeshInstance3D


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	if district:
		for spot in district.search_spots:
			spots.append({"kind": spot["kind"], "at": district.to_global(spot["at"]), "item": &""})
	if cycle:
		cycle.phase_changed.connect(_on_phase_changed)
	if council:
		council.verdict_reached.connect(_on_verdict)


func stock(characters: Array[Character], seed_value: int) -> void:
	if not multiplayer.is_server() or spots.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, GROUP])
	var order := range(spots.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	var ids: Array = WEIGHTS.keys().filter(
		func(id: StringName) -> bool: return id not in disabled_items
	)
	var weights := PackedFloat32Array(ids.map(func(id: StringName) -> int: return WEIGHTS[id]))
	for spot in spots:
		spot["item"] = &""
	var count := mini(characters.size() * items_per_character, spots.size())
	if ids.is_empty():
		count = 0
	for i in count:
		spots[order[i]]["item"] = ids[rng.rand_weighted(weights)]


func place(kind: String, id: String, nth := 0) -> void:
	spots[_spot_index(kind, nth)]["item"] = StringName(id)


func give(character_name: String, id: String) -> void:
	var key := String(_character(StringName(character_name)).name)
	var list: Array = pockets.get(key, [])
	list.append(StringName(id))
	pockets[key] = list


func is_searching(character: Character) -> bool:
	return _searching.has(character)


func spot_position(index: int) -> Vector3:
	return spots[index]["at"]


func random_spot_near(character: Character, rng: RandomNumberGenerator, radius: float) -> int:
	var near: Array[int] = []
	for i in spots.size():
		var at: Vector3 = spots[i]["at"]
		if at.distance_to(character.global_position) <= radius:
			near.append(i)
	return near[rng.randi() % near.size()] if not near.is_empty() else -1


func move_to_door(character_name: String) -> void:
	var c := _character(StringName(character_name))
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	var door := board.door_of(c)
	var inside := board.home_of(c)
	var out := Vector3(door.x - inside.x, 0, door.z - inside.z).normalized()
	var at := door + out * 2.0
	c.teleport(at.x, at.y + 1.0, at.z)
	_look_at(c, at, inside)


func move_to_spot(character_name: String, kind: String, nth := 0) -> void:
	var c := _character(StringName(character_name))
	var at: Vector3 = spots[_spot_index(kind, nth)]["at"]
	var map := get_world_3d().navigation_map
	var stand := at
	for step in 16:
		var angle := TAU * step / 16.0
		var wanted := at + Vector3(sin(angle), 0, cos(angle)) * 1.0
		wanted.y = floorf(at.y)
		var point := NavigationServer3D.map_get_closest_point(map, wanted)
		if Vector2(point.x - wanted.x, point.z - wanted.z).length() < 0.15:
			stand = point
			break
	c.teleport(stand.x, stand.y + 1.0, stand.z)
	_look_at(c, stand, at)


func _look_at(c: Character, from: Vector3, point: Vector3) -> void:
	var yaw := atan2(from.x - point.x, from.z - point.z)
	c.facing = yaw
	var input := c.get_node_or_null("PlayerInput") as PlayerInput
	if input:
		input.set_yaw(yaw)


func _spot_index(kind: String, nth := 0) -> int:
	for i in spots.size():
		if spots[i]["kind"] == kind:
			if nth == 0:
				return i
			nth -= 1
	return -1


func _items_of(character: Character) -> Array:
	return pockets.get(String(character.name), [])


func has_item(character: Character, id: StringName) -> bool:
	return _items_of(character).has(id)


func nearest_spot(character: Character) -> int:
	var best := -1
	var best_distance := search_reach
	var feet := character.feet_position()
	for i in spots.size():
		var at: Vector3 = spots[i]["at"]
		if absf(at.y - feet.y) > 1.5:
			continue
		var d := Vector2(at.x - feet.x, at.z - feet.z).length()
		if d <= best_distance:
			best = i
			best_distance = d
	return best


func spot_distance(character: Character) -> float:
	var spot := nearest_spot(character)
	if spot < 0:
		return INF
	var at: Vector3 = spots[spot]["at"]
	var feet := character.feet_position()
	return Vector2(at.x - feet.x, at.z - feet.z).length()


func _search_label(character: Character) -> String:
	return SEARCH_LABEL if _can_search(character) else ""


func start_search(character: Character, spot := -1) -> void:
	if not multiplayer.is_server() or not _can_search(character, spot >= 0):
		return
	if spot < 0:
		spot = nearest_spot(character)
	character.face(spots[spot]["at"])
	_searching[character] = {"left": search_seconds, "spot": spot}
	character.frozen = true
	searches += 1
	ActionFeedback.send(get_tree(), &"search", character)
	_crouch(character, true)


func use_item(character: Character, id: StringName) -> void:
	if not multiplayer.is_server() or not _can_use(character, id):
		return
	_take(character, id)
	match id:
		HERBS:
			_smoke[character] = smoke_seconds
			character.smoked = true
			ActionFeedback.send(get_tree(), &"herbs", character)
			character_notice.emit(character, SMOKED)
		CHALK:
			var door := HouseDoor.nearest(get_tree(), character)
			_chalk_pending.append(door)
			ActionFeedback.send(get_tree(), &"chalk", character)
			character_notice.emit(character, CHALKED)


func protect(attacker: Character, victim: Character) -> bool:
	if not has_item(victim, AMULET):
		return false
	_take(victim, AMULET)
	ActionFeedback.send(get_tree(), &"amulet", attacker, victim)
	character_notice.emit(victim, SAVED)
	character_notice.emit(attacker, MISSED)
	return true


func frisk(guard: Character, target: Character) -> void:
	var names: Array[String] = []
	for id: StringName in _items_of(target):
		names.append(ITEMS[id][0])
	var listed := ", ".join(names) if not names.is_empty() else FRISK_EMPTY
	last_frisk = listed
	character_notice.emit(guard, FRISK % [target.display_name, listed])


func _vote_weights() -> Dictionary:
	var weights := {}
	for key: String in pockets:
		if (pockets[key] as Array).has(MAYOR_SEAL):
			weights[StringName(key)] = 2
	return weights


func summary(character: Character) -> String:
	var names: Array[String] = []
	for id: StringName in _items_of(character):
		names.append(ITEMS[id][0])
	return POCKETS % ", ".join(names) if not names.is_empty() else ""


func hud_state(character: Character) -> Dictionary:
	var usable: Array = []
	for id: StringName in USE_LABELS:
		if _can_use(character, id):
			usable.append([String(id), USE_LABELS[id]])
	var names: Array = _items_of(character).map(func(id: StringName) -> String: return ITEMS[id][0])
	var state := {"search": _search_label(character), "usable": usable, "pockets": names}
	if _searching.has(character):
		state["searching_at"] = spots[_searching[character]["spot"]]["at"]
	if character.has_upgrade(&"apothecary_herbalist") and character.alive:
		var seen: Array = []
		for spot in spots:
			var at: Vector3 = spot["at"]
			if spot["item"] != &"" and at.distance_to(character.global_position) <= herbalist_range:
				seen.append(at)
		state["item_spots"] = seen
	return state


func show_local(state: Dictionary) -> void:
	local_items = state.get("pockets", [])
	_show_sheen(state.get("searching_at", null))
	var seen: Array = state.get("item_spots", [])
	while _markers.size() < seen.size():
		_markers.append(_marker())
	for i in _markers.size():
		_markers[i].visible = i < seen.size()
		if i < seen.size():
			_markers[i].global_position = seen[i] + Vector3.UP * 0.35
			var pulse := 1.0 + 0.2 * sin(Time.get_ticks_msec() / 160.0)
			_markers[i].scale = Vector3.ONE * pulse


func dump_state() -> Dictionary:
	var stocked := {}
	for spot in spots:
		if spot["item"] != &"":
			stocked[String(spot["item"])] = stocked.get(String(spot["item"]), 0) + 1
	var markers := 0
	for marker in _markers:
		markers += 1 if marker.visible else 0
	return {
		"spots": spots.size(),
		"first_barrel": _spot_index("street_barrel"),
		"first_pallet": _spot_index("pallet"),
		"stocked": stocked,
		"stocked_count": stocked.values().reduce(func(a: int, b: int) -> int: return a + b, 0),
		"pockets": _pocket_names(),
		"found": found,
		"last_frisk": last_frisk,
		"searches": searches,
		"searching": _searching.size(),
		"smoked": _smoke.size(),
		"chalk_pending": _chalk_pending.size(),
		"chalk_shown": _chalk_shown.size(),
		"markers": markers,
		"sheen": _sheen != null and _sheen.visible,
		"local_items": local_items,
	}


func _pocket_names() -> Dictionary:
	var names := {}
	for key: String in pockets:
		names[key] = (pockets[key] as Array).map(func(id: StringName) -> String: return String(id))
	return names


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for character: Character in _smoke.keys():
		_smoke[character] -= delta
		if _smoke[character] <= 0.0 or not is_instance_valid(character):
			_smoke.erase(character)
			if is_instance_valid(character):
				character.smoked = false
				character_notice.emit(character, SMOKE_GONE)
	for character: Character in _searching.keys():
		var broken := (
			not is_instance_valid(character)
			or not character.alive
			or not character.frozen
			or character.form != Character.Form.HUMAN
		)
		_searching[character]["left"] -= delta
		if not broken and _searching[character]["left"] > 0.0:
			continue
		var spot: int = _searching[character]["spot"]
		_searching.erase(character)
		if not is_instance_valid(character):
			continue
		if not broken:
			character.frozen = false
			_finish_search(character, spot)
		_crouch(character, false)


func _finish_search(character: Character, spot: int) -> void:
	var id: StringName = spots[spot]["item"]
	if id == &"":
		character_notice.emit(character, NOTHING)
		return
	if _items_of(character).size() >= pocket_size:
		character_notice.emit(character, FULL % ITEMS[id][0])
		return
	spots[spot]["item"] = &""
	give(String(character.name), String(id))
	found += 1
	ActionFeedback.send(get_tree(), &"item_found", character)
	character_notice.emit(character, FOUND % ITEMS[id])
	item_found.emit(character, id)


func _can_search(character: Character, chosen := false) -> bool:
	if character == null or not character.alive or character.frozen or character.hiding:
		return false
	if _searching.has(character) or character.form != Character.Form.HUMAN:
		return false
	if character.chained != Character.Chain.NONE:
		return false
	if cycle and cycle.phase == DayNightCycle.Phase.COUNCIL:
		return false
	return chosen or nearest_spot(character) >= 0


func _can_use(character: Character, id: StringName) -> bool:
	if character == null or not character.alive or not has_item(character, id):
		return false
	if cycle and cycle.phase == DayNightCycle.Phase.COUNCIL:
		return false
	match id:
		HERBS:
			return not character.smoked
		CHALK:
			var door := HouseDoor.nearest(get_tree(), character)
			return door != null and door not in _chalk_pending and not door.chalked
	return false


func _take(character: Character, id: StringName) -> void:
	var list: Array = _items_of(character)
	list.erase(id)


func _on_phase_changed(phase: DayNightCycle.Phase, _day: int) -> void:
	if not multiplayer.is_server():
		return
	for character: Character in _searching.keys():
		if is_instance_valid(character):
			character.frozen = false
			_crouch(character, false)
	_searching.clear()
	if phase == DayNightCycle.Phase.NIGHT:
		for door in _chalk_shown:
			_show_chalk_everywhere(door, false)
		_chalk_shown.clear()
		return
	for door in _chalk_pending:
		_show_chalk_everywhere(door, true)
		_chalk_shown.append(door)
	_chalk_pending.clear()
	if phase == DayNightCycle.Phase.COUNCIL and council:
		council.weights = _vote_weights()


func _on_verdict(_condemned: StringName, _tally: Dictionary) -> void:
	if not multiplayer.is_server() or council == null:
		return
	for voter: StringName in council.weights:
		if council.ballots.has(voter):
			_take_by_name(String(voter), MAYOR_SEAL)
			var c := _character(voter)
			if c:
				character_notice.emit(c, SEAL_SPENT)
	council.weights = {}


func _take_by_name(character_name: String, id: StringName) -> void:
	var list: Array = pockets.get(character_name, [])
	list.erase(id)


func _character(id: StringName) -> Character:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if id == Match.HUMAN_TARGET and node.has_node(^"PlayerInput"):
			return node as Character
		if node.name == id:
			return node as Character
	return null


func _show_chalk_everywhere(door: HouseDoor, on: bool) -> void:
	door.set_chalked(on)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_show_chalk.rpc(door.get_path(), on)


@rpc("authority", "call_remote", "reliable")
func _show_chalk(path: NodePath, on: bool) -> void:
	var door := get_node_or_null(path) as HouseDoor
	if door:
		door.set_chalked(on)


func _crouch(character: Character, on: bool) -> void:
	character.human_visual.crouching = on
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_show_crouch.rpc(character.name, on)


@rpc("authority", "call_remote", "reliable")
func _show_crouch(character_name: StringName, on: bool) -> void:
	var c := _character(character_name)
	if c:
		c.human_visual.crouching = on


func _show_sheen(at: Variant) -> void:
	if at == null:
		if _sheen:
			_sheen.visible = false
		return
	if _sheen == null:
		_sheen = _make_sheen()
	_sheen.visible = true
	_sheen.global_position = (at as Vector3) + Vector3.UP * 0.1
	var t := Time.get_ticks_msec() / 1000.0
	_sheen.scale = Vector3.ONE * (0.85 + 0.15 * sin(t * 6.0))
	var material := _sheen.material_override as StandardMaterial3D
	material.albedo_color.a = 0.45 + 0.3 * sin(t * 9.0)


func _make_sheen() -> MeshInstance3D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.no_depth_test = true
	material.albedo_texture = texture
	material.albedo_color = SHEEN_COLOR
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SHEEN_SIZE
	var sheen := MeshInstance3D.new()
	sheen.name = "SearchSheen"
	sheen.mesh = quad
	sheen.material_override = material
	sheen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheen)
	return sheen


func _marker() -> MeshInstance3D:
	if _marker_material == null:
		_marker_material = StandardMaterial3D.new()
		_marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_marker_material.no_depth_test = true
		_marker_material.albedo_color = MARKER_COLOR
		_marker_material.render_priority = 5
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.radial_segments = 12
	sphere.rings = 6
	sphere.material = _marker_material
	var marker := MeshInstance3D.new()
	marker.name = "ItemMarker"
	marker.mesh = sphere
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	return marker
