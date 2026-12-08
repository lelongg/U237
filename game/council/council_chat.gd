class_name CouncilChat
extends Node

signal message_received(sender: String, text: String, dead: bool)

const EMOTES := {
	"Vu !": "Je l'ai vu !",
	"Innocent": "Je suis innocent !",
	"Je passe": "Je passe.",
}
const ACCUSE_FORMAT := "J'accuse %s !"
const HISTORY_SIZE := 40

@export var settings: CouncilSettings
@export var council: Council
@export var roster: Roster
@export var characters: Node3D
@export var local_id := &"Player"

var lines: Array[Dictionary] = []

var _last_sent := {}
var _clock := 0.0


func _ready() -> void:
	add_to_group("dumpable")
	council.stage_changed.connect(_on_stage_changed)


func _process(delta: float) -> void:
	_clock += delta


func submit(text: String) -> void:
	if multiplayer.is_server():
		send_as(local_id, text)
	else:
		_request_send.rpc_id(1, text)


func accuse(target: StringName) -> void:
	submit(ACCUSE_FORMAT % roster.display_name_of(target))


func can_chat(sender: StringName) -> bool:
	return council.is_running() and roster.has_player(sender)


func send_as(sender: StringName, text: String) -> bool:
	if not multiplayer.is_server() or not can_chat(sender):
		return false
	var clean := text.strip_edges().replace("\n", " ").left(settings.chat_max_length)
	if clean.is_empty() or _clock - _last_sent.get(sender, -INF) < settings.chat_cooldown:
		return false
	_last_sent[sender] = _clock
	var dead := not roster.is_alive(sender)
	var name := roster.display_name_of(sender)
	if not dead or not roster.is_alive(local_id):
		_receive(name, clean, dead)
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	for child in characters.get_children():
		var input := child.get_node_or_null("PlayerInput")
		if not child is Character or input == null:
			continue
		var peer := input.get_multiplayer_authority()
		if peer == 1 or not peer in multiplayer.get_peers():
			continue
		if not dead or not roster.is_alive(child.name):
			_receive.rpc_id(peer, name, clean, dead)
	return true


func announce(sender: String, text: String) -> void:
	if not multiplayer.is_server():
		return
	_receive(sender, text, false)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_receive.rpc(sender, text, false)


func dump_state() -> Dictionary:
	var heard := {}
	for line in lines:
		heard[line["text"]] = heard.get(line["text"], 0) + 1
	return {
		"count": lines.size(),
		"last": "%s: %s" % [lines[-1]["from"], lines[-1]["text"]] if lines else "",
		"heard": heard,
		"dead_lines": lines.filter(func(line: Dictionary) -> bool: return line["dead"]).size(),
	}


func _on_stage_changed(stage: Council.Stage) -> void:
	if stage == Council.Stage.GATHERING:
		lines.clear()
		_last_sent.clear()


func _sender_for(peer: int) -> StringName:
	for child in characters.get_children():
		var input := child.get_node_or_null("PlayerInput")
		if (
			child is Character
			and input
			and not input.autopilot
			and input.get_multiplayer_authority() == peer
		):
			return child.name
	return Council.NOBODY


@rpc("any_peer", "call_remote", "reliable")
func _request_send(text: String) -> void:
	var sender := _sender_for(multiplayer.get_remote_sender_id())
	if sender != Council.NOBODY:
		send_as(sender, text)


@rpc("authority", "call_remote", "reliable")
func _receive(sender: String, text: String, dead: bool) -> void:
	lines.append({"from": sender, "text": text, "dead": dead})
	if lines.size() > HISTORY_SIZE:
		lines.pop_front()
	message_received.emit(sender, text, dead)
