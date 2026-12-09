extends DuoGame

enum Sign { LEFT, RIGHT, STRAIGHT, SLOW }

const LENGTH := 10.0
const SPEED := 1.3
const SLOW_SPEED := 0.55
const LANE := 0.66
const STEER := 2.4
const HIT := 0.34
const FOG := 0.75
const AHEAD := 4.5
const WALKER_SPEED := 0.55
const FORK_CLEAR := 0.9
const BOT_REACT := 0.35
const BOT_LOOK := 2.2
const BOT_REPEAT := 1.0

var travelled := 0.0
var lane := 0
var x := 0.0
var braking := false
var obstacles: Array = []
var ruts: Array = []
var fork := -1.0
var fork_side := 0
var elapsed := 0.0


func _init() -> void:
	sign_names.assign(["À gauche", "À droite", "Tout droit", "Ralentis"])
	level_at.assign([0, 2, 4, 6, 9])
	(
		level_news
		. assign(
			[
				"Des ornières : elles déportent la charrette d'un côté",
				"Des passants traversent dans la brume",
				"Un carrefour : seul le guide sait quelle rue prendre",
				"La nuit tombe : le guide n'a plus qu'une lanterne",
			]
		)
	)


func walker_x(item: Array, time: float) -> float:
	var span := 4.0
	var phase := fposmod(float(item[1]) + 1.0 + float(item[3]) * time, span)
	return (phase if phase <= 2.0 else span - phase) - 1.0


func obstacle_x(item: Array, time: float) -> float:
	return walker_x(item, time) if item[2] == "walker" else float(item[1])


func _start_round() -> void:
	travelled = 0.0
	lane = 0
	x = 0.0
	braking = false
	elapsed = 0.0
	obstacles.clear()
	ruts.clear()
	fork = LENGTH * 0.6 if level() >= 4 else -1.0
	fork_side = -1 if roll() < 0.5 else 1
	var at := 2.0
	while at < LENGTH - 0.6:
		if fork < 0.0 or absf(at - fork) > FORK_CLEAR:
			var walker := level() >= 3 and roll() < 0.35
			var item := [at, (roll_index(3) - 1) * LANE, "post", 0.0]
			if walker:
				item = [
					at, roll_range(-1.0, 1.0), "walker", WALKER_SPEED * (1 if roll() < 0.5 else -1)
				]
			obstacles.append(item)
		at += roll_range(1.8, 2.5)
	if level() >= 2:
		for k in 2:
			ruts.append([roll_range(1.5, LENGTH - 1.5), -1 if roll() < 0.5 else 1])


func _play(delta: float) -> void:
	elapsed += delta
	var before := travelled
	travelled += (SLOW_SPEED if braking else SPEED) * delta
	x = move_toward(x, lane * LANE, STEER * delta)
	for rut: Array in ruts:
		if before < rut[0] and travelled >= rut[0]:
			lane = clampi(lane + int(rut[1]), -1, 1)
	for item: Array in obstacles:
		if before < item[0] and travelled >= item[0]:
			if absf(obstacle_x(item, elapsed) - x) < HIT:
				lose_life(
					(
						"Un passant renversé !"
						if item[2] == "walker"
						else "La charrette a heurté une borne"
					)
				)
				return
	if fork >= 0.0 and before < fork and travelled >= fork:
		if signf(x) != fork_side or absf(x) < LANE * 0.5:
			lose_life("Mauvaise rue : le client attendra")
			return
	if travelled >= LENGTH:
		win_round("Livré !")


func _act(seat: int, action: String, value: Variant) -> void:
	if role(seat) != ACTOR:
		return
	match action:
		"lane":
			lane = clampi(lane + (1 if float(value) > 0.0 else -1), -1, 1)
		"brake":
			braking = bool(value)


