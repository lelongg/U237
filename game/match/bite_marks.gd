class_name BiteMarks
extends Node

const GROUP := &"bite_marks"

@export var bites_per_game := 1
@export_range(0.0, 1.0) var take_chance := 0.5

var rng := RandomNumberGenerator.new()
var bites_used := 0
var marked := {}
var waiting: Array[StringName] = []
var outcomes := {}


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")


func can_bite(extra := 0) -> bool:
	return bites_used < bites_per_game + extra


func cure(id: StringName) -> bool:
	if not waiting.has(id):
		return false
	waiting.erase(id)
	outcomes[id] = false
	return true


func is_waiting(id: StringName) -> bool:
	return waiting.has(id)


func mark(id: StringName) -> void:
	marked[id] = true


func unmark(id: StringName) -> void:
	marked.erase(id)


func has_mark(id: StringName) -> bool:
	return marked.has(id)


func record_bite(id: StringName) -> void:
	bites_used += 1
	mark(id)
	waiting.append(id)


func resolve_nightfall() -> Dictionary:
	var results := {}
	for id in waiting:
		var took := rng.randf() < take_chance
		results[id] = took
		outcomes[id] = took
	waiting.clear()
	return results


func force_next(took: bool) -> void:
	take_chance = 1.0 if took else 0.0


func dump_state() -> Dictionary:
	return {
		"bites_used": bites_used,
		"bites_per_game": bites_per_game,
		"marked": marked.keys().map(func(id: StringName) -> String: return String(id)),
		"marked_count": marked.size(),
		"waiting": waiting.size(),
		"outcomes": outcomes.duplicate(),
	}
