class_name TaskMedals
extends RefCounted

var _best := {}
var _games := {}


func clear() -> void:
	_best.clear()
	_games.clear()


func best(character: Character, id: String) -> int:
	return _best.get(character, {}).get(id, 0)


func medal(character: Character, id: String, game: String) -> int:
	return MinigameCatalog.medal_of(game, best(character, id))


func record(character: Character, id: String, game: String, value: int) -> void:
	if not _best.has(character):
		_best[character] = {}
	_best[character][id] = value
	_games[id] = game


func of(character: Character) -> Dictionary:
	return _best.get(character, {})


func report() -> String:
	var lines: PackedStringArray = []
	for character: Variant in _best:
		if not is_instance_valid(character):
			continue
		for id: String in _best[character]:
			var game: String = _games[id]
			var won := medal(character, id, game)
			if won == 0:
				continue
			var title := MinigameCatalog.title(game)
			var value := best(character, id)
			var who: String = (
				character.display_name if character.display_name else String(character.name)
			)
			lines.append("%s : %s, %s (%d)" % [who, MinigameCatalog.medal_name(won), title, value])
	return "\n".join(lines)
