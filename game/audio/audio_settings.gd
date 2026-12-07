class_name AudioSettings
extends Resource

@export var bus_volumes_db: Dictionary[StringName, float] = {}
@export var cues: Dictionary[StringName, SoundCue] = {}
@export var ambiences: Dictionary[StringName, AudioStream] = {}
@export var ambience_volume_db := 0.0
@export var crossfade_seconds := 3.0
@export var stingers: Dictionary[StringName, StringName] = {}
@export var stinger_min_seconds := 6.0
@export var stinger_max_seconds := 16.0
