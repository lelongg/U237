extends DuoGame

enum Sign { LIFT, STOP, MORE, TIRED }

const ROUND_SECONDS := 15.0
const LIFT_RATE := 0.5
const SINK := 0.15
const MUD_SINK := 0.4
const STRAIN_BASE := 0.22
const STRAIN_GAP := 0.4
const REST := 0.45
const FIT := 0.18
const SIZES: Array[float] = [0.4, 0.6, 0.8]
const JOLT_EVERY := 2.4
const JOLT := 0.14
const BOUNCE_SECONDS := 0.6
const BOT_REACT := 0.3
const BOT_TIRED := 0.82

var gap := 0.0
var lifting := false
var strain := 0.0
var size := 0.6
var needed := 1
var done := 0
var left := ROUND_SECONDS
var jolt_clock := JOLT_EVERY
var bounce := 0.0


func _init() -> void:
	sign_names.assign(["Lève", "Stop", "Encore un peu", "Je tiens plus !"])
	(
		level_news
		. assign(
			[
				"La boue aspire : la roue redescend vite",
				"Trois tailles de cale : la roue doit monter juste assez",
				"Le cheval tire par à-coups",
				"Deux roues embourbées",
			]
		)
	)


func _may_sign(_seat: int) -> bool:
	return true


func _start_round() -> void:
	gap = 0.0
	lifting = false
	strain = 0.0
	done = 0
	needed = 2 if level() >= 5 else 1
	left = ROUND_SECONDS
	jolt_clock = JOLT_EVERY
	bounce = 0.0
	_pick_size()


func _pick_size() -> void:
	size = SIZES[roll_index(SIZES.size())] if level() >= 3 else SIZES[1]


func _play(delta: float) -> void:
	left -= delta
	bounce = maxf(0.0, bounce - delta)
	if left <= 0.0:
		lose_life("La charrette reste embourbée")
		return
	if lifting:
		gap += LIFT_RATE * delta
		strain += (STRAIN_BASE + gap * STRAIN_GAP) * delta
	else:
		gap -= (MUD_SINK if level() >= 2 else SINK) * delta
		strain -= REST * delta
	strain = maxf(strain, 0.0)
	if level() >= 4:
		jolt_clock -= delta
		if jolt_clock <= 0.0:
			jolt_clock = JOLT_EVERY * roll_range(0.7, 1.3)
			gap += JOLT * (1.0 if roll() < 0.5 else -1.0)
	gap = clampf(gap, 0.0, 1.3)
	if strain >= 1.0:
		lose_life("Le levier a cassé")


func _act(seat: int, action: String, value: Variant) -> void:
	match action:
		"lift":
			if role(seat) == ACTOR:
				lifting = bool(value)
		"wedge":
			if role(seat) == GUIDE and bounce <= 0.0:
				_wedge()


func _wedge() -> void:
	if gap < size:
		bounce = BOUNCE_SECONDS
		return
	if gap > size + FIT:
		lose_life("La cale est tombée dans le trou")
		return
	done += 1
	if done >= needed:
		win_round("La roue est sortie !")
		return
	gap = 0.0
	strain = 0.0
	_pick_size()


func _view(seat: int) -> Dictionary:
	var state := {
		"left": snappedf(left, 0.1),
		"lifting": lifting,
		"pad_all": true,
		"done": done,
		"needed": needed,
		"pad": [Sign.LIFT, Sign.STOP, Sign.MORE] if role(seat) == GUIDE else [Sign.TIRED],
		"tag": "Calez la roue" if role(seat) == GUIDE else "Tenez le levier",
	}
	if role(seat) == GUIDE:
		state["gap"] = snappedf(gap, 0.01)
		state["size"] = size
		state["fit"] = FIT
		state["bounce"] = bounce > 0.0
	else:
		state["strain"] = snappedf(strain, 0.01)
	return state


func _dump() -> Dictionary:
	return {"gap": snappedf(gap, 0.01), "strain": snappedf(strain, 0.01), "lifting": lifting}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	memory["react"] = memory.get("react", 0.0) + delta
	if memory["react"] < BOT_REACT:
		return
	memory["react"] = 0.0
	if role(seat) == GUIDE:
		_bot_wedger(seat)
	else:
		_bot_lifter(seat)


func _bot_wedger(seat: int) -> void:
	var wanted := Sign.LIFT
	if gap >= size + 0.02 and gap <= size + FIT - 0.02:
		_act(seat, "wedge", true)
		wanted = Sign.STOP
	elif gap > size + FIT * 0.5:
		wanted = Sign.STOP
	elif gap > size - 0.15:
		wanted = Sign.MORE
	var heard := _heard_from(1 - seat)
	if heard == Sign.TIRED and wanted != Sign.STOP and strain > 0.0:
		wanted = Sign.STOP
	if wanted != _said_by(seat):
		input(seat, "sign", wanted)


func _bot_lifter(seat: int) -> void:
	var heard := _heard_from(1 - seat)
	var hold := heard == Sign.LIFT or heard == Sign.MORE
	if strain > BOT_TIRED:
		hold = false
		if _said_by(seat) != Sign.TIRED:
			input(seat, "sign", Sign.TIRED)
	if hold != lifting:
		_act(seat, "lift", hold)


func _heard_from(seat: int) -> int:
	for k in range(signs.size() - 1, -1, -1):
		if signs[k][2] == seat:
			return signs[k][0]
	return -1


func _said_by(seat: int) -> int:
	return _heard_from(seat)
