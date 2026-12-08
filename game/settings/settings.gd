extends Node

signal quality_changed(quality: String)

const PATH := "user://settings.cfg"
const SCENARIO_PATH := "user://settings_scenario.cfg"
const SECTION := "settings"
const QUALITIES: Array[String] = ["auto", "low", "high"]
const VOICE := &"voice"
const EFFECTS := &"effects"
const AMBIENCE := &"ambience"
const BUSES: Dictionary[StringName, StringName] = {EFFECTS: &"Effets", AMBIENCE: &"Ambiance"}
const MAX_VOLUMES: Dictionary[StringName, float] = {VOICE: 2.0, EFFECTS: 1.0, AMBIENCE: 1.0}
const PANEL_SCENE := preload("res://settings/settings_panel.tscn")

var quality := "auto"
var volumes: Dictionary[StringName, float] = {VOICE: 1.0, EFFECTS: 1.0, AMBIENCE: 1.0}
var path := PATH

var _panel: SettingsPanel


func _ready() -> void:
	add_to_group("dumpable")
	if Harness.is_running():
		path = SCENARIO_PATH
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	reload()
	_panel = PANEL_SCENE.instantiate() as SettingsPanel
	add_child(_panel)


func reload() -> void:
	var config := ConfigFile.new()
	config.load(path)
	var saved := str(config.get_value(SECTION, "quality", "auto"))
	quality = saved if QUALITIES.has(saved) else "auto"
	for key in volumes:
		volumes[key] = clampf(
			float(config.get_value(SECTION, "volume_" + key, 1.0)), 0.0, MAX_VOLUMES[key]
		)
	_apply_volumes()


func save() -> void:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(SECTION, "quality", quality)
	for key in volumes:
		config.set_value(SECTION, "volume_" + key, volumes[key])
	config.save(path)


func set_quality(value: String) -> void:
	if not QUALITIES.has(value) or value == quality:
		return
	quality = value
	save()
	quality_changed.emit(quality)


func set_volume(key: StringName, value: float) -> void:
	if not volumes.has(key):
		return
	volumes[key] = clampf(value, 0.0, MAX_VOLUMES[key])
	_apply_volumes()
	save()


func open_panel() -> void:
	_panel.open()


func close_panel() -> void:
	_panel.close()


func is_panel_open() -> bool:
	return _panel.visible


func dump_state() -> Dictionary:
	var buses := {}
	for key in BUSES:
		var index := AudioServer.get_bus_index(BUSES[key])
		buses[String(BUSES[key])] = {
			"db": snappedf(AudioServer.get_bus_volume_db(index), 0.1),
			"mute": AudioServer.is_bus_mute(index),
		}
	return {
		"quality": quality,
		"volumes": volumes.duplicate(),
		"buses": buses,
		"voice_volume": Voice.volume,
		"panel_open": is_panel_open(),
		"saved": FileAccess.file_exists(path),
	}


func _apply_volumes() -> void:
	for key in BUSES:
		var bus_name := BUSES[key]
		var index := AudioServer.get_bus_index(bus_name)
		if index < 0:
			continue
		var base: float = Sfx.settings.bus_volumes_db.get(bus_name, 0.0)
		AudioServer.set_bus_mute(index, volumes[key] <= 0.0)
		AudioServer.set_bus_volume_db(index, base + linear_to_db(maxf(volumes[key], 0.001)))
	Voice.volume = volumes[VOICE]
