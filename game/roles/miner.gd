class_name Miner
extends Seer


func power_label() -> String:
	return "Mesurer la Lueur (R)"


func dump_extra() -> Dictionary:
	return {"miner": {"knowledge": knowledge, "probed_tonight": probed_tonight}}


func _sense(target: Character) -> bool:
	if target.get_node_or_null("Carrier") != null:
		return true
	var board := character.get_tree().get_first_node_in_group(TaskBoard.GROUP) as TaskBoard
	return board != null and board.has_lueur(target)


func _verdict(target: Character, found: bool) -> String:
	if found:
		return "%s porte des traces de Lueur." % target.display_name
	return "%s ne porte aucune trace de Lueur." % target.display_name
