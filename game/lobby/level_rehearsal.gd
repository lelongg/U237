class_name LevelRehearsal
extends Node3D

const KEEP: Array[StringName] = [
	&"WorldEnvironment",
	&"Sun",
	&"Atmosphere",
	&"Film",
	&"NavigationRegion3D",
	&"Weathering",
	&"SquareReflection",
	&"PhaseLighting",
	&"GraphicsQuality",
	&"ShaderWarmup",
]
const RONGEUR_SCENE := preload("res://assets/char_rongeur.gltf")
const RONGEUR_OFFSET := -0.9
const TROUPE_POSITION := Vector3(0, 1, 6)
const TROUPE_COLUMNS := 5
const TROUPE_SPACING := 0.7

var level_scene: PackedScene
var warmup: ShaderWarmup
var loaded: Array = []


func _ready() -> void:
	add_to_group("dumpable")
	var level := level_scene.instantiate() as Node3D
	for child in level.get_children():
		if not child.name in KEEP:
			level.remove_child(child)
			_free_unborn(child)
	_free_members(level)
	level.set_script(null)
	add_child(level)
	warmup = level.get_node("ShaderWarmup") as ShaderWarmup
	loaded = (level.get_node("NavigationRegion3D/District") as District).loaded_resources()
	warmup.stand_ins = _add_stand_ins(level)
	warmup.finished.connect(_on_warmup_finished)
	warmup.run(false)


func progress() -> float:
	return warmup.progress() if warmup else 0.0


func stage() -> String:
	return warmup.stage if warmup else ""


func dump_state() -> Dictionary:
	return {"running": warmup != null and warmup.running, "progress": progress()}


func _add_stand_ins(level: Node3D) -> Array[Node3D]:
	var troupe := Node3D.new()
	troupe.name = "Troupe"
	troupe.position = TROUPE_POSITION
	troupe.visible = false
	level.add_child(troupe)
	var titles: Array = HumanVisual.MODELS.keys()
	titles.append("")
	for i in titles.size() + 1:
		var visual := _stand_in_visual(titles[i] if i < titles.size() else "", i == titles.size())
		visual.position = Vector3(
			(i % TROUPE_COLUMNS - (TROUPE_COLUMNS - 1) * 0.5) * TROUPE_SPACING,
			0,
			-(i / TROUPE_COLUMNS) * TROUPE_SPACING
		)
		troupe.add_child(visual)
	return [troupe]


func _stand_in_visual(title: String, monster: bool) -> Node3D:
	if monster:
		var beast := MonsterVisual.new()
		var model := RONGEUR_SCENE.instantiate() as Node3D
		model.position.y = RONGEUR_OFFSET
		beast.add_child(model)
		return beast
	var human := HumanVisual.new()
	human.ready.connect(human.show_role.bind(title))
	return human


func _free_unborn(node: Node) -> void:
	for child in node.get_children():
		_free_unborn(child)
	_free_members(node)
	node.free()


func _free_members(node: Node) -> void:
	for property in node.get_property_list():
		if not property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var value: Variant = node.get(property["name"])
		if not is_instance_valid(value):
			continue
		var member := value as Node
		if member and member.get_parent() == null:
			_free_unborn(member)


func _on_warmup_finished() -> void:
	queue_free()
