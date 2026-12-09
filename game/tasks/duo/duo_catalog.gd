class_name DuoCatalog
extends RefCounted

const GAMES := {
	"blind_bucket": preload("res://tasks/duo/blind_bucket_game.gd"),
	"dictated_delivery": preload("res://tasks/duo/dictated_delivery_game.gd"),
	"crosscut_saw": preload("res://tasks/duo/crosscut_saw_game.gd"),
	"tangled_ropes": preload("res://tasks/duo/tangled_ropes_game.gd"),
	"stuck_wheel": preload("res://tasks/duo/stuck_wheel_game.gd"),
	"wedge_maul": preload("res://tasks/duo/wedge_maul_game.gd"),
	"beam_pump": preload("res://tasks/duo/beam_pump_game.gd"),
	"fog_cart": preload("res://tasks/duo/fog_cart_game.gd"),
	"log_notebook": preload("res://tasks/duo/log_notebook_game.gd"),
}


static func create_game(game_id: String) -> DuoGame:
	if not GAMES.has(game_id):
		return null
	return (GAMES[game_id] as GDScript).new() as DuoGame


static func is_duo(game_id: String) -> bool:
	return GAMES.has(game_id)
