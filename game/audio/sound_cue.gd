class_name SoundCue
extends Resource

@export var streams: Array[AudioStream] = []
@export var bus := &"Effets"
@export var volume_db := 0.0
@export var pitch := 1.0
@export_range(0.0, 0.5) var pitch_jitter := 0.0
@export var unit_size := 10.0
@export var max_distance := 40.0


func pick(rng: RandomNumberGenerator) -> AudioStream:
	return streams[rng.randi_range(0, streams.size() - 1)] if streams else null


func pick_pitch(rng: RandomNumberGenerator) -> float:
	return pitch * (1.0 + rng.randf_range(-pitch_jitter, pitch_jitter))
