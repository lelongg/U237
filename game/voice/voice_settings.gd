class_name VoiceSettings
extends Resource

@export var full_volume_radius := 3.0
@export var silent_radius := 16.0
@export_range(0.0, 1.0) var pan_strength := 0.7
@export var boost_db := 9.0
@export var limiter_threshold_db := -12.0
@export var limiter_ratio := 12.0
@export var ice_servers: PackedStringArray = []
@export var max_signal_bytes := 16384


func falloff(distance: float) -> float:
	return 1.0 - smoothstep(full_volume_radius, silent_radius, distance)


func web_config() -> String:
	var servers: Array[Dictionary] = []
	for url in ice_servers:
		servers.append({"urls": url})
	var output := {
		"boost": db_to_linear(boost_db),
		"threshold": limiter_threshold_db,
		"ratio": limiter_ratio,
	}
	return JSON.stringify({"iceServers": servers, "output": output})
