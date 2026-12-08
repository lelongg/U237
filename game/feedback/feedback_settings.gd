class_name FeedbackSettings
extends Resource

@export var cues: Dictionary[StringName, FeedbackCue] = {}
@export var shake_amplitude := 6.0
@export var shake_frequency := 3.0
@export var shake_seconds := 0.35
@export var flash_seconds := 0.45
@export_range(0.0, 1.0) var flash_alpha := 0.35
