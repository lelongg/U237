class_name Headlamp
extends SpotLight3D

var _places: Dictionary = {}


func _ready() -> void:
	var settings := MineRails.SETTINGS
	light_color = settings.light_color
	light_energy = settings.light_energy
	spot_range = settings.light_range
	spot_angle = settings.light_angle
	spot_attenuation = settings.light_attenuation
	position = settings.light_offset
	rotation_degrees.x = settings.light_tilt_degrees
	visible = false


func set_place(area: Node, inside: bool, place: District.Place) -> void:
	if inside:
		_places[area] = place
	else:
		_places.erase(area)


func below_ground() -> bool:
	return _places.values().has(District.Place.TUNNEL) or _places.values().has(District.Place.CAVE)


func wanted(character: Character) -> bool:
	return (
		character.alive
		and character.form == Character.Form.HUMAN
		and character.role_title == Match.ROLES["miner"]["title"]
		and below_ground()
	)
