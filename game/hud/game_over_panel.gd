class_name GameOverPanel
extends CanvasLayer

const TITLES := {
	Roster.Team.VILLAGE: "Le village l'emporte",
	Roster.Team.MUE: "La Mue l'emporte",
}
const TEAM_LABELS := {Roster.Team.VILLAGE: "village", Roster.Team.MUE: "porteur de la Mue"}

@onready var root: Control = %Root
@onready var title_label: Label = %TitleLabel
@onready var reason_label: Label = %ReasonLabel
@onready var roles_label: Label = %RolesLabel


func _ready() -> void:
	root.hide()


func show_result(winner: Roster.Team, reason: String, roster: Roster) -> void:
	title_label.text = TITLES[winner]
	reason_label.text = reason
	var lines: PackedStringArray = []
	for id in roster.ids():
		var fate := "" if roster.is_alive(id) else " (mort)"
		var role := roster.role_of(id)
		var who := (
			"%s (%s)" % [roster.display_name_of(id), role] if role else roster.display_name_of(id)
		)
		lines.append("%s : %s%s" % [who, TEAM_LABELS[roster.team_of(id)], fate])
	roles_label.text = "\n".join(lines)
	root.show()
