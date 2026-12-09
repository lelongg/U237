class_name Ghost
extends HumanVisual

const SHADER := preload("res://character/ghost.gdshader")
const FLOAT_SCENE := preload("res://assets/anim_ghost_float.glb")
const FLOAT := &"ghost/Float"
const BOB_HEIGHT := 0.08
const BOB_SPEED := 2.2

static var _materials := {}

var title_at_start := ""
var _time := 0.0


func _init() -> void:
	casts_proxy_shadow = false


func _ready() -> void:
	show_role(title_at_start)
	super()


func show_role(title: String) -> void:
	if title == model_title:
		return
	super(title)
	_add_clip(_clip_source(FLOAT_SCENE), &"ghost", &"Float")
	if _animation.has_animation(FLOAT):
		_animation.play(FLOAT)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, _ghostly(mesh.get_active_material(i)))


func _process(delta: float) -> void:
	_time += delta
	if model:
		model.position.y = FOOT_OFFSET + sin(_time * BOB_SPEED) * BOB_HEIGHT


func _ghostly(source: Material) -> ShaderMaterial:
	if _materials.has(source):
		return _materials[source]
	var material := ShaderMaterial.new()
	material.shader = SHADER
	if source is BaseMaterial3D:
		material.set_shader_parameter("albedo_texture", source.albedo_texture)
		material.set_shader_parameter("albedo", source.albedo_color)
	elif source is ShaderMaterial:
		material.set_shader_parameter(
			"albedo_texture", source.get_shader_parameter("albedo_texture")
		)
	_materials[source] = material
	return material
