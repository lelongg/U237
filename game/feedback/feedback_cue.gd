class_name FeedbackCue
extends Resource

@export var actor_clip := &""
@export var actor_clip_speed := 1.0
@export var monster_clip := &""
@export var target_clip_speed := 1.0
@export var target_clip := &""
@export var target_delay := 0.0
@export var actor_burst := &""
@export var target_burst := &""
@export var sound := &""
@export_range(0.0, 1.0) var shake_actor := 0.0
@export_range(0.0, 1.0) var shake_target := 0.0
@export_range(0.0, 1.0) var shake_near := 0.0
@export var near_range := 12.0
@export var flash_actor := Color.TRANSPARENT
@export var flash_target := Color.TRANSPARENT
@export var vibrate_actor_ms := 0
@export var vibrate_target_ms := 0
@export var private := false
