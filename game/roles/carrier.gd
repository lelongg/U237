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
const TRACE_SIZE := Vector3(0.35, 0.02, 0.5)
const TRACE_COLOR := Color(0.6, 0.05, 0.04)

const STATE_NAMES := {
	State.HUMAN: "human",
	State.MUTATING: "mutating",
	State.MONSTER: "monster",
	State.REVERTING: "reverting",
}

static var traces_visible := false

@export var mutation_seconds := 4.0
@export var fast_mutation_factor := 0.5
@export var witness_range := 12.0
@export var attack_range := 2.0
@export var attack_cooldown := 20.0
@export var trace_spacing := 1.2
@export var trace_lifetime := 40.0

var night := false
var state := State.HUMAN
var witnesses: Array[Character] = []
var kills := 0
var exposed_at_dawn := false

var _progress := 0.0
var _cooldown := 0.0
var _last_trace := Vector3.INF

@onready var character: Character = get_parent()


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if state == State.MONSTER:
		_drop_trace()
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


func nearest_prey() -> Character:
	if state != State.MONSTER or _cooldown > 0.0 or character.chained != Character.Chain.NONE:
		return null
	var best: Character = null
	var best_distance := attack_range
	for other in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := other as Character
		if c == character or not c.alive or c.hiding or c.has_node(^"Carrier"):
			continue
		var d := c.global_position.distance_to(character.global_position)
		if d <= best_distance:
			best = c
			best_distance = d
	return best


func attack() -> bool:
	var victim := nearest_prey()
	if victim == null:
		return false
	victim.die(&"rongeur")
	if character.monster_visual is MonsterVisual:
		character.monster_visual.play_attack()
	kills += 1
	_cooldown = attack_cooldown
	killed.emit(victim)
	return true


func can_bite() -> bool:
	var marks := character.get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
	return marks != null and marks.can_bite()


func bite() -> bool:
	if not can_bite():
		return false
	var victim := nearest_prey()
	if victim == null:
		return false
	if character.monster_visual is MonsterVisual:
		character.monster_visual.play_attack()
	_cooldown = attack_cooldown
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
			"cooldown": snappedf(_cooldown, 0.1),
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
		character.set_form(Character.Form.MONSTER)
	else:
		state = State.HUMAN
		character.set_form(Character.Form.HUMAN)
	form_changed.emit(character.form)


func _drop_trace() -> void:
	var pos := character.global_position
	if _last_trace.distance_to(pos) < trace_spacing:
		return
	_last_trace = pos
	var at := Vector3(pos.x, pos.y - 0.88, pos.z)
	var trace := make_trace(character.get_parent(), at, character.visual.rotation.y, trace_lifetime)
	trace.visible = traces_visible
	trace_dropped.emit(at, character.visual.rotation.y)


static func make_trace(parent: Node, at: Vector3, angle: float, lifetime: float) -> MeshInstance3D:
	var trace := MeshInstance3D.new()
	trace.add_to_group(TRACE_GROUP)
	var mesh := BoxMesh.new()
	mesh.size = TRACE_SIZE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TRACE_COLOR
	mat.emission_enabled = true
	mat.emission = TRACE_COLOR * 0.6
	mesh.material = mat
	trace.mesh = mesh
	parent.add_child(trace)
	trace.global_position = at
	trace.rotation.y = angle
	parent.get_tree().create_timer(lifetime).timeout.connect(trace.queue_free)
	return trace
