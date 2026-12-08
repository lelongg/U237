class_name OnlineMenu
extends CanvasLayer

const CONNECTING_TEXT := "Connexion au serveur… (jusqu'à 1 min s'il dormait)"
const ONLINE_TEXT := "En ligne"
const UNREACHABLE_TEXT := "Serveur injoignable : partie solo"

@onready var box: Control = $Box
@onready var button: Button = %OnlineButton
@onready var cancel_button: Button = %CancelButton
@onready var status_label: Label = %StatusLabel


func _ready() -> void:
	add_to_group("dumpable")
	button.pressed.connect(go_online)
	cancel_button.pressed.connect(cancel)
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func go_online() -> void:
	Network.join_online()


func cancel() -> void:
	Network.leave()


func dump_state() -> Dictionary:
	return {
		"button_visible": box.visible and button.visible,
		"cancel_visible": box.visible and cancel_button.visible,
		"status": status_label.text,
	}


func _refresh() -> void:
	box.visible = not _lobby_shown()
	button.visible = Network.mode == Network.Mode.SOLO
	cancel_button.visible = Network.is_waiting_for_server()
	if Network.is_waiting_for_server():
		status_label.text = CONNECTING_TEXT
	elif Network.mode == Network.Mode.CLIENT:
		status_label.text = ONLINE_TEXT
	elif Network.fell_back:
		status_label.text = UNREACHABLE_TEXT
	else:
		status_label.text = ""


func _lobby_shown() -> bool:
	var panel := get_tree().get_first_node_in_group("lobby_panel") as LobbyPanel
	return panel != null and panel.is_shown()
