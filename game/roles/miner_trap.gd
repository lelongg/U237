class_name MinerTrap
extends Node3D

signal sprung(prey: Character)

const GROUP := &"miner_trap"
const TEETH := 12

var radius := 0.9
var hold_seconds := 8.0
var is_sprung := false
var server_side := true

var _jaws: Node3D


static func make_jaws(closed: bool, size := 0.5) -> Node3D:
	var root := Node3D.new()
	root.name = "Jaws"
	var iron := Character.iron_material()
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = size - 0.07
	torus.outer_radius = size
	torus.rings = 24
	torus.ring_segments = 6
	torus.material = iron
	ring.mesh = torus
	ring.position.y = 0.03
	root.add_child(ring)
	var plate := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = size * 0.35
	disc.bottom_radius = size * 0.35
	disc.height = 0.03
	disc.radial_segments = 12
	disc.material = iron
	plate.mesh = disc
	plate.position.y = 0.02
	root.add_child(plate)
	var tooth_mesh := PrismMesh.new()
	tooth_mesh.size = Vector3(0.09, 0.18, 0.04)
	tooth_mesh.material = iron
	for i in TEETH:
		var angle := TAU * i / TEETH
		var tooth := MeshInstance3D.new()
		tooth.mesh = tooth_mesh
		tooth.position = Vector3(cos(angle), 0, sin(angle)) * (size - 0.02) + Vector3(0, 0.06, 0)
		tooth.rotation.y = -angle + PI / 2
		tooth.rotation.x = 0.0 if closed else PI / 2.4
		root.add_child(tooth)
	return root


func _ready() -> void:
	add_to_group(GROUP)
	_show(false)


func _physics_process(_delta: float) -> void:
	if is_sprung or not server_side:
		return
	for node in get_tree().get_nodes_in_group(Carrier.GROUP):
		var prey := (node as Carrier).character
		if prey.form != Character.Form.MONSTER or not prey.alive:
			continue
		var offset := prey.feet_position() - global_position
		if absf(offset.y) > 1.2 or Vector2(offset.x, offset.z).length() > radius:
			continue
		spring(prey)
		return


func spring(prey: Character) -> void:
	is_sprung = true
	_show(true)
	prey.chain(Character.Chain.TRAPPED, hold_seconds)
	Sfx.broadcast_at(&"chain", global_position)
	sprung.emit(prey)


func show_sprung() -> void:
	is_sprung = true
	_show(true)


func _show(closed: bool) -> void:
	if _jaws:
		_jaws.queue_free()
	_jaws = make_jaws(closed)
	add_child(_jaws)
