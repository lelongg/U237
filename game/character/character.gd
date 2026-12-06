class_name Character
extends CharacterBody3D

const BODY_SAMPLES := [-0.7, 0.0, 0.7]
const GRAVITY := 9.8

@export var speed := 4.0
@export var turn_speed := 12.0

var move_direction := Vector3.ZERO
var display_name := "":
	set(value):
		display_name = value
		if is_node_ready():
			name_label.text = value

@onready var visual: Node3D = $Visual
@onready var body_mesh: MeshInstance3D = $Visual/Body
@onready var name_label: Label3D = $NameLabel


func _ready() -> void:
	add_to_group("dumpable")
	name_label.text = display_name if display_name else String(name)


func _physics_process(delta: float) -> void:
	var dir := Vector3(move_direction.x, 0, move_direction.z).limit_length(1.0)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if dir.length_squared() > 0.01:
		var target := atan2(-dir.x, -dir.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target, minf(1.0, turn_speed * delta))


func set_color(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	body_mesh.material_override = mat


func visibility_from(from: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var seen := 0
	for h in BODY_SAMPLES:
		var ray := PhysicsRayQueryParameters3D.create(
			from, global_position + Vector3(0, h, 0), 0xFFFFFFFF, [get_rid()]
		)
		if space.intersect_ray(ray).is_empty():
			seen += 1
	return seen / float(BODY_SAMPLES.size())


func dump_state() -> Dictionary:
	var state := {
		"position": vec_to_array(global_position),
		"velocity": vec_to_array(velocity),
		"on_floor": is_on_floor(),
		"facing": snappedf(visual.rotation.y, 0.01),
	}
	for child in get_children():
		if child.has_method("dump_extra"):
			state.merge(child.dump_extra())
	return state


static func vec_to_array(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
