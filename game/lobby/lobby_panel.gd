class_name LobbyPanel
extends CanvasLayer

signal name_submitted(value: String)
signal ready_toggled(value: bool)
signal start_pressed

const CONNECTING_TEXT := "Connexion au serveur…"
const SOLO_TEXT := "Partie solo : %d villageois simulés vous accompagnent."
const HOST_TEXT := "Lancez quand tout le monde est là, ou attendez que tous soient prêts."
const GUEST_TEXT := "En attente de %s (hôte), ou que tous soient prêts."
const BOTS_TEXT := "\n%d villageois simulés compléteront la partie."
const COUNTDOWN_TEXT := "La partie commence dans %d…"
const LAST_RESULT_TEXT := "Partie précédente : %s"
const HOST_TAG := "  (hôte)"
const READY_TAG := "  ✔ prêt"
const YOU_TAG := "  ← vous"

@onready var backdrop: Control = %Backdrop
@onready var name_edit: LineEdit = %NameEdit
@onready var player_list: VBoxContainer = %PlayerList
@onready var status_label: Label = %StatusLabel
@onready var result_label: Label = %ResultLabel
@onready var ready_button: Button = %ReadyButton
@onready var start_button: Button = %StartButton
@onready var spectator_banner: Control = %SpectatorBanner


func _ready() -> void:
	name_edit.text_submitted.connect(_submit_name)
	name_edit.focus_exited.connect(func() -> void: _submit_name(name_edit.text))
	ready_button.toggled.connect(func(on: bool) -> void: ready_toggled.emit(on))
	start_button.pressed.connect(func() -> void: start_pressed.emit())


func is_shown() -> bool:
	return backdrop.visible


func refresh(lobby: Lobby) -> void:
	var playing := lobby.state == Lobby.State.PLAYING
	backdrop.visible = not playing
	spectator_banner.visible = lobby.is_spectating()
	if playing:
		return
	var me := lobby.local_player()
	if not name_edit.has_focus():
		name_edit.text = me.get("name", lobby.local_name)
	_fill_list(lobby)
	var solo := lobby.is_solo()
	var waiting := lobby.state == Lobby.State.WAITING
	ready_button.visible = not solo and not me.is_empty()
	ready_button.disabled = not waiting
	ready_button.set_pressed_no_signal(me.get("ready", false))
	start_button.visible = lobby.is_local_host() and waiting
	start_button.text = "Commencer" if solo else "Lancer la partie"
	status_label.text = _status(lobby, me)
	result_label.text = LAST_RESULT_TEXT % lobby.last_result if lobby.last_result else ""


func _status(lobby: Lobby, me: Dictionary) -> String:
	if me.is_empty():
		return CONNECTING_TEXT
	if lobby.state == Lobby.State.COUNTDOWN:
		return COUNTDOWN_TEXT % ceili(lobby.countdown)
	if lobby.is_solo():
		return SOLO_TEXT % lobby.bots_needed()
	var text := HOST_TEXT
	if not lobby.is_local_host():
		text = GUEST_TEXT % lobby.players.get(lobby.host, {}).get("name", "?")
	if lobby.bots_needed() > 0:
		text += BOTS_TEXT % lobby.bots_needed()
	return text


func _fill_list(lobby: Lobby) -> void:
	var peers: Array = lobby.players.keys()
	peers.sort_custom(
		func(a: int, b: int) -> bool: return lobby.players[a]["order"] < lobby.players[b]["order"]
	)
	while player_list.get_child_count() < peers.size():
		var row := Label.new()
		row.add_theme_font_size_override("font_size", 22)
		row.add_theme_constant_override("outline_size", 6)
		row.add_theme_color_override("font_outline_color", Color.BLACK)
		player_list.add_child(row)
	for i in player_list.get_child_count():
		var row := player_list.get_child(i) as Label
		row.visible = i < peers.size()
		if not row.visible:
			continue
		var peer: int = peers[i]
		var p: Dictionary = lobby.players[peer]
		var text: String = "●  " + p["name"]
		if peer == lobby.host:
			text += HOST_TAG
		if p["ready"]:
			text += READY_TAG
		if peer == multiplayer.get_unique_id():
			text += YOU_TAG
		row.text = text
		row.add_theme_color_override(
			"font_color", Match.PALETTE[int(p["slot"]) % Match.PALETTE.size()]
		)


func _submit_name(value: String) -> void:
	name_submitted.emit(value)
