class_name PhaseLighting
extends Node

const TORCH_GROUP := &"torch"
const GLOW_MATERIALS := ["window_lit", "glass_warm", "ember"]
const UNLIT_GLASS := Color(0.3, 0.28, 0.27)
const HEARTH_ON := 0.05

static var hearth_lit := 1.0

@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
@export var day: LightingPreset
@export var night: LightingPreset
@export var council: LightingPreset
@export var glow_root: Node
@export var atmosphere: Atmosphere
@export var reflection_probes: Array[ReflectionProbe] = []
@export var underground: LightingPreset
@export var underground_seconds := 0.6
@export var cave_ambient := 0.12
@export var transition_seconds := 3.0
@export var sun_yaw_degrees := 30.0

var shadows_allowed := true:
	set(value):
		shadows_allowed = value
		if _current:
			_apply(_current)

var _current: LightingPreset
var _glow: Dictionary = {}
var _tween: Tween
var _phase_preset: LightingPreset
var _below := false
var _cave := false
var _held: LightingPreset
var _torches_held_off := false


func _ready() -> void:
	add_to_group("dumpable")
	_collect_glow()
	_current = day.duplicate()
	_set_sky(day, day)
	_sky_material().set_shader_parameter("weight", 1.0)
	_phase_preset = day
	_apply(_current)


func show_phase(phase: DayNightCycle.Phase) -> void:
	var target: LightingPreset = {
		DayNightCycle.Phase.DAY: day,
		DayNightCycle.Phase.NIGHT: night,
		DayNightCycle.Phase.COUNCIL: council,
	}[phase]
	_phase_preset = target
	if not _below:
		_blend_to(_target(), transition_seconds)


func set_underground(value: bool) -> void:
	if value == _below or underground == null:
		return
	_below = value
	_blend_to(_target(), underground_seconds)


func set_cave(value: bool) -> void:
	if value == _cave:
		return
	_cave = value
	if not _below:
		_blend_to(_target(), underground_seconds)


func _target() -> LightingPreset:
	if _below:
		return underground
	if not _cave:
		return _phase_preset
	var dark := _phase_preset.duplicate() as LightingPreset
	dark.ambient_energy *= cave_ambient
	return dark


func all_presets() -> Array[LightingPreset]:
	var dusk := night.duplicate() as LightingPreset
	dusk.sun_shadows = day.sun_shadows
	var result: Array[LightingPreset] = [day, dusk, night, council]
	if underground:
		result.append(underground)
	return result


func hold(preset: LightingPreset, torches := true) -> void:
	_held = preset
	_torches_held_off = not torches
	_apply(preset)


func release() -> void:
	_held = null
	_torches_held_off = false
	_apply(_current)


func _blend_to(target: LightingPreset, seconds: float) -> void:
	if _tween:
		_tween.kill()
	var from: LightingPreset = _current.duplicate()
	_set_sky(from, target)
	_tween = create_tween()
	_tween.tween_method(_blend.bind(from, target), 0.0, 1.0, seconds)
	_tween.tween_callback(_refresh_probes)


func dump_state() -> Dictionary:
	return {
		"sun_energy": snappedf(sun.light_energy, 0.01),
		"sun_shadows": sun.shadow_enabled,
		"fog_density": snappedf(world_environment.environment.fog_density, 0.001),
		"torch_energy": snappedf(_current.torch_energy, 0.01),
		"window_glow": snappedf(_current.window_glow, 0.01),
		"wetness": snappedf(_current.wetness, 0.01),
		"glow_materials": _glow.size(),
		"underground": _below,
		"cave": _cave,
	}


