class_name LittleGirl
extends Role

const PROP_LAYER := 4
const WALL_LAYER := 1

@export var hide_reach := 1.6
@export var hide_seconds := 30.0
@export var rehide_delay := 20.0
@export var long_hide_seconds := 45.0
@export var agile_rehide_delay := 10.0

var hidden_left := 0.0
var rest_left := 0.0


func power_label() -> String:
	return "Sortir (R)" if character.hiding else "Se cacher (R)"


func can_use_power() -> bool:
	if character.hiding:
		return true
	var carrier := character.get_node_or_null("Carrier") as Carrier
	if carrier and carrier.state != Carrier.State.HUMAN:
		return false
	return charged and night and character.alive and rest_left <= 0.0 and _near_prop()


func use_power() -> bool:
	if not can_use_power():
		return false
	_set_hiding(not character.hiding)
	return true


func power_timer() -> Dictionary:
	if character.hiding:
		return {"left": hidden_left, "total": _hide_total(), "active": true}
	if rest_left > 0.0 and night and character.alive:
		return {"label": "Se cacher (R)", "left": rest_left, "total": _rest_total()}
	return {}


func set_night(value: bool) -> void:
	super(value)
	if not value and character.hiding:
		_set_hiding(false)


func refill() -> void:
	super()
	rest_left = 0.0


func _physics_process(delta: float) -> void:
	rest_left = maxf(rest_left - delta, 0.0)
	if not character.hiding:
		return
	hidden_left -= delta
	if not character.alive:
		_set_hiding(false)
	elif hidden_left <= 0.0:
		_set_hiding(false)
		revealed.emit("Vous ne tenez plus en place : vous sortez de votre cachette.")


func dump_extra() -> Dictionary:
	var seen_by := 0
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		if (node as Character).can_see(character, 30.0):
			seen_by += 1
	return {
		"little_girl":
		{
			"hiding": character.hiding,
			"seen_by": seen_by,
			"hidden_left": snappedf(maxf(hidden_left, 0.0), 0.1),
			"rest_left": snappedf(rest_left, 0.1),
		}
	}


func _set_hiding(value: bool) -> void:
	if value:
		hidden_left = _hide_total()
	elif character.hiding:
		rest_left = _rest_total()
	if value != character.hiding:
		ActionFeedback.send(character.get_tree(), &"hide" if value else &"unhide", character)
	character.hiding = value
	character.frozen = value


func _hide_total() -> float:
	return long_hide_seconds if character.has_upgrade(&"girl_long_hide") else hide_seconds


func _rest_total() -> float:
	return agile_rehide_delay if character.has_upgrade(&"girl_agile") else rehide_delay


func _near_prop() -> bool:
	var shape := SphereShape3D.new()
	shape.radius = hide_reach
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), character.global_position)
	query.collision_mask = PROP_LAYER
	if character.has_upgrade(&"girl_small"):
		query.collision_mask |= WALL_LAYER
	return not character.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
