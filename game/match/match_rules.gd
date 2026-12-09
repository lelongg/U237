class_name MatchRules
extends RefCounted

const AUTO := 0
const DAY_CHOICES := [AUTO, 60, 90, 120, 150, 180, 240, 300]
const NIGHT_CHOICES := [AUTO, 30, 45, 60, 75, 90, 120, 180]
const NIGHT_COUNT_CHOICES := [AUTO, 1, 2, 3, 4, 5, 6, 8]
const BITE_CHOICES := [0, 1, 2, 3]
const UPGRADES: UpgradeCatalog = preload("res://upgrades/upgrade_catalog.tres")
const ITEM_CHOICES := [0, 1, 2, 3, 4, 6]
const DIFFICULTIES := ["easy", "normal", "hard"]
const DIFFICULTY_TITLES := {"easy": "Facile", "normal": "Normale", "hard": "Difficile"}
const MEDAL_SCALES := {"easy": 0.6, "normal": 1.0, "hard": 1.5}

var day_seconds := AUTO
var night_seconds := AUTO
var nights := AUTO
var bites := 1
var role_choice := true
var roles: Array = Match.ROLES.keys()
var difficulty := "normal"
var disabled_games: Array = []
var start_upgrade := false
var items_per_character := 2
var disabled_items: Array = []
var clues := true
var disabled_clues: Array = []
var upgrades := true
var disabled_upgrades: Array = []


static func from_dict(data: Dictionary) -> MatchRules:
	var rules := MatchRules.new()
	rules.day_seconds = _pick(data.get("day_seconds", AUTO), DAY_CHOICES, AUTO)
	rules.night_seconds = _pick(data.get("night_seconds", AUTO), NIGHT_CHOICES, AUTO)
	rules.nights = _pick(data.get("nights", AUTO), NIGHT_COUNT_CHOICES, AUTO)
	rules.bites = _pick(data.get("bites", 1), BITE_CHOICES, 1)
	rules.role_choice = data.get("role_choice", true) != false
	var wanted: Variant = data.get("roles", Match.ROLES.keys())
	var wanted_roles: Array = wanted if wanted is Array else Match.ROLES.keys()
	rules.roles = Match.ROLES.keys().filter(func(id: String) -> bool: return id in wanted_roles)
	var level := str(data.get("difficulty", "normal"))
	rules.difficulty = level if level in DIFFICULTIES else "normal"
	rules.disabled_games = _playable_disabled(data.get("disabled_games", []))
	rules.start_upgrade = data.get("start_upgrade", false) == true
	rules.items_per_character = _pick(data.get("items_per_character", 2), ITEM_CHOICES, 2)
	rules.disabled_items = _known(data.get("disabled_items", []), ItemBoard.ITEMS.keys())
	rules.clues = data.get("clues", true) != false
	rules.disabled_clues = _known(data.get("disabled_clues", []), clue_kinds())
	rules.upgrades = data.get("upgrades", true) != false
	rules.disabled_upgrades = _known(data.get("disabled_upgrades", []), upgrade_ids())
	return rules


static func clue_kinds() -> Array:
	return ClueBoard.KIND_TITLES.keys() + MissionClues.TITLES.keys()


static func upgrade_ids() -> Array:
	var ids: Array = []
	for upgrade: Upgrade in UPGRADES.upgrades:
		if upgrade.implemented:
			ids.append(upgrade.id)
	return ids


static func _known(wanted: Variant, known: Array) -> Array:
	var result: Array = []
	if not wanted is Array:
		return result
	for id: Variant in known:
		if (id in wanted or String(id) in wanted) and id not in result:
			result.append(id)
	return result


static func _pick(value: Variant, choices: Array, fallback: int) -> int:
	var number := int(value) if value is int or value is float else fallback
	return number if number in choices else fallback


static func _playable_disabled(wanted: Variant) -> Array:
	var result: Array = []
	if not wanted is Array:
		return result
	for station: String in MinigameCatalog.POOLS:
		var games: Array = MinigameCatalog.POOLS[station]
		var off: Array = games.filter(func(id: String) -> bool: return id in wanted)
		if off.size() < games.size():
			for id: String in off:
				if id not in result:
					result.append(id)
	return result


func to_dict() -> Dictionary:
	return {
		"day_seconds": day_seconds,
		"night_seconds": night_seconds,
		"nights": nights,
		"bites": bites,
		"role_choice": role_choice,
		"roles": roles.duplicate(),
		"difficulty": difficulty,
		"disabled_games": disabled_games.duplicate(),
		"start_upgrade": start_upgrade,
		"items_per_character": items_per_character,
		"disabled_items": disabled_items.map(func(id: Variant) -> String: return String(id)),
		"clues": clues,
		"disabled_clues": disabled_clues.duplicate(),
		"upgrades": upgrades,
		"disabled_upgrades": disabled_upgrades.map(func(id: Variant) -> String: return String(id)),
	}


func allows_role(role_id: String) -> bool:
	return role_id in roles


func medal_scale() -> float:
	return MEDAL_SCALES.get(difficulty, 1.0)


func apply_to_party(base: PartySize) -> PartySize:
	var party := base.duplicate() as PartySize
	if day_seconds != AUTO:
		party.day_seconds = day_seconds
	if night_seconds != AUTO:
		party.night_seconds = night_seconds
	if nights != AUTO:
		party.day_count = nights
	return party


func apply_to_boards(
	items: ItemBoard,
	clue_board: ClueBoard,
	mission_clues: MissionClues,
	upgrade_board: UpgradeBoard
) -> void:
	items.items_per_character = items_per_character
	items.disabled_items = disabled_items.duplicate()
	clue_board.enabled = clues
	clue_board.disabled_kinds = disabled_clues.duplicate()
	mission_clues.enabled = clues
	mission_clues.disabled = disabled_clues.duplicate()
	upgrade_board.enabled = upgrades
	upgrade_board.clues_enabled = clues
	upgrade_board.disabled = disabled_upgrades.duplicate()


func apply_minigames() -> void:
	MinigameCatalog.disabled = disabled_games.duplicate()
	MinigameCatalog.medal_scale = medal_scale()
