class_name FeedbackBurst
extends CPUParticles3D

const PRESETS := {
	&"blood":
	{
		"color": Color(0.45, 0.02, 0.02),
		"amount": 24,
		"speed": 3.0,
		"spread": 60.0,
		"gravity": -9.8,
		"size": 0.07,
		"life": 0.7,
		"height": 0.2,
	},
	&"dust":
	{
		"color": Color(0.55, 0.5, 0.42, 0.7),
		"amount": 16,
		"speed": 1.2,
		"spread": 180.0,
		"gravity": 0.5,
		"size": 0.22,
		"life": 0.9,
		"height": -0.8,
	},
	&"sparks":
	{
		"color": Color(1.0, 0.75, 0.3),
		"amount": 28,
		"speed": 4.0,
		"spread": 70.0,
		"gravity": -6.0,
		"size": 0.1,
		"life": 0.45,
		"height": 0.1,
	},
	&"smoke":
	{
		"color": Color(0.55, 0.45, 0.5, 0.45),
		"radius": 0.4,
		"amount": 32,
		"speed": 1.8,
		"spread": 180.0,
		"gravity": 1.2,
		"size": 0.7,
		"life": 1.4,
		"height": 0.0,
	},
	&"glow":
	{
		"color": Color(0.6, 1.0, 0.6),
		"amount": 20,
		"speed": 0.8,
		"spread": 180.0,
		"gravity": 1.5,
		"size": 0.08,
		"life": 1.1,
		"height": 0.0,
	},
	&"omen":
	{
		"color": Color(0.7, 0.55, 1.0),
		"amount": 18,
		"speed": 1.6,
		"spread": 30.0,
		"gravity": 0.0,
		"size": 0.07,
		"life": 0.8,
		"height": 0.5,
	},
	&"splinters":
	{
		"color": Color(0.4, 0.26, 0.12),
		"amount": 20,
		"speed": 4.5,
		"spread": 80.0,
		"gravity": -9.8,
		"size": 0.08,
		"life": 0.8,
		"height": 0.3,
	},
	&"sparkle":
	{
		"color": Color(1.0, 0.85, 0.45),
		"amount": 14,
		"speed": 1.4,
		"spread": 180.0,
		"gravity": 0.8,
		"size": 0.06,
		"life": 0.8,
		"height": 0.3,
	},
	&"muzzle":
	{
		"color": Color(1.0, 0.85, 0.5),
		"amount": 14,
		"speed": 6.0,
		"spread": 12.0,
		"gravity": 0.0,
		"size": 0.06,
		"life": 0.18,
		"height": 0.4,
	},
}

static var _materials := {}

var preset := &""


static func spawn(
	parent: Node, kind: StringName, at: Vector3, heading := Vector3.UP
) -> FeedbackBurst:
	if not PRESETS.has(kind):
		return null
	var p: Dictionary = PRESETS[kind]
	var burst := FeedbackBurst.new()
	burst.preset = kind
	burst.name = "Burst_%s" % kind
	burst.one_shot = true
	burst.explosiveness = p.get("burst", 0.9)
	burst.amount = p["amount"]
	burst.lifetime = p["life"]
	burst.direction = heading
	burst.spread = p["spread"]
	burst.initial_velocity_min = p["speed"] * 0.5
	burst.initial_velocity_max = p["speed"]
	burst.gravity = Vector3(0, p["gravity"], 0)
	burst.scale_amount_min = 0.6
	burst.scale_amount_max = 1.2
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = p.get("radius", 0.15)
	burst.color_ramp = _fade()
	burst.color = p["color"]
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * p["size"]
	quad.material = _material()
	burst.mesh = quad
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(burst)
	burst.global_position = at + Vector3.UP * p["height"]
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
	return burst


static func _material() -> StandardMaterial3D:
	if _materials.has(&"quad"):
		return _materials[&"quad"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	dot.gradient = _fade()
	mat.albedo_texture = dot
	_materials[&"quad"] = mat
	return mat


static func _fade() -> Gradient:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	return fade
