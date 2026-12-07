class_name UpgradeCatalog
extends Resource

const MUE_TREE := &"mue"

@export var choices := 3
@export var max_per_game := 3
@export_range(0.0, 1.0) var seal_chance := 0.5
@export var upgrades: Array[Upgrade] = []


func of_tree(tree: StringName) -> Array[Upgrade]:
	return upgrades.filter(func(u: Upgrade) -> bool: return u.tree == tree)


func find(id: StringName) -> Upgrade:
	for u in upgrades:
		if u.id == id:
			return u
	return null
