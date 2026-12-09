extends DuoGame

enum Trait { COLOR, SHAPE, STRING }

const COLORS := 4
const SHAPES := 3
const STRINGS := 2
const PARCELS := 6
const DOORS := 4
const FRAGILE_SIGN := 9
const ROUND_SECONDS := 13.0
const CHANGE_AT := 4.0
const BOT_SIGN_GAP := 0.8
const BOT_FIRST := 0.9
const BOT_REACT := 1.1
const BOT_GIVE_UP := 7.0

var parcels: Array = []
var door := 0
var target := 0
var fragile := false
var changed := false
var left := ROUND_SECONDS
var elapsed := 0.0


func _init() -> void:
	sign_names.assign(
		["Rouge", "Vert", "Bleu", "Ocre", "Rond", "Croix", "Étoile", "Simple", "Double", "Fragile"]
	)
	level_at.assign([0, 3, 6, 9, 12])
	(
		level_news
		. assign(
			[
				"Les cachets ont maintenant des formes",
				"Ficelle simple ou double : ça compte",
				"Colis fragiles : posez-les doucement",
				"Les clients se ravisent en route",
			]
		)
	)


func traits() -> int:
	return mini(level(), 3)


func sign_of(trait_index: int, value: int) -> int:
	match trait_index:
		Trait.SHAPE:
			return COLORS + value
		Trait.STRING:
			return COLORS + SHAPES + value
	return value


func pad() -> Array:
	var shown: Array = range(COLORS)
	if traits() >= 2:
		shown.append_array(range(COLORS, COLORS + SHAPES))
	if traits() >= 3:
		shown.append_array(range(COLORS + SHAPES, COLORS + SHAPES + STRINGS))
	if level() >= 4:
		shown.append(FRAGILE_SIGN)
	return shown


func _start_round() -> void:
	left = ROUND_SECONDS
	elapsed = 0.0
	changed = false
	door = roll_index(DOORS)
	parcels.clear()
	var wanted := _random_parcel()
	parcels.append(wanted)
	while parcels.size() < PARCELS:
		var other := _near(wanted)
		if not parcels.has(other):
			parcels.append(other)
	_shuffle()
	target = parcels.find(wanted)
	fragile = level() >= 4 and roll() < 0.5


func _random_parcel() -> Array:
	return [roll_index(COLORS), roll_index(SHAPES), roll_index(STRINGS)]


func _near(wanted: Array) -> Array:
	var other: Array = wanted.duplicate()
	var keep := roll_index(traits())
	for t in 3:
		if t != keep or traits() == 1:
			other[t] = _random_parcel()[t]
	if _same_shown(other, wanted):
		other[0] = (int(wanted[0]) + 1 + roll_index(COLORS - 1)) % COLORS
	return other


func _same_shown(a: Array, b: Array) -> bool:
	for t in traits():
		if a[t] != b[t]:
			return false
	return true


func _shuffle() -> void:
	for i in range(parcels.size() - 1, 0, -1):
		var j := roll_index(i + 1)
		var swap: Array = parcels[i]
		parcels[i] = parcels[j]
		parcels[j] = swap


func _play(delta: float) -> void:
	left -= delta
	elapsed += delta
	if level() >= 5 and not changed and elapsed >= CHANGE_AT:
		changed = true
		var options: Array = range(parcels.size()).filter(
			func(i: int) -> bool: return not _same_shown(parcels[i], parcels[target])
		)
		target = options[roll_index(options.size())]
		fragile = roll() < 0.5
	if left <= 0.0:
		lose_life("Le client est reparti")


func _act(seat: int, action: String, value: Variant) -> void:
	if action != "deliver" or role(seat) != ACTOR or not value is Array or value.size() < 3:
		return
	var parcel := int(value[0])
	var to := int(value[1])
	if parcel < 0 or parcel >= parcels.size():
		return
	if to != door:
		lose_life("Mauvaise porte")
	elif not _same_shown(parcels[parcel], parcels[target]):
		lose_life("Ce n'est pas le bon colis")
	elif fragile and not bool(value[2]):
		lose_life("Le colis fragile s'est brisé")
	else:
		win_round("Livré !")


func _view(seat: int) -> Dictionary:
	var state := {"door": door, "left": snappedf(left, 0.1), "traits": traits(), "pad": pad()}
	if role(seat) == GUIDE:
		state["order"] = parcels[target].slice(0, traits())
		state["fragile"] = fragile
		state["changed"] = changed
	else:
		state["parcels"] = parcels.map(func(p: Array) -> Array: return p.slice(0, traits()))
	return state


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	if role(seat) == GUIDE:
		_bot_guide(seat, delta, memory)
	else:
		_bot_actor(seat, delta, memory)


func _bot_guide(seat: int, delta: float, memory: Dictionary) -> void:
	var key := "%d/%s" % [target, fragile]
	if memory.get("key", "") != key:
		memory["key"] = key
		memory["queue"] = _order_signs()
		memory["wait"] = BOT_FIRST
	memory["wait"] -= delta
	var queue: Array = memory["queue"]
	if memory["wait"] <= 0.0 and queue:
		memory["wait"] = BOT_SIGN_GAP
		input(seat, "sign", queue.pop_front())


func _order_signs() -> Array:
	var queue: Array = []
	for t in traits():
		queue.append(sign_of(t, parcels[target][t]))
	if fragile:
		queue.append(FRAGILE_SIGN)
	return queue


func _bot_actor(seat: int, _delta: float, _memory: Dictionary) -> void:
	if last_sign_age() < BOT_REACT and elapsed < BOT_GIVE_UP:
		return
	var told := {}
	var gentle := false
	for s: Array in signs:
		var index: int = s[0]
		if index == FRAGILE_SIGN:
			gentle = true
		elif index >= COLORS + SHAPES:
			told[Trait.STRING] = index - COLORS - SHAPES
		elif index >= COLORS:
			told[Trait.SHAPE] = index - COLORS
		else:
			told[Trait.COLOR] = index
	var matches: Array = range(parcels.size()).filter(
		func(i: int) -> bool:
			for t: int in told:
				if parcels[i][t] != told[t]:
					return false
			return true
	)
	if matches.size() == 1 or (elapsed >= BOT_GIVE_UP and matches):
		_act(seat, "deliver", [matches[0], door, gentle])
