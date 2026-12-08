class_name LobbyPanel
extends CanvasLayer

signal name_submitted(value: String)
signal ready_toggled(value: bool)
signal start_pressed
signal role_chosen(role_id: String)
signal invite_pressed
signal leave_pressed
signal online_pressed
signal create_pressed
signal join_pressed(code: String)
signal solo_pressed
signal cancel_launch_pressed
signal rules_changed(data: Dictionary)
signal sandbox_launched(config: Dictionary)

const CONNECTING_TEXT := "Connexion au serveur… (jusqu'à 1 min s'il dormait)"
const RECONNECTING_TEXT := "Connexion perdue : retour au salon %s…"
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
const FORCED_RANDOM_INTRO := "L'hôte a imposé le hasard : rôles tirés au sort au lancement."
const ROLE_TAG := "  · %s"
const ROLE_BUTTON_SIZE := Vector2(0, 40)
const ROOM_TEXT := "Salon %s"
const INVITE_TEXT := "Inviter"
const READY_TEXT := "Prêt"
const UNREADY_TEXT := "Annuler « Prêt »"
const CANCEL_LAUNCH_TEXT := "Annuler le lancement"
const HOME_HINT_TEXT := "Créez une partie et invitez vos amis, ou tapez le code qu'on vous a donné."
const LAST_ROOM_TEXT := "Votre dernier salon était %s : touchez Rejoindre pour y revenir."
const NAME_PROMPT := "Votre nom"
const CODE_PROMPT := "Code du salon"
const INVITE_DONE_TEXT := {"shared": "Invitation envoyée ✔", "copied": "Lien copié ✔"}
const MINIGAME_BUTTON_SIZE := Vector2(130, 44)
const MINIGAME_BUTTON_MARGIN := 24.0

var rules_panel := MatchRulesPanel.new()
var rules_summary := ""

var _role_buttons := {}
var _counting := false
var _qr_code := ""
var _qr_url := ""
var _minigame_lab: MinigameLab
var _minigame_button: Button
var _sandbox_panel: SandboxPanel
var _sandbox_button: Button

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
@onready var home_settings_button: Button = %HomeSettingsButton
@onready var spectator_banner: Control = %SpectatorBanner
@onready var role_grid: GridContainer = %RoleGrid
@onready var role_intro: Label = %RoleIntro
@onready var invite_row: Control = %InviteRow
@onready var room_code_label: Label = %RoomCodeLabel
@onready var invite_button: Button = %InviteButton
@onready var invite_link: LineEdit = %InviteLink
@onready var home: Control = %Home
@onready var qr_box: Control = %QrBox
@onready var qr_button: TextureButton = %QrButton
@onready var qr_overlay: Control = %QrOverlay
@onready var qr_large: TextureRect = %QrLarge
@onready var qr_title: Label = %QrTitle
@onready var home_name_edit: LineEdit = %HomeNameEdit
@onready var code_edit: LineEdit = %CodeEdit
@onready var home_status: Label = %HomeStatus
@onready var create_button: Button = %CreateButton
@onready var join_button: Button = %JoinButton
@onready var solo_button: Button = %SoloButton
@onready var rules_button: Button = %RulesButton


func _ready() -> void:
	add_to_group("lobby_panel")
	name_edit.text_submitted.connect(_submit_name)
	name_edit.focus_exited.connect(func() -> void: _submit_name(name_edit.text))
	ready_button.toggled.connect(func(on: bool) -> void: ready_toggled.emit(on))
	start_button.pressed.connect(_on_start_pressed)
	invite_button.pressed.connect(func() -> void: invite_pressed.emit())
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())
	online_button.pressed.connect(func() -> void: online_pressed.emit())
	create_button.pressed.connect(func() -> void: create_pressed.emit())
	join_button.pressed.connect(_submit_code)
	code_edit.text_submitted.connect(func(_text: String) -> void: _submit_code())
	code_edit.text_changed.connect(_clean_code_text)
	solo_button.pressed.connect(func() -> void: solo_pressed.emit())
	home_name_edit.text_submitted.connect(_submit_name)
	home_name_edit.focus_exited.connect(func() -> void: _submit_name(home_name_edit.text))
	TextPrompt.attach(name_edit, NAME_PROMPT)
	TextPrompt.attach(home_name_edit, NAME_PROMPT)
	TextPrompt.attach(code_edit, CODE_PROMPT, true, false)
	settings_button.pressed.connect(Settings.open_panel)
	home_settings_button.pressed.connect(Settings.open_panel)
	_add_minigame_lab()
	qr_button.pressed.connect(show_qr)
	rules_panel.name = "MatchRulesPanel"
	add_child(rules_panel)
	rules_panel.rules_changed.connect(func(data: Dictionary) -> void: rules_changed.emit(data))
	rules_button.pressed.connect(rules_panel.show)
	qr_overlay.gui_input.connect(_on_qr_overlay_input)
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


