class_name HowToPlay
extends Control

const PAGES := [
	{
		"title": "Le but",
		"text":
		(
			"Un rongeur se cache parmi les villageois : le porteur de la Mue. "
			+ "Le village gagne en le brûlant au conseil ou en tenant jusqu'à la dernière aube. "
			+ "La Mue gagne quand ses porteurs sont aussi nombreux que les autres vivants."
		),
	},
	{
		"title": "Les commandes",
		"touch":
		(
			"Joystick à gauche pour marcher. Glissez sur la moitié droite de l'écran pour "
			+ "tourner la caméra. Les boutons d'action s'affichent en bas à droite "
			+ "seulement quand une action est possible."
		),
		"text":
		(
			"ZQSD ou WASD pour marcher, clic gauche glissé ou flèches pour la caméra. "
			+ "T : travailler, ouvrir une porte. R : pouvoir. F : muer, E : attaquer, "
			+ "V : mordre, G : effacer la boue."
		),
	},
	{
		"title": "Le jour",
		"text":
		(
			"Faites vos deux tâches : allez au poste, touchez Travailler et jouez le mini-jeu. "
			+ "Elles chargent votre pouvoir de nuit. Approchez-vous des traces pour trouver "
			+ "des indices : ils disent où et quand, jamais qui."
		),
	},
	{
		"title": "La nuit",
		"text":
		(
			"Couvre-feu : chacun rentre chez soi et reçoit une mission secrète, montrée "
			+ "par une colonne de lumière. Les rôles utilisent leur pouvoir. Le porteur "
			+ "peut muer à l'abri des regards et dévorer, ou mordre une fois par partie."
		),
	},
	{
		"title": "Le conseil",
		"text":
		(
			"Tout le monde se réunit au beffroi. Débattez, puis votez en secret : brûler "
			+ "quelqu'un, ou l'examiner pour montrer à tous s'il porte une marque de morsure. "
			+ "Vous pouvez changer d'avis jusqu'au verdict."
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
	text_label.text = PAGES[page].get("touch" if KeyHints.touch else "text", PAGES[page]["text"])
	counter_label.text = "%d / %d" % [page + 1, PAGES.size()]
	previous_button.disabled = page == 0
	next_button.disabled = page == PAGES.size() - 1
