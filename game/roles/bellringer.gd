class_name Bellringer
extends Role

signal watched(torches: Array[Vector2], trail: Array[Vector2])

const GROUP := &"bellringer"
const DIRECTIONS := [
	"au nord",
	"au nord-est",
	"à l'est",
	"au sud-est",
	"au sud",
	"au sud-ouest",
	"à l'ouest",
	"au nord-ouest"
]

var last_count := -1
var last_silhouettes := -1
var flashes := 0
var memory_seconds := 10.0
var memory_step := 0.5

var _memory: Array[Array] = []
var _memory_left := 0.0


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	if not (night and character.has_upgrade(&"bell_memory")):
		_memory.clear()
		return
	_memory_left -= delta
	if _memory_left > 0.0:
		return
	_memory_left = memory_step
	_memory.append(_torch_points())
	if _memory.size() > ceili(memory_seconds / memory_step):
		_memory.pop_front()


func see_mutation(where: Vector3) -> void:
	if not (character.alive and character.has_upgrade(&"bell_mutation_flash") and _at_belfry()):
		return
	flashes += 1
	revealed.emit("Un éclat bleu dans la ville, %s du beffroi." % _direction(where))


func power_label() -> String:
	return "Guetter (R)"


func can_use_power() -> bool:
	return charged and night and character.alive and _at_belfry()


func use_power() -> bool:
	if not can_use_power():
		return false
	var torches := _torch_points()
	var silhouettes := 0
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c != character and c.alive and _outdoors(c):
			silhouettes += int(c.hiding or c.form != Character.Form.HUMAN)
	last_count = torches.size()
	var trail: Array[Vector2] = []
	for points: Array in _memory:
		trail.append_array(points)
	watched.emit(torches, trail)
	var text := "Du haut du beffroi, vous comptez %d torches dehors" % torches.size()
	if character.has_upgrade(&"bell_silhouettes"):
		last_silhouettes = silhouettes
		text += ", et %d silhouettes sans torche" % silhouettes
	revealed.emit(text + ".")
	return true


func dump_extra() -> Dictionary:
	return {
		"bellringer":
		{
			"last_count": last_count,
			"last_silhouettes": last_silhouettes,
			"flashes": flashes,
			"memory_frames": _memory.size(),
		}
	}


func _torch_points() -> Array[Vector2]:
	var torches: Array[Vector2] = []
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c == character or not c.alive or not _outdoors(c):
			continue
		if not c.hiding and c.form == Character.Form.HUMAN:
			torches.append(Vector2(c.global_position.x, c.global_position.z))
	return torches


func _direction(where: Vector3) -> String:
	var offset := where - character.global_position
	var angle := atan2(offset.x, -offset.z)
	var index := posmod(roundi(angle / (TAU / DIRECTIONS.size())), DIRECTIONS.size())
	return DIRECTIONS[index]


func _outdoors(c: Character) -> bool:
	for area in character.get_tree().get_nodes_in_group(District.INDOOR_GROUP):
		if (area as Area3D).overlaps_body(c):
			return false
	return true


func _at_belfry() -> bool:
	return BelfryTop.contains(character.global_position)
