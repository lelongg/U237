class_name Match
extends Node

const BOT_SCENE := preload("res://bot/bot.tscn")
const PALETTE := [
	Color(0.9, 0.3, 0.2),
	Color(0.25, 0.45, 0.85),
	Color(0.95, 0.8, 0.25),
	Color(0.3, 0.7, 0.35),
	Color(0.7, 0.35, 0.75),
	Color(0.95, 0.95, 0.9),
	Color(0.3, 0.75, 0.8),
	Color(0.95, 0.55, 0.2),
	Color(0.55, 0.35, 0.2),
	Color(0.9, 0.5, 0.65),
]
const SPAWN_RADIUS := 6.0
const BOT_NAMES := [
	"Agnès", "Bastien", "Clémence", "Dimitri", "Eudes", "Fanny", "Gaspard", "Hortense", "Isaure"
]

@export var bot_count := 5
@export var rng_seed := 237
@export var characters: Node3D
@export var district: District

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = rng_seed
	var player := characters.get_node("Player") as Character
	player.set_color(PALETTE[0])
	player.display_name = "Vous"
	for i in bot_count:
		var bot := BOT_SCENE.instantiate() as Character
		bot.name = "Bot%d" % (i + 1)
		var angle := TAU * (i + 1) / (bot_count + 1)
		bot.position = Vector3(sin(angle), 0, cos(angle)) * SPAWN_RADIUS + Vector3.UP
		characters.add_child(bot)
		bot.set_color(PALETTE[(i + 1) % PALETTE.size()])
		bot.display_name = BOT_NAMES[i % BOT_NAMES.size()]
		var brain := bot.get_node("BotBrain") as BotBrain
		brain.rng.seed = rng.randi()
		brain.waypoints = district.WAYPOINTS