func _blend(weight: float, from: LightingPreset, to: LightingPreset) -> void:
	_current.sun_color = from.sun_color.lerp(to.sun_color, weight)
	_current.sun_energy = lerpf(from.sun_energy, to.sun_energy, weight)
	_current.sun_shadows = to.sun_shadows if weight >= 1.0 else from.sun_shadows or to.sun_shadows
	_current.sun_pitch_degrees = lerpf(from.sun_pitch_degrees, to.sun_pitch_degrees, weight)
	_current.ambient_color = from.ambient_color.lerp(to.ambient_color, weight)
	_current.ambient_energy = lerpf(from.ambient_energy, to.ambient_energy, weight)
	_current.sky_texture = to.sky_texture if weight >= 0.5 else from.sky_texture
	_current.sky_tint = from.sky_tint.lerp(to.sky_tint, weight)
	_current.fog_color = from.fog_color.lerp(to.fog_color, weight)
	_current.fog_density = lerpf(from.fog_density, to.fog_density, weight)
	_current.fog_height_density = lerpf(from.fog_height_density, to.fog_height_density, weight)
	_current.volumetric_fog_density = lerpf(
		from.volumetric_fog_density, to.volumetric_fog_density, weight
	)
	_current.torch_energy = lerpf(from.torch_energy, to.torch_energy, weight)
	_current.window_glow = lerpf(from.window_glow, to.window_glow, weight)
	_current.mist_color = from.mist_color.lerp(to.mist_color, weight)
	_current.mist_opacity = lerpf(from.mist_opacity, to.mist_opacity, weight)
	_current.dust = lerpf(from.dust, to.dust, weight)
	_current.exposure = lerpf(from.exposure, to.exposure, weight)
	_current.wetness = lerpf(from.wetness, to.wetness, weight)
	_current.sun_shadow_opacity = lerpf(from.sun_shadow_opacity, to.sun_shadow_opacity, weight)
	_current.daylight = lerpf(from.daylight, to.daylight, weight)
	_sky_material().set_shader_parameter("weight", weight)
	_apply(_held if _held else _current)


func _refresh_probes() -> void:
	for probe in reflection_probes:
		probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		probe.set_deferred(&"update_mode", ReflectionProbe.UPDATE_ONCE)


func _collect_glow() -> void:
	if not glow_root:
		return
	for mesh: MeshInstance3D in glow_root.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh:
			continue
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if material and material.resource_name in GLOW_MATERIALS and not _glow.has(material):
				_glow[material] = material.emission_energy_multiplier


func _apply_glow(amount: float) -> void:
	for material: StandardMaterial3D in _glow:
		material.emission_energy_multiplier = _glow[material] * amount
		material.albedo_color = UNLIT_GLASS.lerp(Color.WHITE, clampf(amount, 0.0, 1.0))


func _sky_material() -> ShaderMaterial:
	return world_environment.environment.sky.sky_material as ShaderMaterial


func _set_sky(from: LightingPreset, to: LightingPreset) -> void:
	var sky := _sky_material()
	sky.set_shader_parameter("from_sky", from.sky_texture)
	sky.set_shader_parameter("from_tint", from.sky_tint)
	sky.set_shader_parameter("to_sky", to.sky_texture)
	sky.set_shader_parameter("to_tint", to.sky_tint)
	sky.set_shader_parameter("weight", 0.0)


func _apply(preset: LightingPreset) -> void:
	sun.light_color = preset.sun_color
	sun.light_energy = preset.sun_energy
	sun.visible = preset.sun_energy > 0.0
	sun.shadow_enabled = preset.sun_shadows and shadows_allowed
	sun.shadow_opacity = preset.sun_shadow_opacity
	sun.rotation_degrees = Vector3(preset.sun_pitch_degrees, sun_yaw_degrees, 0)
	var env := world_environment.environment
	env.ambient_light_color = preset.ambient_color
	env.tonemap_exposure = preset.exposure
	RenderingServer.global_shader_parameter_set(&"wetness", preset.wetness)
	RenderingServer.global_shader_parameter_set(&"daylight", preset.daylight)
	RenderingServer.global_shader_parameter_set(&"horizon_color", preset.fog_color)
	env.ambient_light_energy = preset.ambient_energy
	env.fog_light_color = preset.fog_color
	_sky_material().set_shader_parameter("horizon_color", preset.fog_color)
	env.fog_density = preset.fog_density
	env.fog_height_density = preset.fog_height_density
	env.volumetric_fog_density = preset.volumetric_fog_density
	env.volumetric_fog_albedo = preset.fog_color
	_apply_glow(preset.window_glow)
	hearth_lit = preset.window_glow
	RenderingServer.global_shader_parameter_set(&"hearth_lit", preset.window_glow)
	if atmosphere:
		atmosphere.apply(preset)
	for torch in get_tree().get_nodes_in_group(TORCH_GROUP):
		if torch.has_method("set_level"):
			torch.set_level(preset.torch_energy)
		else:
			(torch as Light3D).light_energy = preset.torch_energy
		torch.visible = preset.torch_energy > 0.01 and not _torches_held_off
