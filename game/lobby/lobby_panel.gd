class_name LobbyPanel
extends CanvasLayer

signal name_submitted(value: String)
signal ready_toggled(value: bool)
signal start_pressed
signal role_chosen(role_id: String)
signal invite_pressed
signal leave_pressed
signal online_pressed

const CONNECTING_TEXT := "Connexion au serveur… (jusqu'à 1 min s'il dormait)"
const UNREACHABLE_TEXT := "Serveur injoignable : partie solo.\n"
const LEAVE_TEXT := "Quitter la salle"
const CANCEL_TEXT := "Annuler"
const SOLO_TEXT := "Partie solo : %d villageois simulés vous accompagnent."
const HOST_TEXT := "Lancez quand tout le monde est là, ou attendez que tous soient prêts."
const GUEST_TEXT := "En attente de %s (hôte), ou que tous soient prêts."
const BOTS_TEXT := "\n%d villageois simulés compléteront la partie."
const COUNTDOWN_TEXT := "La partie commence dans %d…"
const LAST_RESULT_TEXT := "Partie précédente : %s"
const HOST_TAG := "  (hôte)"
const READY_TAG := "  ✔ prêt"
const YOU_TAG := "  ← vous"
const RANDOM_TITLE := "Au hasard"
const RANDOM_INTRO := "Un rôle encore libre vous est tiré au sort au lancement."
const ROLE_TAG := "  · %s"
const ROLE_BUTTON_SIZE := Vector2(0, 40)
const ROOM_TEXT := "Salon %s"
const INVITE_TEXT := "Inviter"
const INVITE_DONE_TEXT := {"shared": "Invitation envoyée ✔", "copied": "Lien copié ✔"}

var _role_buttons := {}

@onready var backdrop: Control = %Backdrop
@onready var frame: Control = $Backdrop/Frame
@onready var name_edit: LineEdit = %NameEdit
@onready var player_list: VBoxContainer = %PlayerList
@onready var status_label: Label = %StatusLabel
@onready var result_label: Label = %ResultLabel
@onready var ready_button: Button = %ReadyButton
@onready var start_button: Button = %StartButton
@onready var leave_button: Button = %LeaveButton
@onready var online_button: Button = %OnlineButton
@onready var settings_button: Button = %SettingsButton
@onready var spectator_banner: Control = %SpectatorBanner
@onready var role_grid: GridContainer = %RoleGrid
@onready var role_intro: Label = %RoleIntro
@onready var invite_row: Control = %InviteRow
@onready var room_code_label: Label = %RoomCodeLabel
@onready var invite_button: Button = %InviteButton
@onready var invite_link: LineEdit = %InviteLink


func _ready() -> void:
	add_to_group("lobby_panel")
	name_edit.text_submitted.connect(_submit_name)
	name_edit.focus_exited.connect(func() -> void: _submit_name(name_edit.text))
	ready_button.toggled.connect(func(on: bool) -> void: ready_toggled.emit(on))
	start_button.pressed.connect(func() -> void: start_pressed.emit())
	invite_button.pressed.connect(func() -> void: invite_pressed.emit())
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())
	online_button.pressed.connect(func() -> void: online_pressed.emit())
	settings_button.pressed.connect(Settings.open_panel)
	var ids: Array = [Lobby.RANDOM_ROLE] + Match.ROLES.keys()
	for role_id: String in ids:
		var button := Button.new()
		button.name = "Role_" + (role_id if role_id else "random")
		button.text = _role_title(role_id)
		button.toggle_mode = true
		button.custom_minimum_size = ROLE_BUTTON_SIZE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.theme_type_variation = &"SmallButton"
		button.pressed.connect(func() -> void: role_chosen.emit(role_id))
		role_grid.add_child(button)
		_role_buttons[role_id] = button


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
	start_button.visible = lobby.is_local_host() and waiting and not me.is_empty()
	leave_button.visible = Network.mode == Network.Mode.CLIENT
	leave_button.text = CANCEL_TEXT if me.is_empty() else LEAVE_TEXT
	online_button.visible = Network.online_offered and Network.mode == Network.Mode.SOLO and waiting
	start_button.text = "Commencer" if solo else "Lancer la partie"
	status_label.text = _status(lobby, me)
	invite_row.visible = not solo and not lobby.room_code.is_empty()
	room_code_label.text = ROOM_TEXT % lobby.room_code
	result_label.text = LAST_RESULT_TEXT % lobby.last_result if lobby.last_result else ""
	_refresh_roles(lobby, me, waiting)


func show_invite(text: String, status: String) -> void:
	invite_button.text = INVITE_DONE_TEXT.get(status, INVITE_TEXT)
	invite_link.text = text
	invite_link.visible = status not in INVITE_DONE_TEXT
	if invite_link.visible:
		invite_link.grab_focus()
		invite_link.select_all()


func online_in_frame() -> bool:
	return frame.get_global_rect().encloses(online_button.get_global_rect())


func role_button(role_id: String) -> Button:
	return _role_buttons.get(role_id) as Button


func _refresh_roles(lobby: Lobby, me: Dictionary, waiting: bool) -> void:
	var mine: String = me.get("role", Lobby.RANDOM_ROLE)
	for role_id: String in _role_buttons:
		var button := _role_buttons[role_id] as Button
		var holder := lobby.role_holder(role_id)
		button.set_pressed_no_signal(role_id == mine)
		button.disabled = (
			not waiting or me.is_empty() or (holder != 0 and holder != multiplayer.get_unique_id())
		)
	if mine == Lobby.RANDOM_ROLE:
		role_intro.text = RANDOM_INTRO
	else:
		role_intro.text = Match.power_text(mine)


func _role_title(role_id: String) -> String:
	if role_id == Lobby.RANDOM_ROLE:
		return RANDOM_TITLE
	return Match.ROLES.get(role_id, {}).get("title", Match.VILLAGER_TITLE)


func _status(lobby: Lobby, me: Dictionary) -> String:
	if me.is_empty():
		return CONNECTING_TEXT
	if lobby.state == Lobby.State.COUNTDOWN:
		return COUNTDOWN_TEXT % ceili(lobby.countdown)
	if lobby.is_solo():
		var solo_text := SOLO_TEXT % lobby.bots_needed()
		return UNREACHABLE_TEXT + solo_text if Network.fell_back else solo_text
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
		var role_id: String = p.get("role", Lobby.RANDOM_ROLE)
		if role_id != Lobby.RANDOM_ROLE:
			text += ROLE_TAG % _role_title(role_id)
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