func _add_minigame_lab() -> void:
	if not MinigameLab.enabled():
		return
	_minigame_lab = MinigameLab.new()
	add_child(_minigame_lab)
	_minigame_button = _corner_button("MinigamesButton", "Mini-jeux", 0, open_minigames)
	_sandbox_panel = SandboxPanel.new()
	_sandbox_panel.launched.connect(sandbox_launched.emit)
	add_child(_sandbox_panel)
	_sandbox_button = _corner_button("SandboxButton", "Bac à sable", 1, open_sandbox)


func _corner_button(node_name: String, text: String, index: int, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = &"SmallButton"
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	var left := MINIGAME_BUTTON_MARGIN + index * (MINIGAME_BUTTON_SIZE.x + MINIGAME_BUTTON_MARGIN)
	button.offset_left = left
	button.offset_right = left + MINIGAME_BUTTON_SIZE.x
	button.offset_top = -MINIGAME_BUTTON_MARGIN - MINIGAME_BUTTON_SIZE.y
	button.offset_bottom = -MINIGAME_BUTTON_MARGIN
	button.pressed.connect(action)
	backdrop.add_child(button)
	return button


func open_minigames() -> void:
	if _minigame_lab:
		_minigame_lab.open()


func open_sandbox() -> void:
	if _sandbox_panel:
		_sandbox_panel.open()


func is_shown() -> bool:
	return backdrop.visible


func home_name() -> String:
	return home_name_edit.text


func refresh(lobby: Lobby) -> void:
	var playing := lobby.state == Lobby.State.PLAYING
	backdrop.visible = not playing
	spectator_banner.visible = lobby.is_spectating()
	if playing:
		qr_overlay.hide()
		rules_panel.hide()
		return
	home.visible = Network.home_offered()
	frame.visible = not home.visible
	if _minigame_button:
		_minigame_button.visible = frame.visible
		_sandbox_button.visible = lobby.is_solo()
	if home.visible:
		_refresh_home(lobby)
		return
	var me := lobby.local_player()
	if not name_edit.has_focus():
		name_edit.text = me.get("name", lobby.local_name)
	_fill_list(lobby)
	var solo := lobby.is_solo()
	var waiting := lobby.state == Lobby.State.WAITING
	ready_button.visible = not solo and not me.is_empty()
	var counting := lobby.state == Lobby.State.COUNTDOWN
	_counting = counting
	ready_button.disabled = not (waiting or counting)
	ready_button.set_pressed_no_signal(me.get("ready", false))
	ready_button.text = UNREADY_TEXT if ready_button.button_pressed else READY_TEXT
	start_button.visible = lobby.is_local_host() and (waiting or counting) and not me.is_empty()
	leave_button.visible = Network.mode == Network.Mode.CLIENT
	leave_button.text = CANCEL_TEXT if me.is_empty() else LEAVE_TEXT
	online_button.visible = Network.online_offered and Network.mode == Network.Mode.SOLO and waiting
	start_button.text = "Commencer" if solo else "Lancer la partie"
	if counting:
		start_button.text = CANCEL_LAUNCH_TEXT
	status_label.text = _status(lobby, me)
	_refresh_rules(lobby, waiting)
	invite_row.visible = not solo and not lobby.room_code.is_empty()
	room_code_label.text = ROOM_TEXT % lobby.room_code
	_refresh_qr(lobby.room_code if invite_row.visible else "")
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


func show_qr() -> void:
	if _qr_code.is_empty():
		return
	qr_title.text = ROOM_TEXT % _qr_code
	qr_overlay.show()


func hide_qr() -> void:
	qr_overlay.hide()


func qr_url() -> String:
	return _qr_url if qr_box.visible else ""


func _refresh_qr(code: String) -> void:
	qr_box.visible = not code.is_empty()
	if code.is_empty():
		qr_overlay.hide()
	if code == _qr_code:
		return
	_qr_code = code
	_qr_url = Invite.qr_link(code) if code else ""
	var texture: Texture2D = Invite.qr_texture(_qr_url) if _qr_url else null
	qr_button.texture_normal = texture
	qr_large.texture = texture
	qr_box.visible = texture != null


func _on_qr_overlay_input(event: InputEvent) -> void:
	var tap := event is InputEventScreenTouch or event is InputEventMouseButton
	if tap and event.is_pressed():
		qr_overlay.accept_event()
		hide_qr()


func enter_code(text: String) -> void:
	code_edit.text = text
	_clean_code_text(text)


func home_in_view() -> bool:
	return home.get_viewport_rect().encloses(home.get_global_rect())


func tap_points() -> Dictionary:
	var points := {}
	for button: Control in [
		create_button,
		join_button,
		solo_button,
		code_edit,
		home_name_edit,
		ready_button,
		start_button,
		leave_button,
		online_button,
		invite_button,
		rules_button,
	]:
		if button.is_visible_in_tree():
			var center := button.get_global_rect().get_center()
			points[button.name] = [roundi(center.x), roundi(center.y)]
	return points


func _refresh_rules(lobby: Lobby, waiting: bool) -> void:
	var auto := Match.PARTY_TABLE.for_count(maxi(lobby.players.size(), lobby.min_characters))
	rules_panel.show_rules(lobby.rules, lobby.is_local_host() and waiting, auto)
	rules_summary = MatchRulesPanel.summary(lobby.rules, auto)
	if lobby.rules.to_dict() != MatchRules.new().to_dict():
		status_label.text += "\n" + rules_summary


func role_button(role_id: String) -> Button:
	return _role_buttons.get(role_id) as Button


func _refresh_roles(lobby: Lobby, me: Dictionary, waiting: bool) -> void:
	var mine: String = me.get("role", Lobby.RANDOM_ROLE)
	for role_id: String in _role_buttons:
		var button := _role_buttons[role_id] as Button
		var holder := lobby.role_holder(role_id)
		button.set_pressed_no_signal(role_id == mine)
		var allowed := (
			role_id == Lobby.RANDOM_ROLE
			or (lobby.rules.role_choice and lobby.rules.allows_role(role_id))
		)
		button.visible = role_id == Lobby.RANDOM_ROLE or lobby.rules.allows_role(role_id)
		button.disabled = (
			not allowed
			or not waiting
			or me.is_empty()
			or (holder != 0 and holder != multiplayer.get_unique_id())
		)
	if not lobby.rules.role_choice:
		role_intro.text = FORCED_RANDOM_INTRO
	elif mine == Lobby.RANDOM_ROLE:
		role_intro.text = RANDOM_INTRO
	else:
		role_intro.text = Match.power_text(mine)


func _role_title(role_id: String) -> String:
	if role_id == Lobby.RANDOM_ROLE:
		return RANDOM_TITLE
	return Match.ROLES.get(role_id, {}).get("title", Match.VILLAGER_TITLE)


func _status(lobby: Lobby, me: Dictionary) -> String:
	if me.is_empty():
		if Network.reconnecting:
			return RECONNECTING_TEXT % Network.wanted_room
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


func _refresh_home(lobby: Lobby) -> void:
	if not home_name_edit.has_focus():
		home_name_edit.text = lobby.local_name
	var remembered := Network.wanted_room if Network.wanted_room else lobby.last_room
	if code_edit.text.is_empty() and not code_edit.has_focus() and remembered:
		code_edit.text = remembered
	join_button.disabled = Invite.clean_code(code_edit.text).is_empty()
	if Network.notice:
		home_status.text = Network.notice
	elif lobby.last_room:
		home_status.text = LAST_ROOM_TEXT % lobby.last_room
	else:
		home_status.text = HOME_HINT_TEXT


func _on_start_pressed() -> void:
	if _counting:
		cancel_launch_pressed.emit()
	else:
		start_pressed.emit()


func _submit_code() -> void:
	var code := Invite.clean_code(code_edit.text)
	if code:
		join_pressed.emit(code)


func _clean_code_text(text: String) -> void:
	var clean := Invite.clean_code(text)
	if clean != text:
		var caret := code_edit.caret_column
		code_edit.text = clean
		code_edit.caret_column = mini(caret, clean.length())
	join_button.disabled = clean.is_empty()


func _submit_name(value: String) -> void:
	name_submitted.emit(value)
