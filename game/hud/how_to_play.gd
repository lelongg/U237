class_name HowToPlay
extends Control

const PAGES := [
	{
		"title": "Le jour",
		"text":
		(
			"On travaille et on enquête. Faites vos deux tâches (touchez Travailler près du "
			+ "poste ; la tâche à deux se fait avec qui vient au poste) pour charger votre "
			+ "pouvoir de nuit. Approchez-vous des traces pour trouver des indices : "
			+ "ils disent où et quand, jamais qui."
		),
	},
	{
		"title": "La nuit",
		"text":
		(
			"Le porteur de la Mue peut se changer en Rongeur à l'abri des regards et dévorer quelqu'un, "
			+ "ou le mordre une fois par partie : le mordu porte sa marque et peut devenir porteur. "
			+ "Les rôles à pouvoir agissent : "
			+ "le Prêcheur sonde, le Chasseur tire."
		),
	},
	{
		"title": "Le conseil",
		"text":
		(
			"La cloche réunit tout le monde au beffroi. On débat et chacun vote en secret, pour brûler "
			+ "ou pour examiner : l'examen montre à tous si la cible porte une marque de morsure, "
			+ "sans bûcher ce jour-là. Le village gagne en brûlant la Mue ou en tenant jusqu'à la dernière "
			+ "aube ; la Mue gagne quand elle est aussi nombreuse que les vivants."
		),
	},
]

var page := 0

@onready var title_label: Label = %PageTitle
@onready var text_label: Label = %PageText
@onready var counter_label: Label = %PageCounter
@onready var previous_button: Button = %PreviousButton
@onready var next_button: Button = %NextButton
@onready var close_button: Button = %CloseButton


func _ready() -> void:
	add_to_group("dumpable")
	previous_button.pressed.connect(_turn.bind(-1))
	next_button.pressed.connect(_turn.bind(1))
	close_button.pressed.connect(hide)
	hide()


func open() -> void:
	page = 0
	_show_page()
	show()


func dump_state() -> Dictionary:
	return {"visible": visible, "page": page, "title": title_label.text}


func _turn(step: int) -> void:
	page = clampi(page + step, 0, PAGES.size() - 1)
	_show_page()


func _show_page() -> void:
	title_label.text = PAGES[page]["title"]
	text_label.text = PAGES[page]["text"]
	counter_label.text = "%d / %d" % [page + 1, PAGES.size()]
	previous_button.disabled = page == 0
	next_button.disabled = page == PAGES.size() - 1
