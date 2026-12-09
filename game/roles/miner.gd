class_name Miner
extends Role

signal trap_set(trap: MinerTrap)
signal trap_sprung(trap: MinerTrap, prey: Character)

@export var trap_seconds := 8.0
@export var trap_radius := 0.9
@export var strong_trap_seconds := 12.0

var trap: MinerTrap
var trapped_tonight := false
var traps_tonight := 0
var _older_traps: Array[MinerTrap] = []
var _prey: Character
var _prey_seconds := 0.0


func power_label() -> String:
	return "Poser une trappe (R)"


func set_night(value: bool) -> void:
	super(value)
	trapped_tonight = false
	traps_tonight = 0
	if not value:
		_clear_trap()


func refill() -> void:
	super()
	trapped_tonight = false
	traps_tonight = 0


func can_use_power() -> bool:
	return (
		charged
		and night
		and character.alive
		and character.chained == Character.Chain.NONE
		and not trapped_tonight
		and character.is_on_floor()
	)


func use_power() -> bool:
	if not can_use_power():
		return false
	traps_tonight += 1
	trapped_tonight = traps_tonight >= (2 if character.has_upgrade(&"miner_two_traps") else 1)
	if traps_tonight > 1 and is_instance_valid(trap):
		_older_traps.append(trap)
		trap = null
	else:
		_clear_trap()
	trap = MinerTrap.new()
	trap.name = "MinerTrap"
	trap.radius = trap_radius
	trap.hold_seconds = (
		strong_trap_seconds if character.has_upgrade(&"miner_strong_trap") else trap_seconds
	)
	trap.visible = character.has_node("PlayerInput") and character.input.is_local()
	character.get_parent().add_child(trap, true)
	trap.global_position = character.feet_position()
	trap.sprung.connect(_on_sprung.bind(trap))
	trap_set.emit(trap)
	return true


func think_as_bot() -> void:
	if can_use_power():
		use_power()


func dump_extra() -> Dictionary:
	var state := {"trapped_tonight": trapped_tonight, "trap": false, "traps_tonight": traps_tonight}
	if is_instance_valid(trap):
		state["trap"] = true
		state["trap_at"] = Character.vec_to_array(trap.global_position)
		state["trap_sprung"] = trap.is_sprung
	return {"miner": state}


func power_timer() -> Dictionary:
	if not is_instance_valid(_prey) or _prey.chained != Character.Chain.TRAPPED:
		return {}
	return {"label": "Trappe", "left": _prey.chain_left, "total": _prey_seconds, "active": true}


func _on_sprung(prey: Character, which: MinerTrap) -> void:
	_prey = prey
	_prey_seconds = which.hold_seconds
	trap_sprung.emit(which, prey)


func _clear_trap() -> void:
	for old in _older_traps:
		if is_instance_valid(old):
			old.queue_free()
	_older_traps.clear()
	if is_instance_valid(trap):
		trap.queue_free()
	trap = null
