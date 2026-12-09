extends DuoGame

enum Sign { NAIL_LEFT, NAIL_RIGHT, SLOW, WEDGE }

const STROKES := 6
const END := 0.9
const MAX_PULL := 3.2
const SLOW_PULL := 1.4
const FIRST_BEAT := 2.6
const BEAT_SHRINK := 0.08
const MIN_BEAT := 1.5
const GRACE := 0.5
const DRIFT_LIMIT := 1.0
const DRIFT_BIAS := 0.35
const TILT_GAIN := 0.5
const NAIL_CLEAR := 0.25
const KNOT_HEIGHT := 0.2
const NAIL_HEIGHT := 0.15
const ROLL_EVERY := 3.5
const ROLL_SECONDS := 1.3
const BOT_REACT := 0.3
const BOT_PULL := 2.4

var saw := 0.0
var turn := 0
var cut := 0.0
var drift := 0.0
var bias := 0.0
var heights: Array[float] = [0.0, 0.0]
var holding: Array[bool] = [false, false]
var targets: Array[float] = [0.0, 0.0]
var beat := FIRST_BEAT
var since := 0.0
var knot := -1.0
var nail := -1.0
var nail_side := 0
var nail_seat := 0
var rolling := 0.0
var roll_clock := 0.0
var _last_saw := 0.0


func _init() -> void:
	sign_names.assign(["Clou à gauche", "Clou à droite", "Doucement", "Cale !"])
	level_at.assign([0, 2, 4, 6, 8])
	(
		level_news
		. assign(
			[
				"Le trait dévie : levez ou baissez votre poignée",
				"Un nœud : tirez doucement",
				"Un clou caché, vu d'un seul côté : prévenez l'autre",
				"La bûche roule : celui qui ne tire pas la cale",
			]
		)
	)


func role(_seat: int) -> String:
	return "sawyer"


func end_of(seat: int) -> float:
	return -1.0 if seat == 0 else 1.0


func _may_sign(_seat: int) -> bool:
	return true


func _start_round() -> void:
	saw = -end_of(guide_seat()) * END
	turn = guide_seat()
	cut = 0.0
	drift = 0.0
	since = 0.0
	beat = maxf(MIN_BEAT, FIRST_BEAT - BEAT_SHRINK * score)
	bias = roll_range(-DRIFT_BIAS, DRIFT_BIAS) if level() >= 2 else 0.0
	knot = roll_range(0.25, 0.6) if level() >= 3 else -1.0
	nail = roll_range(0.55, 0.85) if level() >= 4 else -1.0
	nail_side = -1 if roll() < 0.5 else 1
	nail_seat = roll_index(SEATS)
	rolling = 0.0
	roll_clock = ROLL_EVERY * roll_range(0.5, 1.0)
	_last_saw = saw


func _play(delta: float) -> void:
	since += delta
	if since > beat:
		lose_life("La scie s'est arrêtée")
		return
	var other := 1 - turn
	if holding[other] and since > GRACE:
		lose_life("Les deux tirent : la scie se coince")
		return
	if level() >= 5 and _roll_tick(delta):
		return
	var direction := end_of(turn)
	var wanted := targets[turn] if holding[turn] else saw
	var step := clampf((wanted - saw) * direction, 0.0, MAX_PULL * delta)
	saw += step * direction
	var speed := step / maxf(delta, 0.0001)
	if step > 0.0 and level() >= 2:
		var tilt := heights[0] - heights[1]
		drift += (bias + tilt * TILT_GAIN) * step
	if absf(drift) > DRIFT_LIMIT:
		lose_life("Le trait a dévié")
		return
	if _in_band(knot, KNOT_HEIGHT) and speed > SLOW_PULL and step > 0.01:
		lose_life("Trop vite dans le nœud : la scie coince")
		return
	if _in_band(nail, NAIL_HEIGHT) and drift * nail_side > -NAIL_CLEAR:
		lose_life("La scie a mordu le clou")
		return
	if saw * direction >= END:
		cut += 1.0 / STROKES
		turn = other
		since = 0.0
		if cut >= 0.999:
			win_round("Bûche sciée !")


func _roll_tick(delta: float) -> bool:
	if rolling > 0.0:
		rolling -= delta
		if rolling <= 0.0:
			lose_life("La bûche a roulé")
			return true
		return false
	roll_clock -= delta
	if roll_clock <= 0.0:
		rolling = ROLL_SECONDS
		roll_clock = ROLL_EVERY * roll_range(0.8, 1.3)
	return false


func _in_band(at: float, height: float) -> bool:
	return at >= 0.0 and cut >= at and cut <= at + height


func _act(seat: int, action: String, value: Variant) -> void:
	match action:
		"pull":
			if value is Array and value.size() >= 2:
				targets[seat] = clampf(float(value[0]), -1.0, 1.0)
				heights[seat] = clampf(float(value[1]), -1.0, 1.0)
		"hold":
			holding[seat] = bool(value)
			targets[seat] = saw
		"wedge":
			if rolling > 0.0 and seat != turn:
				rolling = 0.0


func _view(seat: int) -> Dictionary:
	var state := {
		"saw": snappedf(saw, 0.01),
		"turn": turn == seat,
		"cut": snappedf(cut, 0.01),
		"drift": snappedf(drift, 0.01),
		"heights": [snappedf(heights[0], 0.01), snappedf(heights[1], 0.01)],
		"beat": snappedf(clampf(1.0 - since / beat, 0.0, 1.0), 0.01),
		"knot": knot,
		"rolling": snappedf(rolling, 0.01),
		"side": end_of(seat),
		"pad_all": true,
		"banner": "Chacun tire la scie à son tour",
		"tag": "À vous de tirer" if turn == seat else "Lâchez, l'autre tire",
	}
	if seat == nail_seat and nail >= 0.0:
		state["nail"] = [nail, nail_side]
	return state


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	var mine := turn == seat
	memory["react"] = memory.get("react", 0.0) + delta if mine == memory.get("mine", false) else 0.0
	memory["mine"] = mine
	if seat == nail_seat and nail >= 0.0 and cut >= nail - 0.4 and not memory.get("warned", false):
		memory["warned"] = true
		input(seat, "sign", Sign.NAIL_LEFT if nail_side < 0 else Sign.NAIL_RIGHT)
	if rolling > 0.0 and not mine and ROLL_SECONDS - rolling > BOT_REACT:
		_act(seat, "wedge", true)
	if not mine:
		if holding[seat]:
			_act(seat, "hold", false)
		return
	if memory["react"] < BOT_REACT:
		return
	if not holding[seat]:
		_act(seat, "hold", true)
	var speed := BOT_PULL
	if knot >= 0.0 and cut >= knot - 0.1 and cut <= knot + KNOT_HEIGHT:
		speed = SLOW_PULL * 0.85
	var wanted := _bot_drift(seat)
	var height := clampf((wanted - drift) * 3.0 * (1.0 if seat == 0 else -1.0), -1.0, 1.0)
	var aim := saw + end_of(seat) * speed * delta * 1.05
	_act(seat, "pull", [aim, height])


func _bot_drift(seat: int) -> float:
	var nail_known := seat == nail_seat
	var side := nail_side
	if not nail_known:
		side = 0
		for s: Array in signs:
			if s[2] != seat and s[0] == Sign.NAIL_LEFT:
				side = -1
			elif s[2] != seat and s[0] == Sign.NAIL_RIGHT:
				side = 1
	if nail >= 0.0 and side != 0 and cut >= nail - 0.35:
		return -side * 0.5
	return 0.0
