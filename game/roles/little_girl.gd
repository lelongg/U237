class_name LittleGirl
extends Role

signal discovered(by: Character)

const PROP_LAYER := 4

@export var hide_reach := 1.6
@export var discover_radius := 1.8


func power_label() -> String:
	return "Sortir (R)" if character.hiding else "Se cacher (R)"


func can_use_power() -> bool:
	if character.hiding:
		return true
	var carrier := character.get_node_or_null("Carrier") as Carrier
	if carrier and carrier.state != Carrier.State.HUMAN:
		return false
	return charged and night and character.alive and _near_prop()


func use_power() -> bool:
	if not can_use_power():
		return false
	_set_hiding(not character.hiding)
	return true


func set_night(value: bool) -> void:
	super(value)
	if not value and character.hiding:
		_set_hiding(false)


func _physics_process(_delta: float) -> void:
	if not character.hiding:
		return
	if not character.alive:
		_set_hiding(false)
		return
	for node in character.get_tree().get_nodes_in_group(Carrier.GROUP):
		var carrier := node as Carrier
		if carrier.character.form != Character.Form.MONSTER or carrier.character == character:
			continue
		var monster := carrier.character
		if monster.global_position.distance_to(character.global_position) <= discover_radius:
			_set_hiding(false)
			discovered.emit(monster)
			return


func dump_extra() -> Dictionary:
	var seen_by := 0
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		if (node as Character).can_see(character, 30.0):
			seen_by += 1
	return {"little_girl": {"hiding": character.hiding, "seen_by": seen_by}}


func _set_hiding(value: bool) -> void:
	character.hiding = value
	character.frozen = value


func _near_prop() -> bool:
	var shape := SphereShape3D.new()
	shape.radius = hide_reach
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), character.global_position)
	query.collision_mask = PROP_LAYER
	return not character.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
