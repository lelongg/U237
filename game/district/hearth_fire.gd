class_name HearthFire
extends CPUParticles3D

const FLAME_SIZE := 0.22
const CHECK_PERIOD := 0.5
const COLORS: Array[Color] = [
	Color(1.0, 0.85, 0.45, 0.0),
	Color(1.0, 0.6, 0.15, 0.9),
	Color(0.9, 0.25, 0.05, 0.6),
	Color(0.3, 0.05, 0.0, 0.0),
]

static var _material: StandardMaterial3D

var _check := 0.0


func _init() -> void:
	amount = 18
	lifetime = 0.7
	preprocess = 0.7
	randomness = 0.4
	emission_shape = EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(0.2, 0.02, 0.08)
	direction = Vector3.UP
	spread = 12.0
	gravity = Vector3(0, 0.8, 0)
	initial_velocity_min = 0.25
	initial_velocity_max = 0.5
	scale_amount_min = 0.6
	scale_amount_max = 1.1
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.7))
	shrink.add_point(Vector2(0.3, 1.0))
	shrink.add_point(Vector2(1.0, 0.2))
	scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	ramp.colors = PackedColorArray(COLORS)
	color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(FLAME_SIZE, FLAME_SIZE * 1.4)
	quad.material = _flame_material()
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitting = false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = CHECK_PERIOD
	var camera := get_viewport().get_camera_3d()
	var near := (
		camera != null
		and PhaseLighting.hearth_lit >= PhaseLighting.HEARTH_ON
		and camera.global_position.distance_to(global_position) < visibility_range_end
	)
	if near != emitting:
		emitting = near


static func _flame_material() -> StandardMaterial3D:
	if _material == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(1, 1, 1, 0))
		var blob := GradientTexture2D.new()
		blob.gradient = gradient
		blob.fill = GradientTexture2D.FILL_RADIAL
		blob.fill_from = Vector2(0.5, 0.5)
		blob.fill_to = Vector2(1.0, 0.5)
		blob.width = 32
		blob.height = 32
		_material = StandardMaterial3D.new()
		_material.albedo_texture = blob
		_material.vertex_color_use_as_albedo = true
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_material.billboard_keep_scale = true
	return _material
