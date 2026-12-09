class_name MinigameCatalog
extends RefCounted

const GAMES := {
	"stack_crates": ["Empiler les caisses", preload("res://tasks/minigames/stack_crates.gd"), 1],
	"stuck_wheel": ["La roue embourbée", preload("res://tasks/duo/stuck_wheel.gd"), 1],
	"dictated_delivery":
	["La livraison dictée", preload("res://tasks/duo/dictated_delivery.gd"), 1],
	"blind_bucket": ["Le seau à l'aveugle", preload("res://tasks/duo/blind_bucket.gd"), 1],
	"tangled_ropes": ["Les cordes emmêlées", preload("res://tasks/duo/tangled_ropes.gd"), 1],
	"scrub_laundry": ["Tordre le linge", preload("res://tasks/minigames/scrub_laundry.gd"), 1],
	"wedge_maul": ["Le coin et la masse", preload("res://tasks/duo/wedge_maul.gd"), 1],
	"crosscut_saw": ["Le passe-partout", preload("res://tasks/duo/crosscut_saw.gd"), 1],
	"stack_logs": ["Équilibrer le chevalet", preload("res://tasks/minigames/stack_logs.gd"), 1],
	"pick_pocket": ["Faire les poches", preload("res://tasks/minigames/pick_pocket.gd"), 1],
	"sneak_shadows": ["Filer sur les toits", preload("res://tasks/minigames/sneak_shadows.gd"), 1],
	"beat_carillon": ["Battre le carillon", preload("res://tasks/minigames/beat_carillon.gd"), 1],
	"minecart_dodge": ["Wagonnet fou", preload("res://tasks/minigames/minecart_dodge.gd"), 1],
	"rail_puzzle": ["Raccorder les rails", preload("res://tasks/minigames/rail_puzzle.gd"), 1],
	"throw_charge": ["Lancer la mèche", preload("res://tasks/minigames/throw_charge.gd"), 1],
	"pour_dose": ["Verser la dose", preload("res://tasks/minigames/pour_dose.gd"), 1],
	"sort_herbs": ["Trier les herbes", preload("res://tasks/minigames/sort_herbs.gd"), 1],
	"shoot_crows": ["Tirer les corbeaux", preload("res://tasks/minigames/shoot_crows.gd"), 1],
	"track_beast": ["Suivre la piste", preload("res://tasks/minigames/track_beast.gd"), 1],
	"keep_candles": ["Garder les cierges", preload("res://tasks/minigames/keep_candles.gd"), 1],
	"vial_pairs": ["Les fioles jumelles", preload("res://tasks/minigames/vial_pairs.gd"), 1],
	"stained_glass": ["Le vitrail fêlé", preload("res://tasks/minigames/stained_glass.gd"), 1],
	"quick_shot": ["Tir réflexe", preload("res://tasks/minigames/quick_shot.gd"), 1],
	"lantern_round":
	["La ronde des lanternes", preload("res://tasks/minigames/lantern_round.gd"), 1],
	"repeat_peal": ["Répéter la volée", preload("res://tasks/minigames/repeat_peal.gd"), 1],
	"count_pigeons": ["Compter les pigeons", preload("res://tasks/minigames/count_pigeons.gd"), 1],
	"pick_lock": ["Crocheter la serrure", preload("res://tasks/minigames/pick_lock.gd"), 1],
	"who_moved": ["Qui a bougé ?", preload("res://tasks/minigames/who_moved.gd"), 1],
	"sweep_square": ["Balayer la place", preload("res://tasks/minigames/sweep_square.gd"), 5],
	"juggle_lantern":
	["Jongler avec la lanterne", preload("res://tasks/minigames/juggle_lantern.gd"), 1],
	"balance_torch": ["Torche en équilibre", preload("res://tasks/minigames/balance_torch.gd"), 1],
}
const MEDALS := {
	"stack_crates": [6, 14, 24, 2.0],
	"dictated_delivery": [5, 10, 16, 1.0],
	"blind_bucket": [3, 6, 10, 1.0],
	"tangled_ropes": [4, 9, 14, 1.0],
	"stuck_wheel": [3, 6, 10, 1.0],
	"scrub_laundry": [12, 30, 50, 3.0],
	"wedge_maul": [4, 8, 13, 1.0],
	"crosscut_saw": [3, 6, 10, 1.0],
	"stack_logs": [8, 16, 26, 2.0],
	"pick_pocket": [4, 9, 15, 1.0],
	"sneak_shadows": [8, 20, 35, 2.5],
	"beat_carillon": [15, 35, 60, 4.0],
	"minecart_dodge": [10, 25, 45, 3.0],
	"rail_puzzle": [4, 8, 12, 1.0],
	"throw_charge": [5, 12, 20, 1.5],
	"pour_dose": [5, 12, 20, 1.5],
	"sort_herbs": [12, 30, 50, 3.0],
	"shoot_crows": [12, 30, 50, 4.0],
	"track_beast": [8, 18, 30, 1.1],
	"keep_candles": [12, 25, 45, 1.1],
	"juggle_lantern": [8, 20, 35, 4.0],
	"repeat_peal": [3, 6, 9, 1.0],
	"count_pigeons": [5, 10, 15, 1.0],
	"pick_lock": [4, 9, 15, 1.5],
	"who_moved": [4, 8, 12, 1.0],
	"vial_pairs": [8, 18, 30, 2.0],
	"stained_glass": [6, 12, 20, 2.0],
	"quick_shot": [5, 10, 16, 2.0],
	"lantern_round": [12, 28, 48, 5.0],
	"balance_torch": [8, 20, 40, 1.1],
}
const MEDAL_NAMES := ["", "bronze", "argent", "or"]
const POOLS := {
	"miner": ["minecart_dodge", "rail_puzzle", "throw_charge"],
	"apothecary": ["pour_dose", "sort_herbs", "vial_pairs"],
	"villager": ["sweep_square"],
	"seer": ["stained_glass", "keep_candles", "balance_torch"],
	"little_girl": ["pick_pocket", "sneak_shadows", "pick_lock"],
	"hunter": ["shoot_crows", "quick_shot", "track_beast"],
	"guard": ["juggle_lantern", "who_moved", "lantern_round"],
	"bellringer": ["repeat_peal", "beat_carillon", "count_pigeons"],
	"well": ["blind_bucket", "tangled_ropes", "scrub_laundry"],
	"woodpile": ["wedge_maul", "crosscut_saw", "stack_logs"],
	"cart": ["stack_crates", "dictated_delivery", "stuck_wheel"],
}

static var disabled: Array = []
static var medal_scale := 1.0


static func has_game(game_id: String) -> bool:
	return GAMES.has(game_id)


static func title(game_id: String) -> String:
	return GAMES[game_id][0] if GAMES.has(game_id) else ""


static func create(game_id: String) -> TaskMinigame:
	return (GAMES[game_id][1] as GDScript).new() as TaskMinigame


static func steps(game_id: String) -> int:
	return GAMES[game_id][2] if GAMES.has(game_id) else 1


static func pool(station_id: String) -> Array:
	var games: Array = POOLS.get(station_id, [])
	var enabled := games.filter(func(id: String) -> bool: return id not in disabled)
	return enabled if enabled else games


static func is_score(game_id: String) -> bool:
	return MEDALS.has(game_id)


static func medals(game_id: String) -> Array:
	var scaled: Array = []
	for value: int in MEDALS.get(game_id, [1, 2, 3, 1.0]).slice(0, 3):
		var floor_value: int = scaled.back() + 1 if scaled else 1
		scaled.append(maxi(roundi(value * medal_scale), floor_value))
	return scaled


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
