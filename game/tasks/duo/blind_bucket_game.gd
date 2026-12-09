extends DuoGame

enum Sign { DOWN, STOP, UP, SLOW }

const DEPTH := 12.0
const SURFACE := 8.0
const TOP := 0.6
const MIN_SPEED := 0.6
const MAX_SPEED := 2.4
const RAMP := 1.6
const TOLERANCE := 0.4
const HOOK_SECONDS := 0.5
const ROUND_SECONDS := 24.0
const STONE_BAND := 0.35
const STONE_REACH := 0.65
const STONE_LOOKAHEAD := 2.6
const SWING_RATE := 4.0
const SWING_RISE := 1.2
const SWING_FALL := 0.7
const BAT_PERIOD := 4.0
const BAT_SECONDS := 0.9
const BAT_BAND := 0.5
const BAT_WARNING := 1.2
const STONE_BAT_GAP := 2.0
const BAT_LOOKAHEAD := 2.6
const TIDE := 0.9
const TIDE_RATE := 0.8
const BOT_THINK := 0.25
const BOT_REACT := 0.35
const BOT_PULSE := 0.6
const BOT_LEAD := 0.4
const BOT_PULSE_ON := 0.45

var depth := 0.0
var crank := 0
var heading := 1
var speed := 0.0
var swing := 0.0
var hooked := -1
var objects: Array = []
var stones: Array = []
var bats := -1.0
var bat_phase := 0.0
var still := 0.0
var left := ROUND_SECONDS
var tug := -INF


func _init() -> void:
	sign_names.assign(["Descends", "Stop", "Remonte", "Doucement"])
	(
		level_news
		. assign(
			[
				"Des pierres dépassent : la corde se balance",
				"Des chauves-souris traversent le puits",
				"Deux objets au fond : seul celui qui brille compte",
				"L'eau monte et descend",
			]
		)
	)


func swing_x() -> float:
	return swing * sin(clock * SWING_RATE)


func surface() -> float:
	return SURFACE + (TIDE * sin(clock * TIDE_RATE) if level() >= 5 else 0.0)


func object_depth(index: int) -> float:
	var item: Array = objects[index]
	return surface() + item[0] if level() >= 5 else item[0]


func _start_round() -> void:
	depth = 0.0
	crank = 0
	heading = 1
	speed = 0.0
	swing = 0.0
	hooked = -1
	still = 0.0
	left = ROUND_SECONDS
	objects.clear()
	stones.clear()
	var count := 2 if level() >= 4 else 1
	var good := roll_index(count)
	var first := roll_range(8.4, 11.2) if level() < 5 else roll_range(0.2, 0.8)
	for i in count:
		var at := first
		if i > 0:
			at = first + roll_range(1.3, 2.2) * (1.0 if level() >= 5 or first < 9.8 else -1.0)
		objects.append([at, i == good])
	bats = roll_range(3.0, 7.0) if level() >= 3 else -1.0
	if level() >= 2:
		while stones.size() < 1 + mini(level() - 2, 1):
			var at := roll_range(1.8, 7.4)
			if bats < 0.0 or absf(at - bats) > STONE_BAT_GAP:
				stones.append([at, -1 if roll() < 0.5 else 1])
	bat_phase = roll() * BAT_PERIOD


func _play(delta: float) -> void:
	left -= delta
	if left <= 0.0:
		lose_life("Trop tard, le seau reste au fond")
		return
	if crank != 0:
		speed = minf(MAX_SPEED, maxf(speed, MIN_SPEED) + RAMP * delta)
		swing = move_toward(swing, speed / MAX_SPEED, SWING_RISE * delta)
		still = 0.0
	else:
		speed = 0.0
		swing = maxf(0.1, swing - SWING_FALL * delta)
		still += delta
	var before := depth
	depth = clampf(depth + crank * speed * delta, 0.0, DEPTH)
	if _hits_stone(before) or _hits_bats():
		return
	if hooked >= 0:
		if depth <= TOP:
			if objects[hooked][1]:
				win_round("Le seau est remonté !")
			else:
				lose_life("Ce n'est pas le bon seau")
		return
	if still >= HOOK_SECONDS:
		for i in objects.size():
			if absf(object_depth(i) - depth) <= TOLERANCE:
				hooked = i
				tug = clock
				return


func bats_active() -> bool:
	return bats >= 0.0 and fmod(clock + bat_phase, BAT_PERIOD) < BAT_SECONDS


