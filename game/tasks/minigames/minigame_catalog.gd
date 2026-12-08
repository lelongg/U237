class_name MinigameCatalog
extends RefCounted

const GAMES := {
	"build_barricade":
	["Dresser la barricade", preload("res://tasks/minigames/build_barricade.gd"), 1],
	"catch_thieves": ["Arrêter les voleurs", preload("res://tasks/minigames/catch_thieves.gd"), 1],
	"pick_pocket": ["Faire les poches", preload("res://tasks/minigames/pick_pocket.gd"), 1],
	"sneak_shadows": ["Filer sur les toits", preload("res://tasks/minigames/sneak_shadows.gd"), 1],
	"pick_lock": ["Crocheter la serrure", preload("res://tasks/minigames/pick_lock.gd"), 1],
	"swing_bell": ["Sonner à la volée", preload("res://tasks/minigames/swing_bell.gd"), 1],
	"beat_carillon": ["Battre le carillon", preload("res://tasks/minigames/beat_carillon.gd"), 1],
	"haul_rope": ["Hisser la cloche", preload("res://tasks/minigames/haul_rope.gd"), 1],
	"minecart_dodge": ["Wagonnet fou", preload("res://tasks/minigames/minecart_dodge.gd"), 1],
	"pop_firedamp": ["Chasser le grisou", preload("res://tasks/minigames/pop_firedamp.gd"), 1],
	"throw_charge": ["Lancer la mèche", preload("res://tasks/minigames/throw_charge.gd"), 1],
	"pour_dose": ["Verser la dose", preload("res://tasks/minigames/pour_dose.gd"), 1],
	"sort_herbs": ["Trier les herbes", preload("res://tasks/minigames/sort_herbs.gd"), 1],
	"stir_cauldron": ["Remuer le chaudron", preload("res://tasks/minigames/stir_cauldron.gd"), 1],
	"shoot_crows": ["Tirer les corbeaux", preload("res://tasks/minigames/shoot_crows.gd"), 1],
	"aim_crossbow": ["Viser juste", preload("res://tasks/minigames/aim_crossbow.gd"), 1],
	"track_beast": ["Suivre la piste", preload("res://tasks/minigames/track_beast.gd"), 1],
	"keep_candles": ["Garder les cierges", preload("res://tasks/minigames/keep_candles.gd"), 1],
	"catch_ashes": ["Recueillir les cendres", preload("res://tasks/minigames/catch_ashes.gd"), 1],
	"sweep_square": ["Balayer la place", preload("res://tasks/minigames/sweep_square.gd"), 5],
	"sort_parcels": ["Trier les colis", preload("res://tasks/minigames/sort_parcels.gd"), 5],
	"tie_load": ["Arrimer la charge", preload("res://tasks/minigames/tie_load.gd"), 4],
	"scrub_laundry": ["Laver le linge", preload("res://tasks/minigames/scrub_laundry.gd"), 3],
	"whack_rats": ["Chasser les rats", preload("res://tasks/minigames/whack_rats.gd"), 6],
	"stack_logs": ["Empiler les bûches", preload("res://tasks/minigames/stack_logs.gd"), 5],
	"saw_log": ["Scier la bûche", preload("res://tasks/minigames/saw_log.gd"), 3],
	"juggle_lantern":
	["Jongler avec la lanterne", preload("res://tasks/minigames/juggle_lantern.gd"), 1],
	"balance_torch": ["Torche en équilibre", preload("res://tasks/minigames/balance_torch.gd"), 1],
	"crank_well": ["Remonter le puits", preload("res://tasks/minigames/crank_well.gd"), 4],
	"chop_wood": ["Fendre le bois", preload("res://tasks/minigames/chop_wood.gd"), 4],
	"stack_crates": ["Décharger la charrette", preload("res://tasks/minigames/stack_crates.gd"), 5],
}
const MEDALS := {
	"build_barricade": [6, 12, 20, 3.0],
	"catch_thieves": [10, 25, 40, 3.0],
	"pick_pocket": [4, 9, 15, 1.0],
	"sneak_shadows": [8, 20, 35, 2.5],
	"pick_lock": [6, 14, 24, 3.0],
	"swing_bell": [8, 18, 30, 1.6],
	"beat_carillon": [15, 35, 60, 4.0],
	"haul_rope": [10, 22, 40, 1.1],
	"minecart_dodge": [10, 25, 45, 3.0],
	"pop_firedamp": [10, 25, 40, 3.0],
	"throw_charge": [5, 12, 20, 1.5],
	"pour_dose": [5, 12, 20, 1.5],
	"sort_herbs": [12, 30, 50, 3.0],
	"stir_cauldron": [10, 22, 40, 1.1],
	"shoot_crows": [10, 25, 45, 3.0],
	"aim_crossbow": [5, 11, 18, 3.0],
	"track_beast": [8, 18, 30, 1.1],
	"keep_candles": [12, 25, 45, 1.1],
	"catch_ashes": [10, 25, 40, 3.0],
	"juggle_lantern": [8, 20, 35, 4.0],
	"balance_torch": [8, 20, 40, 1.1],
}
const MEDAL_NAMES := ["", "bronze", "argent", "or"]
const POOLS := {
	"miner": ["minecart_dodge", "pop_firedamp", "throw_charge"],
	"apothecary": ["pour_dose", "sort_herbs", "stir_cauldron"],
	"villager": ["sweep_square"],
	"seer": ["catch_ashes", "keep_candles", "balance_torch"],
	"little_girl": ["pick_pocket", "sneak_shadows", "pick_lock"],
	"hunter": ["shoot_crows", "aim_crossbow", "track_beast"],
	"guard": ["juggle_lantern", "build_barricade", "catch_thieves"],
	"bellringer": ["swing_bell", "beat_carillon", "haul_rope"],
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


static func is_score(game_id: String) -> bool:
	return MEDALS.has(game_id)


static func medals(game_id: String) -> Array:
	return MEDALS.get(game_id, [1, 2, 3, 1.0]).slice(0, 3)


static func max_rate(game_id: String) -> float:
	return MEDALS.get(game_id, [1, 2, 3, 1.0])[3]


static func medal_of(game_id: String, value: int) -> int:
	var medal := 0
	for threshold: int in medals(game_id):
		if value >= threshold:
			medal += 1
	return medal


static func medal_name(medal: int) -> String:
	return MEDAL_NAMES[clampi(medal, 0, 3)]
