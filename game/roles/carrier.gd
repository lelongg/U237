class_name Carrier
extends Node

signal witnessed(witness: Character)
signal killed(victim: Character)
signal bit(victim: Character)
signal form_changed(form: Character.Form)
signal trace_dropped(position: Vector3, angle: float)

enum State { HUMAN, MUTATING, MONSTER, REVERTING }

const GROUP := &"carrier"
const TRACE_GROUP := &"monster_trace"
const TRACE_SIZE := 1.0
const TRACE_STRIDE := 0.17
const TRACE_LIFT := 0.02
const TRACE_FADE := 0.25
const TRACE_SHADER := preload("res://roles/monster_trace.gdshader")
const TRACE_ATLAS := preload("res://assets/decals/clue_decals_albedo.png")
const TRACE_CELLS := [&"paw_front", &"paw_hind"]
const WALL_MASK := 1
const REACH_HEIGHT := Vector3(0, 0.5, 0)

const STATE_NAMES := {
	State.HUMAN: "human",
	State.MUTATING: "mutating",
	State.MONSTER: "monster",
	State.REVERTING: "reverting",
}

static var traces_visible := false
static var trace_view_range := 20.0

@export var mutation_seconds := 4.0
@export var fast_mutation_factor := 0.5
@export var witness_range := 12.0
@export var attack_range := 2.0
@export var attack_cooldown := 20.0
@export var trace_spacing := 1.2
@export var trace_lifetime := 40.0
@export var soft_steps_seconds := 10.0
@export var lasting_trace_factor := 2.0
@export var fresh_trace_seconds := 30.0
@export var fresh_trace_glow := 3.0
@export var omen_range := 20.0
@export var muddy_seconds := 60.0
@export var burrow_exit := 0.9

var night := false
var state := State.HUMAN
var witnesses: Array[Character] = []
var kills := 0
var stunned := 0
var exposed_at_dawn := false
var muddy_left := 0.0
var burrows := 0
var burrowed := false
var cooldown_left := 0.0

var attack_timer: Array:
	get:
		if state != State.MONSTER or cooldown_left <= 0.0:
			return []
		return [cooldown_left, attack_cooldown]
var transition_timer: Array:
	get:
		if state != State.MUTATING and state != State.REVERTING:
			return []
		return [maxf(0.0, mutation_duration() - _progress), mutation_duration(), true]

var _progress := 0.0
var _monster_time := 0.0
var _last_trace := Vector3.INF
var _trace_side := 1.0

@onready var character: Character = get_parent()


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	muddy_left = maxf(0.0, muddy_left - delta)
	if state == State.MONSTER:
		_monster_time += delta
		_drop_trace()
		_try_burrow()
	if state != State.MUTATING and state != State.REVERTING:
		return
	if character.chained != Character.Chain.NONE:
		return
	for witness in observers():
		if not witnesses.has(witness):
			witnesses.append(witness)
			witnessed.emit(witness)
	_progress += delta
	character.visual.scale = Vector3.ONE * (1.0 + 0.12 * sin(_progress * 25.0))
	if _progress >= mutation_duration():
		_finish_transition()


func mutation_duration() -> float:
	if character.has_upgrade(&"mue_fast"):
		return mutation_seconds * fast_mutation_factor
	return mutation_seconds


func leaves_mud() -> bool:
	if character.smoked:
		return false
	if muddy_left > 0.0:
		return true
	return not (character.has_upgrade(&"mue_soft_steps") and _monster_time < soft_steps_seconds)


func mark_mud() -> void:
	muddy_left = muddy_seconds


func _try_burrow() -> void:
	if burrowed or not character.has_upgrade(&"mue_burrow"):
		return
	var entry := Ladder.holding(character)
	if entry == null:
		return
	var ladders := character.get_tree().get_nodes_in_group(Ladder.GROUP)
	ladders.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	var exit := ladders[(ladders.find(entry) + 1) % ladders.size()] as Ladder
	if exit == entry:
		return
	burrowed = true
	burrows += 1
	var out := exit.to_global(Vector3(0, 0.1, -burrow_exit))
	character.teleport(out.x, out.y, out.z)


func can_scream() -> bool:
	return state == State.MONSTER and character.alive and character.has_upgrade(&"mue_shout")


func scream() -> bool:
	if not can_scream():
		return false
	Sfx.broadcast(&"scream")
	return true


