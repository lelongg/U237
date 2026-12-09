class_name DuoGame
extends RefCounted

const LIVES := 3
const SEATS := 2
const GUIDE := "guide"
const ACTOR := "actor"
const SIGN_LOG := 4

var round_pause := 1.4
var restart_seconds := 2.0
var level_at: Array[int] = [0, 2, 4, 6, 9]
var level_news: Array[String] = []
var sign_names: Array[String] = []
var round_index := 0
var score := 0
var lives := LIVES
var runs := 0
var clock := 0.0
var pause := 0.0
var over := 0.0
var news := ""
var news_clock := -INF
var signs: Array = []
var outcome := ""
var outcome_clock := -INF

var _rng_state := 1
var _bot_memory := [{}, {}]


func start(seed_value: int) -> void:
	_rng_state = seed_value & 0x7fffffff
	_reset()


func level() -> int:
	var value := 1
	for i in level_at.size():
		if score >= level_at[i]:
			value = i + 1
	return value


func guide_seat() -> int:
	return round_index % SEATS


func role(seat: int) -> String:
	return GUIDE if seat == guide_seat() else ACTOR


func playing() -> bool:
	return pause <= 0.0 and over <= 0.0


func tick(delta: float) -> void:
	clock += delta
	if over > 0.0:
		over -= delta
		if over <= 0.0:
			_reset()
		return
	if pause > 0.0:
		pause -= delta
		if pause <= 0.0:
			_begin_round()
		return
	_play(delta)


func input(seat: int, action: String, value: Variant) -> void:
	if seat < 0 or seat >= SEATS:
		return
	if action == "sign":
		_sign(seat, int(value))
		return
	if playing():
		_act(seat, action, value)


func view(seat: int) -> Dictionary:
	var state := {
		"role": role(seat),
		"seat": seat,
		"round": round_index,
		"score": score,
		"lives": lives,
		"level": level(),
		"playing": playing(),
		"over": over > 0.0,
		"news": news if clock - news_clock < 2.2 else "",
		"outcome": outcome if clock - outcome_clock < round_pause else "",
		"signs":
		signs.map(
			func(s: Array) -> Array: return [s[0], snappedf(clock - s[1], 0.01), s[2] == seat]
		),
	}
	state.merge(_view(seat))
	return state


func bot(seat: int, delta: float) -> void:
	if playing():
		_bot(seat, delta, _bot_memory[seat])


func dump() -> Dictionary:
	return (
		{
			"round": round_index,
			"score": score,
			"lives": lives,
			"level": level(),
			"runs": runs,
			"guide": guide_seat(),
			"signs": signs.map(func(s: Array) -> int: return s[0]),
			"outcome": outcome,
		}
		. merged(_dump())
	)


func win_round(text := "Réussi !") -> void:
	var before := level()
	score += 1
	_end_round(text)
	if level() > before and level() - 2 < level_news.size():
		news = level_news[level() - 2]
		news_clock = clock


func lose_life(text: String) -> void:
	lives -= 1
	if lives <= 0:
		runs += 1
		over = restart_seconds
		outcome = text
		outcome_clock = clock
		return
	_end_round(text)


func last_sign() -> int:
	return signs.back()[0] if signs else -1


func last_sign_age() -> float:
	return clock - signs.back()[1] if signs else INF


func roll() -> float:
	_rng_state = (_rng_state * 1103515245 + 12345) & 0x7fffffff
	return _rng_state / 2147483648.0


func roll_index(count: int) -> int:
	return mini(floori(roll() * count), count - 1)


func roll_range(low: float, high: float) -> float:
	return lerpf(low, high, roll())


func _reset() -> void:
	score = 0
	lives = LIVES
	round_index = 0
	over = 0.0
	news = ""
	_begin_round()


func _end_round(text: String) -> void:
	outcome = text
	outcome_clock = clock
	round_index += 1
	pause = round_pause


func _begin_round() -> void:
	signs.clear()
	_bot_memory = [{}, {}]
	_start_round()


func _sign(seat: int, index: int) -> void:
	if index < 0 or index >= sign_names.size() or not _may_sign(seat):
		return
	signs.append([index, clock, seat])
	if signs.size() > SIGN_LOG:
		signs.pop_front()


func _may_sign(seat: int) -> bool:
	return role(seat) == GUIDE


func _start_round() -> void:
	pass


func _play(_delta: float) -> void:
	pass


func _act(_seat: int, _action: String, _value: Variant) -> void:
	pass


func _view(_seat: int) -> Dictionary:
	return {}


func _bot(_seat: int, _delta: float, _memory: Dictionary) -> void:
	pass


func _dump() -> Dictionary:
	return {}
