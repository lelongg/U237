class_name PartyTable
extends Resource

@export var sizes: Array[PartySize] = []


func for_count(characters: int) -> PartySize:
	var best: PartySize = null
	for size in sizes:
		if (
			size.min_characters <= characters
			and (best == null or size.min_characters > best.min_characters)
		):
			best = size
	return best if best else PartySize.new()