func _hits_stone(before: float) -> bool:
	if before == depth:
		return false
	for stone: Array in stones:
		var low := minf(before, depth) - STONE_BAND
		var high := maxf(before, depth) + STONE_BAND
		if stone[0] >= low and stone[0] <= high and swing_x() * stone[1] > STONE_REACH:
			lose_life("Le seau a cogné une pierre")
			return true
	return false


func _hits_bats() -> bool:
	if bats_active() and absf(depth - bats) <= BAT_BAND:
		lose_life("Les chauves-souris emmêlent la corde")
		return true
	return false


func _act(seat: int, action: String, value: Variant) -> void:
	if action == "crank" and role(seat) == ACTOR:
		crank = clampi(int(value), -1, 1)
		if crank != 0:
			heading = crank


func _view(seat: int) -> Dictionary:
	var state := {
		"crank": crank,
		"hooked": hooked >= 0,
		"tug": snappedf(clock - tug, 0.01),
		"left": snappedf(left, 0.1),
	}
	if role(seat) == GUIDE:
		state["depth"] = snappedf(depth, 0.01)
		state["swing"] = snappedf(swing_x(), 0.01)
		state["surface"] = snappedf(surface(), 0.01)
		state["objects"] = range(objects.size()).map(
			func(i: int) -> Array:
				return [snappedf(object_depth(i), 0.01), objects[i][1], i == hooked]
		)
		state["stones"] = stones.duplicate(true)
		state["bats"] = bats if bats_active() else -1.0
		state["bat_depth"] = bats
	return state


func _dump() -> Dictionary:
	return {"depth": snappedf(depth, 0.01), "hooked": hooked, "crank": crank}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	if role(seat) == GUIDE:
		_bot_guide(seat, delta, memory)
	else:
		_bot_actor(seat, delta, memory)


func _bot_guide(seat: int, delta: float, memory: Dictionary) -> void:
	memory["think"] = memory.get("think", 0.6) - delta
	if memory["think"] > 0.0:
		return
	memory["think"] = BOT_THINK
	var wanted := _advice()
	if wanted != last_sign():
		input(seat, "sign", wanted)


func _advice() -> int:
	var target := TOP if hooked >= 0 else _good_depth()
	var diff := target - depth
	var way := 1 if diff > 0.0 else -1
	var turn := Sign.DOWN if way > 0 else Sign.UP
	if _in_bats():
		return turn
	var arrived := hooked < 0 and absf(diff) <= TOLERANCE * 0.6 + speed * BOT_LEAD
	if _bats_ahead(way) or arrived:
		return Sign.STOP
	if heading != way:
		return turn
	if _stone_ahead(way):
		return Sign.STOP if swing > STONE_REACH - 0.1 else Sign.SLOW
	return Sign.SLOW if hooked < 0 and absf(diff) <= 1.2 else turn


func _good_depth() -> float:
	for i in objects.size():
		if objects[i][1]:
			return object_depth(i)
	return DEPTH


func _stone_ahead(way: int) -> bool:
	for stone: Array in stones:
		var gap: float = (stone[0] - depth) * way
		if gap > -STONE_BAND and gap < STONE_LOOKAHEAD:
			return true
	return false


func _in_bats() -> bool:
	return bats >= 0.0 and absf(depth - bats) <= BAT_BAND + 0.1


func _bats_ahead(way: int) -> bool:
	if bats < 0.0:
		return false
	var gap := (bats - depth) * way
	var soon := fmod(clock + bat_phase + BAT_WARNING, BAT_PERIOD) < BAT_SECONDS + BAT_WARNING
	return gap > BAT_BAND + 0.1 and gap < BAT_LOOKAHEAD and soon


func _bot_actor(seat: int, delta: float, memory: Dictionary) -> void:
	if last_sign_age() >= BOT_REACT:
		memory["following"] = last_sign()
	var sign_index: int = memory.get("following", -1)
	var told_before_tug: bool = signs.is_empty() or signs.back()[1] < tug
	if hooked >= 0 and clock - tug > BOT_REACT and told_before_tug:
		sign_index = Sign.UP
	var wanted := 0
	match sign_index:
		Sign.DOWN:
			wanted = 1
		Sign.UP:
			wanted = -1
		Sign.SLOW:
			if memory.get("pulsing", -1) != signs.size():
				memory["pulsing"] = signs.size()
				memory["pulse"] = BOT_PULSE_ON
			memory["pulse"] = fmod(memory["pulse"] + delta, BOT_PULSE)
			wanted = heading if memory["pulse"] < BOT_PULSE_ON else 0
	if wanted != crank:
		_act(seat, "crank", wanted)