func stun(seconds: float) -> void:
	if state != State.MONSTER or not character.alive:
		return
	character.frozen = true
	stunned += 1
	await character.get_tree().create_timer(seconds, false).timeout
	if state == State.MONSTER:
		character.frozen = false


func can_mutate() -> bool:
	return (
		night
		and character.alive
		and not character.hiding
		and character.chained == Character.Chain.NONE
		and state == State.HUMAN
	)


func start_mutation() -> void:
	if not can_mutate():
		return
	_begin(State.MUTATING)
	ActionFeedback.send(character.get_tree(), &"mutate_start", character)


func start_revert() -> void:
	if state == State.MONSTER and character.alive and character.chained == Character.Chain.NONE:
		_begin(State.REVERTING)


func toggle_form() -> void:
	if state == State.HUMAN:
		start_mutation()
	elif state == State.MONSTER:
		start_revert()


func end_night() -> void:
	night = false
	burrowed = false
	if state != State.HUMAN and character.alive:
		exposed_at_dawn = true
		character.frozen = false
		character.visual.scale = Vector3.ONE
		state = State.HUMAN
		character.set_form(Character.Form.HUMAN)
		form_changed.emit(character.form)


func is_unmasked() -> bool:
	return not witnesses.is_empty()


func observers() -> Array[Character]:
	var seen_by: Array[Character] = []
	for other in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := other as Character
		if (
			c != character
			and c.alive
			and not c.has_node(^"Carrier")
			and c.can_see(character, witness_range)
		):
			seen_by.append(c)
	return seen_by


func nearest_prey(skip_marked := false) -> Character:
	if state != State.MONSTER or cooldown_left > 0.0 or character.chained != Character.Chain.NONE:
		return null
	var marks := character.get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
	var best: Character = null
	var best_distance := attack_range
	for other in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := other as Character
		if c == character or not c.alive or c.hiding or c.has_node(^"Carrier"):
			continue
		if skip_marked and marks and marks.has_mark(c.name):
			continue
		var d := c.global_position.distance_to(character.global_position)
		if d <= best_distance and _within_reach(c):
			best = c
			best_distance = d
	return best


func _within_reach(c: Character) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(
		character.global_position + REACH_HEIGHT,
		c.global_position + REACH_HEIGHT,
		WALL_MASK,
		[character.get_rid(), c.get_rid()]
	)
	return character.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func attack() -> bool:
	var victim := nearest_prey()
	if victim == null:
		return false
	var items := character.get_tree().get_first_node_in_group(ItemBoard.GROUP) as ItemBoard
	if items and items.protect(character, victim):
		cooldown_left = attack_cooldown
		return true
	victim.die(&"rongeur")
	ActionFeedback.send(character.get_tree(), &"attack", character, victim)
	kills += 1
	cooldown_left = attack_cooldown
	killed.emit(victim)
	return true


func can_bite() -> bool:
	var marks := character.get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
	return marks != null and marks.can_bite(1 if character.has_upgrade(&"mue_second_bite") else 0)


func bite() -> bool:
	if not can_bite():
		return false
	var victim := nearest_prey(true)
	if victim == null:
		return false
	ActionFeedback.send(character.get_tree(), &"bite", character, victim)
	cooldown_left = attack_cooldown
	bit.emit(victim)
	return true


func dump_extra() -> Dictionary:
	return {
		"carrier":
		{
			"state": STATE_NAMES[state],
			"mutation_seconds": mutation_duration(),
			"unmasked": is_unmasked(),
			"witnesses": witnesses.map(func(c: Character) -> String: return String(c.name)),
			"kills": kills,
			"exposed_at_dawn": exposed_at_dawn,
			"cooldown": snappedf(cooldown_left, 0.1),
			"leaves_mud": leaves_mud(),
			"stunned": stunned,
			"muddy_left": snappedf(muddy_left, 0.1),
			"burrows": burrows,
		}
	}


func _begin(new_state: State) -> void:
	state = new_state
	_progress = 0.0
	character.frozen = true


func _finish_transition() -> void:
	character.frozen = false
	character.visual.scale = Vector3.ONE
	if state == State.MUTATING:
		state = State.MONSTER
		_monster_time = 0.0
		character.set_form(Character.Form.MONSTER)
		ActionFeedback.send(character.get_tree(), &"mutate_done", character)
		if not character.has_upgrade(&"mue_shout"):
			Sfx.broadcast(&"scream")
		_warn_watchers()
	else:
		state = State.HUMAN
		character.set_form(Character.Form.HUMAN)
		ActionFeedback.send(character.get_tree(), &"revert_done", character)
	form_changed.emit(character.form)


