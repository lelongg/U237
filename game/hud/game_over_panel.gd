class_name GameOverPanel
extends CanvasLayer

const TITLES := {
	Roster.Team.VILLAGE: "Le village l'emporte",
	Roster.Team.MUE: "La Mue l'emporte",
}
const TEAM_LABELS := {Roster.Team.VILLAGE: "Village", Roster.Team.MUE: "Mue"}
const TEAM_COLORS := {
	Roster.Team.VILLAGE: Color(0.96, 0.72, 0.38),
	Roster.Team.MUE: Color(0.9, 0.35, 0.3),
}
const WON_TEXT := "Victoire ! Votre camp l'emporte."
const LOST_TEXT := "Défaite : votre camp a perdu."
const HEADERS := ["Joueur", "Rôle", "Camp", "Sort"]
const ALIVE_TEXT := "vivant"
const DEAD_TEXT := "mort"
const RETURN_TEXT := "Retour à la salle d'attente dans %d s."
const SETTINGS: LobbySettings = preload("res://lobby/lobby_settings.tres")

var _return_left := -1.0

@onready var root: Control = %Root
@onready var title_label: Label = %TitleLabel
@onready var outcome_label: Label = %OutcomeLabel
@onready var reason_label: Label = %ReasonLabel
@onready var table: GridContainer = %RolesTable
@onready var return_label: Label = %ReturnLabel


func _ready() -> void:
	add_to_group("dumpable")
	root.hide()


func _process(delta: float) -> void:
	if _return_left < 0.0:
		return
	_return_left = maxf(0.0, _return_left - delta)
	return_label.text = RETURN_TEXT % ceili(_return_left)


func show_result(winner: Roster.Team, reason: String, roster: Roster, local_id := &"") -> void:
	title_label.text = TITLES[winner]
	reason_label.text = reason
	outcome_label.visible = roster.ids().has(local_id)
	if outcome_label.visible:
		var won := roster.team_of(local_id) == winner
		outcome_label.text = WON_TEXT if won else LOST_TEXT
		outcome_label.add_theme_color_override("font_color", TEAM_COLORS[winner])
	for child in table.get_children():
		child.queue_free()
	for header: String in HEADERS:
		_cell(header, Color(0.75, 0.7, 0.62))
	for id in roster.ids():
		var team := roster.team_of(id)
		var alive := roster.is_alive(id)
		var shade := Color(0.93, 0.89, 0.82) if alive else Color(0.6, 0.57, 0.53)
		_cell(roster.display_name_of(id), shade)
		_cell(roster.role_of(id) if roster.role_of(id) else "Villageois", shade)
		_cell(TEAM_LABELS[team], TEAM_COLORS[team])
		_cell(ALIVE_TEXT if alive else DEAD_TEXT, shade)
	var returns := true
	for arg in OS.get_cmdline_user_args():
		returns = returns and not arg.begins_with("--autostart")
	_return_left = SETTINGS.return_delay if returns else -1.0
	return_label.visible = returns
	root.show()


func dump_state() -> Dictionary:
	return {
		"visible": root.visible,
		"title": title_label.text,
		"outcome": outcome_label.text if outcome_label.visible else "",
		"rows": table.get_child_count() / table.columns - 1,
	}


func _cell(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	label.add_theme_color_override("font_color", color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(label)