func _view(seat: int) -> Dictionary:
	var guide := role(seat) == GUIDE
	var reach := AHEAD if guide else FOG
	var shown: Array = []
	for item: Array in obstacles:
		var ahead := float(item[0]) - travelled
		if ahead > -0.4 and ahead < reach:
			shown.append(
				[snappedf(ahead, 0.01), snappedf(obstacle_x(item, elapsed), 0.01), item[2]]
			)
	var state := {
		"x": snappedf(x, 0.01),
		"progress": snappedf(travelled / LENGTH, 0.01),
		"braking": braking,
		"obstacles": shown,
		"fog": FOG,
		"ahead": reach,
		"tag": "Guidez la charrette" if guide else "Conduisez",
	}
	if fork >= 0.0 and fork - travelled > -0.4 and fork - travelled < reach:
		state["fork"] = snappedf(fork - travelled, 0.01)
		if guide:
			state["fork_side"] = fork_side
	if guide:
		state["night"] = level() >= 5
		state["ruts"] = (
			ruts
			. filter(
				func(r: Array) -> bool: return r[0] - travelled > -0.3 and r[0] - travelled < AHEAD
			)
			. map(func(r: Array) -> Array: return [snappedf(r[0] - travelled, 0.01), r[1]])
		)
	return state


func _dump() -> Dictionary:
	return {"travelled": snappedf(travelled, 0.01), "lane": lane, "x": snappedf(x, 0.01)}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	memory["react"] = memory.get("react", 0.0) + delta
	if memory["react"] < BOT_REACT:
		return
	memory["react"] = 0.0
	if role(seat) == GUIDE:
		_bot_guide(seat, memory)
	else:
		_bot_driver(seat, memory)


func _bot_guide(seat: int, memory: Dictionary) -> void:
	var plan := _plan()
	var sign := Sign.STRAIGHT
	if plan[0] < plan[1]:
		sign = Sign.LEFT
	elif plan[0] > plan[1]:
		sign = Sign.RIGHT
	if sign == Sign.STRAIGHT:
		return
	var said_at: float = memory.get("said_at", -INF)
	var moved: bool = memory.get("lane", lane) != lane
	if memory.get("said", -1) != sign or moved or clock - said_at > BOT_REPEAT:
		memory["said"] = sign
		memory["lane"] = lane
		memory["said_at"] = clock
		input(seat, "sign", sign)


func _lane_after_ruts(look: float) -> int:
	var future := lane
	for rut: Array in ruts:
		if rut[0] > travelled and rut[0] - travelled < look:
			future = clampi(future + int(rut[1]), -1, 1)
	return future


func _plan() -> Array[int]:
	if fork >= 0.0 and fork > travelled and fork - travelled < BOT_LOOK:
		return [fork_side, _lane_after_ruts(fork - travelled)]
	for item: Array in obstacles:
		var ahead := float(item[0]) - travelled
		if ahead <= 0.0 or ahead > BOT_LOOK:
			continue
		var future := _lane_after_ruts(ahead)
		var arrival := elapsed + ahead / SPEED
		var blocked := func(l: int) -> bool:
			return absf(obstacle_x(item, arrival) - l * LANE) < HIT + 0.12
		for step: int in [0, -1, 1, -2, 2]:
			var candidate := future + step
			if candidate >= -1 and candidate <= 1 and not blocked.call(candidate):
				return [candidate, future]
		return [future, future]
	return [lane, lane]


func _bot_driver(seat: int, memory: Dictionary) -> void:
	var seen: float = memory.get("seen", -INF)
	for s: Array in signs:
		if s[2] == seat or float(s[1]) <= seen:
			continue
		memory["seen"] = float(s[1])
		match int(s[0]):
			Sign.LEFT:
				_act(seat, "lane", -1)
			Sign.RIGHT:
				_act(seat, "lane", 1)
			Sign.SLOW:
				_act(seat, "brake", true)
				memory["brake_until"] = clock + 0.8
	if braking and clock > memory.get("brake_until", 0.0):
		_act(seat, "brake", false)
