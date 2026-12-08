extends Node3D

const RONGEUR := preload("res://assets/char_rongeur.gltf")
const MONSTER_SCRIPT := preload("res://character/monster_visual.gd")
const CLIPS: Array[StringName] = [&"pounce", &"bite", &"swipe"]
const SPACING := 4.0

var monsters: Array[MonsterVisual] = []


func _ready() -> void:
	add_to_group("dumpable")
	for i in CLIPS.size():
		var monster := Node3D.new()
		monster.set_script(MONSTER_SCRIPT)
		monster.name = String(CLIPS[i]).capitalize()
		monster.position = Vector3(0, 0.9, i * SPACING)
		var model := RONGEUR.instantiate()
		model.position.y = -0.9
		monster.add_child(model)
		add_child(monster)
		monsters.append(monster as MonsterVisual)


func play() -> void:
	for i in CLIPS.size():
		monsters[i].play_attack(CLIPS[i])


func dump_state() -> Dictionary:
	var actions := []
	for monster in monsters:
		actions.append(String(monster.last_action))
	return {"actions": actions}
