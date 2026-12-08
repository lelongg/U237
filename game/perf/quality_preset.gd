class_name QualityPreset
extends Resource

@export_range(0.25, 1.0) var scale_3d := 1.0
@export var mesh_lod_threshold := 1.0
@export var sun_shadows := true
@export var scenery_shadows := true
@export var sun_shadow_mode := DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
@export var sun_shadow_distance := 60.0
@export var shadow_atlas_size := 4096
@export var detail_visibility_end := 0.0
@export var light_fade_begin := 0.0
@export var light_fade_length := 6.0
@export var ssao := true
@export var glow := true
@export var volumetric_fog := true
@export_range(0.0, 1.0) var atmosphere_density := 1.0
@export var atmosphere_particles := true
@export var reflection_probes := true
