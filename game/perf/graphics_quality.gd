class_name GraphicsQuality
extends Node

enum Level { LOW, HIGH }

const LEVEL_NAMES := {Level.LOW: "low", Level.HIGH: "high"}
const DETAIL_GROUP := &"detail"
const SCENERY_GROUP := &"scenery"
const FADING_LIGHT_GROUP := &"torch"
const BACKDROP_META := &"backdrop"

@export var sun: DirectionalLight3D
@export var phase_lighting: PhaseLighting
@export var low: QualityPreset
@export var high: QualityPreset

var level := Level.HIGH


func _ready() -> void:
	add_to_group("dumpable")
	Settings.quality_changed.connect(_on_quality_changed)
	set_level(_detect_level())


func set_level(value: Level) -> void:
	level = value
	var preset := low if level == Level.LOW else high
	var viewport := get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = preset.scale_3d
	viewport.mesh_lod_threshold = preset.mesh_lod_threshold
	RenderingServer.directional_shadow_atlas_set_size(preset.shadow_atlas_size, true)
	if phase_lighting:
		phase_lighting.shadows_allowed = preset.sun_shadows
		var environment := phase_lighting.world_environment.environment
		environment.ssao_enabled = preset.ssao
		environment.glow_enabled = preset.glow
		environment.volumetric_fog_enabled = preset.volumetric_fog
		for probe in phase_lighting.reflection_probes:
			probe.visible = preset.reflection_probes
		if phase_lighting.atmosphere:
			phase_lighting.atmosphere.set_density(
				preset.atmosphere_density, preset.atmosphere_particles
			)
	if sun:
		sun.directional_shadow_mode = preset.sun_shadow_mode
		sun.directional_shadow_max_distance = preset.sun_shadow_distance
	for node in get_tree().get_nodes_in_group(DETAIL_GROUP):
		for geometry: GeometryInstance3D in node.find_children(
			"*", "GeometryInstance3D", true, false
		):
			geometry.visibility_range_end = preset.detail_visibility_end
	var scenery_shadow := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if preset.scenery_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for node in get_tree().get_nodes_in_group(SCENERY_GROUP):
		for geometry: GeometryInstance3D in node.find_children(
			"*", "GeometryInstance3D", true, false
		):
			if ShadowProxy.is_proxy(geometry):
				geometry.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					if preset.scenery_shadows
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
			elif not geometry.has_meta(BACKDROP_META) and not ShadowProxy.casts_by_proxy(geometry):
				geometry.cast_shadow = scenery_shadow
	for light: Light3D in get_tree().get_nodes_in_group(FADING_LIGHT_GROUP):
		light.distance_fade_enabled = preset.light_fade_begin > 0.0
		light.distance_fade_begin = preset.light_fade_begin
		light.distance_fade_length = preset.light_fade_length


func level_name() -> String:
	return LEVEL_NAMES[level]


func dump_state() -> Dictionary:
	return {"level": level_name()}


static func device_level() -> Level:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return Level.LOW
	return Level.HIGH


func _detect_level() -> Level:
	var wanted := _requested_level()
	if LEVEL_NAMES.values().has(wanted):
		return LEVEL_NAMES.find_key(wanted)
	return _chosen_level()


func _chosen_level() -> Level:
	if LEVEL_NAMES.values().has(Settings.quality):
		return LEVEL_NAMES.find_key(Settings.quality)
	return device_level()


func _on_quality_changed(_quality: String) -> void:
	set_level(_chosen_level())


func _requested_level() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			return arg.get_slice("=", 1)
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('quality') || ''", true
		)
		return str(value) if value != null else ""
	return ""
