class_name Sandbox
extends RefCounted

const PATH := "user://sandbox.cfg"
const SECTION := "sandbox"
const DEFAULTS := {
	"phase": "night",
	"role": Match.VILLAGER_ROLE,
	"carrier": false,
	"upgrades": [],
	"bots_move": false,
	"instant": true,
}

static var pending := {}


static func request(config: Dictionary) -> void:
	pending = config.duplicate(true)
	if not Harness.is_running():
		save(config)


static func take() -> Dictionary:
	var config := pending
	pending = {}
	return config


static func load_saved() -> Dictionary:
	var config := DEFAULTS.duplicate(true)
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return config
	for key: String in DEFAULTS:
		config[key] = file.get_value(SECTION, key, DEFAULTS[key])
	return config


static func save(config: Dictionary) -> void:
	var file := ConfigFile.new()
	for key: String in DEFAULTS:
		file.set_value(SECTION, key, config.get(key, DEFAULTS[key]))
	file.save(PATH)


static func upgrade_trees(config: Dictionary) -> Array[StringName]:
	var trees: Array[StringName] = [StringName(config.get("role", Match.VILLAGER_ROLE))]
	if config.get("carrier", false):
		trees.append(UpgradeCatalog.MUE_TREE)
	return trees
