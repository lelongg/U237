class_name ActionFeedback
extends Node3D

const GROUP := &"action_feedback"
const SETTINGS := preload("res://feedback/feedback_settings.tres")
const NOISE_LAYER := 1
const TORSO := Vector3(0, 0.3, 0)

@export var characters: Node3D

var settings: FeedbackSettings = SETTINGS
var played: Dictionary[StringName, int] = {}
var last := &""
var shakes := 0
var flashes := 0
var vibrations := 0
var bursts := 0
var last_flash := Color.TRANSPARENT

var _emitter: PhantomCameraNoiseEmitter3D
var _noise := PhantomCameraNoise3D.new()
var _flash: ColorRect
var _flash_tween: Tween


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	_noise.amplitude = settings.shake_amplitude
	_noise.frequency = settings.shake_frequency
	_noise.positional_noise = true
	_noise.positional_multiplier_x = 0.02
	_noise.positional_multiplier_y = 0.02
	_noise.positional_multiplier_z = 0.0
	_emitter = PhantomCameraNoiseEmitter3D.new()
	_emitter.name = "Shake"
	_emitter.noise = _noise
	_emitter.duration = settings.shake_seconds
	_emitter.decay_time = settings.shake_seconds
	_emitter.noise_emitter_layer = NOISE_LAYER
	add_child(_emitter)
	var layer := CanvasLayer.new()
	layer.name = "Flash"
	layer.layer = 5
	add_child(layer)
	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color.TRANSPARENT
	layer.add_child(_flash)


static func send(
	tree: SceneTree, kind: StringName, actor: Character, target: Character = null
) -> void:
	var feedback := tree.get_first_node_in_group(GROUP) as ActionFeedback
	if feedback:
		feedback.emit_action(kind, actor, target)


func emit_action(kind: StringName, actor: Character, target: Character = null) -> void:
	var cue: FeedbackCue = settings.cues.get(kind)
	if cue == null:
		push_warning("ActionFeedback: unknown cue %s" % kind)
		return
	if actor == null and target == null:
		return
	var actor_name := actor.name if actor else &""
	var target_name := target.name if target else &""
	_play(kind, actor_name, target_name)
	if not Network.is_online() or not multiplayer.is_server():
		return
	if cue.private:
		var peer := _peer_of(actor)
		if peer > 0 and peer != multiplayer.get_unique_id():
			_play_remote.rpc_id(peer, kind, actor_name, target_name)
	else:
		_play_remote.rpc(kind, actor_name, target_name)


@rpc("authority", "call_remote", "reliable")
func _play_remote(kind: StringName, actor_name: StringName, target_name: StringName) -> void:
	_play(kind, actor_name, target_name)


func _play(kind: StringName, actor_name: StringName, target_name: StringName) -> void:
	var cue: FeedbackCue = settings.cues.get(kind)
	if cue == null:
		return
	var actor := _find(actor_name)
	var target := _find(target_name)
	if cue.private and actor and not _is_local(actor) and _has_local():
		return
	played[kind] = played.get(kind, 0) + 1
	last = kind
	if actor:
		_animate(actor, cue.actor_clip, cue.actor_clip_speed, false, cue.monster_clip, target)
		_burst(cue.actor_burst, actor, target)
	if cue.sound:
		Sfx.play_at(cue.sound, (actor if actor else target).global_position)
	_feel(actor, cue.shake_actor, cue.flash_actor, cue.vibrate_actor_ms)
	if target:
		if cue.target_delay > 0.0:
			await get_tree().create_timer(cue.target_delay, false).timeout
			if not is_instance_valid(target):
				return
		_animate(target, cue.target_clip, cue.target_clip_speed, true, &"", actor)
		_burst(cue.target_burst, target, actor)
		_feel(target, cue.shake_target, cue.flash_target, cue.vibrate_target_ms)
	if cue.shake_near > 0.0:
		var local := _local()
		var origin := (actor if actor else target).global_position
		if (
			local
			and local != actor
			and local != target
			and local.global_position.distance_to(origin) <= cue.near_range
		):
			_shake(cue.shake_near)


func _animate(
	c: Character,
	clip: StringName,
	speed: float,
	hit: bool,
	monster_clip := &"",
	toward: Character = null
) -> void:
	if c.form == Character.Form.MONSTER:
		var monster := c.monster_visual as MonsterVisual
		if monster == null:
			return
		if hit:
			monster.play_hit()
		elif clip or monster_clip:
			monster.play_attack(monster_clip, toward.body_position() if toward else null)
		return
	if clip and c.alive:
		var point: Variant = toward.body_position() if toward and toward != c else null
		c.human_visual.play_action(clip, speed, point)


func _burst(kind: StringName, at: Character, toward: Character) -> void:
	if kind.is_empty():
		return
	var origin := at.body_position()
	var heading := Vector3.UP
	if toward and toward != at:
		var away := origin - toward.body_position()
		away.y = 0.0
		if away.length_squared() > 0.01:
			heading = (away.normalized() + Vector3.UP * 0.6).normalized()
	if kind == &"muzzle" and toward:
		var aim := toward.body_position() - origin
		aim.y = 0.0
		heading = aim.normalized() if aim.length_squared() > 0.01 else Vector3.FORWARD
		origin += heading * 0.5
	if FeedbackBurst.spawn(self, kind, origin + TORSO, heading):
		bursts += 1


func _feel(c: Character, shake: float, flash: Color, vibrate_ms: int) -> void:
	if c == null or not _is_local(c):
		return
	if shake > 0.0:
		_shake(shake)
	if flash.a > 0.0:
		_flash_screen(flash)
	if vibrate_ms > 0:
		vibrations += 1
		Input.vibrate_handheld(vibrate_ms)


func _shake(strength: float) -> void:
	shakes += 1
	_noise.amplitude = settings.shake_amplitude * strength
	_emitter.emit()


func _flash_screen(color: Color) -> void:
	flashes += 1
	last_flash = color
	if _flash_tween:
		_flash_tween.kill()
	_flash.color = Color(color, settings.flash_alpha * color.a)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, settings.flash_seconds).set_ease(
		Tween.EASE_OUT
	)


func _find(id: StringName) -> Character:
	if id.is_empty() or characters == null:
		return null
	return characters.get_node_or_null(NodePath(id)) as Character


func _peer_of(c: Character) -> int:
	if c and c.input:
		return c.input.get_multiplayer_authority()
	return 0


func _is_local(c: Character) -> bool:
	return c != null and c.input != null and c.input.is_multiplayer_authority() and _has_local()


func _has_local() -> bool:
	return Network.has_local_player()


func _local() -> Character:
	if characters == null:
		return null
	for child in characters.get_children():
		if child is Character and _is_local(child):
			return child
	return null


func dump_state() -> Dictionary:
	return {
		"played": played.duplicate(),
		"last": String(last),
		"shakes": shakes,
		"flashes": flashes,
		"vibrations": vibrations,
		"bursts": bursts,
		"flash_alpha": snappedf(_flash.color.a, 0.01),
	}
