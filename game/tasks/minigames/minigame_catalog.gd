class_name MinigameCatalog
extends RefCounted

const GAMES := {
	"sort_ore": ["Trier le minerai", preload("res://tasks/minigames/sort_ore.gd"), 6],
	"distill_remedy":
	["Distiller le remède", preload("res://tasks/minigames/distill_remedy.gd"), 6],
	"sweep_square": ["Balayer la place", preload("res://tasks/minigames/sweep_square.gd"), 5],
	"read_ashes": ["Lire les cendres", preload("res://tasks/minigames/read_ashes.gd"), 3],
	"listen_doors": ["Écouter aux portes", preload("res://tasks/minigames/listen_doors.gd"), 3],
	"fletch_bolts": ["Empenner les carreaux", preload("res://tasks/minigames/fletch_bolts.gd"), 5],
	"grease_crossbow":
	["Graisser l'arbalète", preload("res://tasks/minigames/grease_crossbow.gd"), 3],
	"wind_crossbow": ["Bander l'arbalète", preload("res://tasks/minigames/wind_crossbow.gd"), 3],
	"herb_mortar": ["Piler les herbes", preload("res://tasks/minigames/herb_mortar.gd"), 5],
	"light_candles": ["Allumer les cierges", preload("res://tasks/minigames/light_candles.gd"), 3],
	"match_keys": ["Trier les clés", preload("res://tasks/minigames/match_keys.gd"), 4],
	"slam_shutters": ["Claquer les volets", preload("res://tasks/minigames/slam_shutters.gd"), 6],
	"pick_pocket": ["Faire les poches", preload("res://tasks/minigames/pick_pocket.gd"), 3],
	"sneak_shadows": ["Filer dans l'ombre", preload("res://tasks/minigames/sneak_shadows.gd"), 4],
	"relight_lanterns": ["Faire la ronde", preload("res://tasks/minigames/relight_lanterns.gd"), 5],
	"ring_carillon": ["Accorder le carillon", preload("res://tasks/minigames/ring_carillon.gd"), 6],
	"shoo_pigeons": ["Chasser les pigeons", preload("res://tasks/minigames/shoo_pigeons.gd"), 5],
	"arm_trap": ["Armer le piège", preload("res://tasks/minigames/arm_trap.gd"), 3],
	"shore_gallery": ["Étayer la galerie", preload("res://tasks/minigames/shore_gallery.gd"), 4],
	"recipe_rush": ["Recette express", preload("res://tasks/minigames/recipe_rush.gd"), 3],
	"stir_cauldron": ["Remuer le chaudron", preload("res://tasks/minigames/stir_cauldron.gd"), 4],
	"sort_parcels": ["Trier les colis", preload("res://tasks/minigames/sort_parcels.gd"), 5],
	"tie_load": ["Arrimer la charge", preload("res://tasks/minigames/tie_load.gd"), 4],
	"scrub_laundry": ["Laver le linge", preload("res://tasks/minigames/scrub_laundry.gd"), 3],
	"whack_rats": ["Chasser les rats", preload("res://tasks/minigames/whack_rats.gd"), 6],
	"stack_logs": ["Empiler les bûches", preload("res://tasks/minigames/stack_logs.gd"), 5],
	"saw_log": ["Scier la bûche", preload("res://tasks/minigames/saw_log.gd"), 3],
	"juggle_lantern":
	["Jongler avec la lanterne", preload("res://tasks/minigames/juggle_lantern.gd"), 4],
	"balance_torch": ["Torche en équilibre", preload("res://tasks/minigames/balance_torch.gd"), 4],
	"oil_bell": ["Huiler la cloche", preload("res://tasks/minigames/oil_bell.gd"), 4],
	"crank_well": ["Remonter le puits", preload("res://tasks/minigames/crank_well.gd"), 4],
	"chop_wood": ["Fendre le bois", preload("res://tasks/minigames/chop_wood.gd"), 4],
	"stack_crates": ["Décharger la charrette", preload("res://tasks/minigames/stack_crates.gd"), 5],
}
const POOLS := {
	"miner": ["sort_ore", "arm_trap", "shore_gallery"],
	"apothecary": ["distill_remedy", "recipe_rush", "stir_cauldron"],
	"villager": ["sweep_square"],
	"seer": ["read_ashes", "herb_mortar", "light_candles"],
	"little_girl": ["listen_doors", "pick_pocket", "sneak_shadows"],
	"hunter": ["fletch_bolts", "grease_crossbow", "wind_crossbow"],
	"guard": ["relight_lanterns", "match_keys", "slam_shutters"],
	"bellringer": ["oil_bell", "ring_carillon", "shoo_pigeons"],
	"well": ["crank_well", "scrub_laundry", "whack_rats"],
	"woodpile": ["chop_wood", "stack_logs", "saw_log"],
	"cart": ["stack_crates", "sort_parcels", "tie_load"],
}


static func has_game(game_id: String) -> bool:
	return GAMES.has(game_id)


static func title(game_id: String) -> String:
	return GAMES[game_id][0] if GAMES.has(game_id) else ""


static func create(game_id: String) -> TaskMinigame:
	return (GAMES[game_id][1] as GDScript).new() as TaskMinigame


static func steps(game_id: String) -> int:
	return GAMES[game_id][2] if GAMES.has(game_id) else 1


static func pool(station_id: String) -> Array:
	return POOLS.get(station_id, [])
