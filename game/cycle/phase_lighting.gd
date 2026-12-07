class_name PhaseLighting
extends Node

const TORCH_GROUP := &"torch"

@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
@export var day: LightingPreset
@export var night: LightingPreset
@export var council: LightingPreset
@export var underground: LightingPreset
@export var underground_seconds := 0.6
@export var transition_seconds := 3.0
@export var sun_yaw_degrees := 30.0

var shadows_allowed := true:
	set(value):
		shadows_allowed = value
		if _current:
			_apply(_current)

var _current: LightingPreset
var _tween: Tween
var _phase_preset: LightingPreset
var _below := false


func _ready() -> void:
	add_to_group("dumpable")
	_current = day.duplicate()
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
		_blend_to(target, transition_seconds)


func set_underground(value: bool) -> void:
	if value == _below or underground == null:
		return
	_below = value
	_blend_to(underground if value else _phase_preset, underground_seconds)


func dump_state() -> Dictionary:
	return {
		"sun_energy": snappedf(sun.light_energy, 0.01),
		"sun_shadows": sun.shadow_enabled,
		"fog_density": snappedf(world_environment.environment.fog_density, 0.001),
		"torch_energy": snappedf(_current.torch_energy, 0.01),
		"underground": _below,
	}


func _blend_to(target: LightingPreset, seconds: float) -> void:
	if _tween:
		_tween.kill()
	var from: LightingPreset = _current.duplicate()
	_tween = create_tween()
	_tween.tween_method(_blend.bind(from, target), 0.0, 1.0, seconds)


func _blend(weight: float, from: LightingPreset, to: LightingPreset) -> void:
	_current.sun_color = from.sun_color.lerp(to.sun_color, weight)
	_current.sun_energy = lerpf(from.sun_energy, to.sun_energy, weight)
	_current.sun_shadows = to.sun_shadows if weight >= 1.0 else from.sun_shadows or to.sun_shadows
	_current.sun_pitch_degrees = lerpf(from.sun_pitch_degrees, to.sun_pitch_degrees, weight)
	_current.ambient_color = from.ambient_color.lerp(to.ambient_color, weight)
	_current.ambient_energy = lerpf(from.ambient_energy, to.ambient_energy, weight)
	_current.sky_top_color = from.sky_top_color.lerp(to.sky_top_color, weight)
	_current.sky_horizon_color = from.sky_horizon_color.lerp(to.sky_horizon_color, weight)
	_current.fog_color = from.fog_color.lerp(to.fog_color, weight)
	_current.fog_density = lerpf(from.fog_density, to.fog_density, weight)
	_current.torch_energy = lerpf(from.torch_energy, to.torch_energy, weight)
	_apply(_current)


func _apply(preset: LightingPreset) -> void:
	sun.light_color = preset.sun_color
	sun.light_energy = preset.sun_energy
	sun.visible = preset.sun_energy > 0.0
	sun.shadow_enabled = preset.sun_shadows and shadows_allowed
	sun.rotation_degrees = Vector3(preset.sun_pitch_degrees, sun_yaw_degrees, 0)
	var env := world_environment.environment
	env.ambient_light_color = preset.ambient_color
	env.ambient_light_energy = preset.ambient_energy
	env.fog_light_color = preset.fog_color
	env.fog_density = preset.fog_density
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = preset.sky_top_color
	sky.sky_horizon_color = preset.sky_horizon_color
	sky.ground_horizon_color = preset.sky_horizon_color
	sky.ground_bottom_color = preset.sky_horizon_color.darkened(0.5)
	for torch in get_tree().get_nodes_in_group(TORCH_GROUP):
		(torch as Light3D).light_energy = preset.torch_energy
		torch.visible = preset.torch_energy > 0.01