func _warn_watchers() -> void:
	for node in character.get_tree().get_nodes_in_group(Seer.GROUP):
		var seer := node as Seer
		if seer.character.global_position.distance_to(character.global_position) <= omen_range:
			seer.sense_omen()
	for node in character.get_tree().get_nodes_in_group(Bellringer.GROUP):
		(node as Bellringer).see_mutation(character.global_position)


func trace_seconds() -> float:
	if _hunters_have(&"hunter_lasting"):
		return trace_lifetime * lasting_trace_factor
	return trace_lifetime


func trace_glow() -> float:
	return fresh_trace_glow if _hunters_have(&"hunter_fresh") else 1.0


func _hunters_have(id: StringName) -> bool:
	for node in character.get_tree().get_nodes_in_group(Hunter.GROUP):
		var hunter := node as Hunter
		if hunter.character.alive and hunter.character.has_upgrade(id):
			return true
	return false


func _drop_trace() -> void:
	if character.smoked:
		return
	var pos := character.global_position
	if _last_trace.distance_to(pos) < trace_spacing:
		return
	var heading := character.visual.rotation.y
	if _last_trace.is_finite() and _last_trace.distance_to(pos) < trace_spacing * 3.0:
		heading = atan2(_last_trace.x - pos.x, _last_trace.z - pos.z)
	_last_trace = pos
	_trace_side = -_trace_side
	var side := Vector3(cos(heading), 0.0, -sin(heading)) * TRACE_STRIDE * _trace_side
	var at := _floor_under(pos + side)
	var trace := make_trace(
		character.get_parent(), at, heading, trace_seconds(), trace_glow(), fresh_trace_seconds
	)
	trace.visible = traces_visible
	trace_dropped.emit(at, heading)


func _floor_under(pos: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(
		pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 1.5, WALL_MASK
	)
	var hit := character.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return Vector3(pos.x, pos.y - 0.88 + TRACE_LIFT, pos.z)
	return hit["position"] + Vector3.UP * TRACE_LIFT


static func set_trace_view_range(tree: SceneTree, view_range: float) -> void:
	if is_equal_approx(view_range, trace_view_range):
		return
	trace_view_range = view_range
	for trace in tree.get_nodes_in_group(TRACE_GROUP):
		(trace as GeometryInstance3D).visibility_range_end = view_range


static func make_trace(
	parent: Node, at: Vector3, angle: float, lifetime: float, glow := 1.0, glow_seconds := 0.0
) -> MeshInstance3D:
	var trace := MeshInstance3D.new()
	trace.add_to_group(TRACE_GROUP)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * TRACE_SIZE
	var mat := ShaderMaterial.new()
	mat.shader = TRACE_SHADER
	mat.set_shader_parameter(&"atlas", TRACE_ATLAS)
	mat.set_shader_parameter(&"fade", 1.0)
	var index := ClueDecals.CELLS.find(TRACE_CELLS[int(at.x * 7.0 + at.z * 3.0) & 1])
	var cell := 1.0 / ClueDecals.GRID
	mat.set_shader_parameter(
		&"cell", Vector4(index % ClueDecals.GRID * cell, index / ClueDecals.GRID * cell, cell, cell)
	)
	mesh.material = mat
	trace.mesh = mesh
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.visibility_range_end = trace_view_range
	parent.add_child(trace)
	trace.global_position = at
	trace.rotation.y = angle
	var tree := parent.get_tree()
	tree.create_timer(lifetime).timeout.connect(trace.queue_free)
	var fading := tree.create_timer(lifetime * (1.0 - TRACE_FADE))
	fading.timeout.connect(
		func() -> void:
			if is_instance_valid(trace):
				trace.create_tween().tween_property(
					mat, ^"shader_parameter/fade", 0.0, lifetime * TRACE_FADE
				)
	)
	if glow > 1.0:
		mat.set_shader_parameter(&"glow", glow)
		tree.create_timer(glow_seconds).timeout.connect(
			func() -> void: mat.set_shader_parameter(&"glow", 1.0)
		)
	return trace
