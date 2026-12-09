extends DuoGame

enum Sign { YOUR_TURN, LEAK, STUCK }

const ROUND_SECONDS := 14.0
const STROKE := 0.13
const STROKE_SECONDS := 0.45
const WRONG_SPILL := 0.08
const LEAK_RATE := 0.07
const LEAK_CHANCE := 0.55
const DOUBLE_CHANCE := 0.3
const LEAK_SLOTS := 6
const CADENCE := 1.8
const STUCK_CHANCE := 0.3
const STUCK_HOLD := 0.7
const BOT_REACT := 0.3
const BOT_PLUG := 0.5

var water := 0.0
var turn := 0
var swing := 0.0
var leaks: Array = []
var stuck := false
var pressing: Array[float] = [-1.0, -1.0]
var left := ROUND_SECONDS
var since := 0.0


func _init() -> void:
	sign_names.assign(["À toi !", "Fuite !", "Grippée !"])
	level_at.assign([0, 2, 4, 6, 9])
	(
		level_news
		. assign(
			[
				"Des fuites : celui qui ne pompe pas les bouche",
				"La corde s'use : pompez sans traîner entre deux coups",
				"Poignée grippée : appui long quand elle est marquée",
				"Les fuites s'ouvrent deux par deux",
			]
		)
	)


func role(_seat: int) -> String:
	return "pumper"


func _may_sign(_seat: int) -> bool:
	return true


func ready_to_press() -> bool:
	return swing <= 0.0


func _start_round() -> void:
	water = 0.0
	turn = guide_seat()
	swing = 0.0
	leaks.clear()
	stuck = false
	pressing = [-1.0, -1.0]
	left = ROUND_SECONDS
	since = 0.0


func _play(delta: float) -> void:
	left -= delta
	swing = maxf(0.0, swing - delta)
	if ready_to_press():
		since += delta
	water = maxf(0.0, water - leaks.size() * LEAK_RATE * delta)
	if left <= 0.0:
		lose_life("Le seau n'est pas plein")
		return
	if level() >= 3 and since > CADENCE and water > 0.0:
		lose_life("La corde a lâché")
		return
	var held := pressing[turn]
	if stuck and held >= 0.0 and clock - held >= STUCK_HOLD:
		_stroke()


func _act(seat: int, action: String, value: Variant) -> void:
	match action:
		"press":
			if bool(value):
				_press(seat)
			else:
				pressing[seat] = -1.0
		"plug":
			var slot := int(value) if value is float or value is int else -1
			if seat != turn and slot in leaks:
				leaks.erase(slot)


func _press(seat: int) -> void:
	pressing[seat] = clock
	if not ready_to_press():
		return
	if seat != turn:
		water = maxf(0.0, water - WRONG_SPILL)
		outcome = "Pas votre tour : l'eau retombe"
		outcome_clock = clock
		return
	if not stuck:
		_stroke()


func _stroke() -> void:
	pressing[turn] = -1.0
	water += STROKE
	swing = STROKE_SECONDS
	since = 0.0
	turn = 1 - turn
	if water >= 1.0:
		win_round("Le seau est plein !")
		return
	var double := level() >= 5
	if level() >= 2 and roll() < (DOUBLE_CHANCE if double else LEAK_CHANCE):
		for k in 2 if double else 1:
			_open_leak()
	stuck = level() >= 4 and roll() < STUCK_CHANCE


func _open_leak() -> void:
	var free: Array = range(LEAK_SLOTS).filter(func(s: int) -> bool: return s not in leaks)
	if free:
		leaks.append(free[roll_index(free.size())])


func _view(seat: int) -> Dictionary:
	return {
		"water": snappedf(water, 0.01),
		"turn": turn == seat,
		"side": -1.0 if seat == 0 else 1.0,
		"beam": snappedf((1.0 if turn == 0 else -1.0) * (1.0 - swing / STROKE_SECONDS * 2.0), 0.01),
		"leaks": leaks.duplicate(),
		"stuck": stuck,
		"held": pressing[seat] >= 0.0,
		"hold_share": snappedf(clampf((clock - pressing[seat]) / STUCK_HOLD, 0, 1), 0.01),
		"left": snappedf(left, 0.1),
		"cadence": snappedf(clampf(1.0 - since / CADENCE, 0, 1), 0.01) if level() >= 3 else -1.0,
		"pad_all": true,
		"banner": "Chacun appuie à son tour",
		"tag": "À vous de pomper" if turn == seat else "Bouchez les fuites",
	}


func _dump() -> Dictionary:
	return {"water": snappedf(water, 0.01), "turn": turn, "leaks": leaks.size(), "stuck": stuck}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	var mine := turn == seat and ready_to_press()
	memory["react"] = memory.get("react", 0.0) + delta if mine else 0.0
	memory["plug"] = memory.get("plug", 0.0) + delta if leaks and seat != turn else 0.0
	if memory["plug"] >= BOT_PLUG:
		memory["plug"] = 0.0
		_act(seat, "plug", leaks[0])
	if mine and memory["react"] >= BOT_REACT and pressing[seat] < 0.0:
		_act(seat, "press", true)
	elif not mine and pressing[seat] >= 0.0 and not stuck:
		_act(seat, "press", false)
