extends DuoGame

enum Sign { SOFT, MEDIUM, HARD, WAIT }

const ROUND_SECONDS := 14.0
const BANDS: Array[Vector2] = [Vector2(0.12, 0.34), Vector2(0.42, 0.62), Vector2(0.72, 0.94)]
const PERIOD := 2.2
const FAST_PERIOD := 1.7
const VEIN_WIDTH := 0.14
const VEIN_REACH := 0.85
const KNOT := 0.17
const SLIP := 2.4
const COOLDOWN := 0.7
const LAG := 0.5
const BOT_SIGN := 0.8
const BOT_PLACE := 1.4
const BOT_AIM := 0.25

var force := 1
var angle := 0.0
var knots: Array = []
var wedge := Vector2.INF
var placed_clock := 0.0
var needed := 1
var done := 0
var left := ROUND_SECONDS
var elapsed := 0.0
var cooldown := 0.0
var last_strike := -1.0


func _init() -> void:
	sign_names.assign(["Doux", "Moyen", "Fort", "Attends"])
	(
		level_news
		. assign(
			[
				"Des nœuds dans le bois : un coin posé dessus ricoche",
				"Chaque bûche a sa dureté : doux, moyen ou fort",
				"Bûches noueuses : deux coups de coin",
				"Le coin glisse s'il attend trop la masse",
			]
		)
	)


func needle_at(time: float) -> float:
	var period := FAST_PERIOD if level() >= 3 else PERIOD
	return 0.5 - 0.5 * cos(time * TAU / period)


func band() -> Vector2:
	return BANDS[force]


func vein_point(s: float) -> Vector2:
	return Vector2.from_angle(angle) * s


func _start_round() -> void:
	left = ROUND_SECONDS
	elapsed = 0.0
	done = 0
	needed = 2 if level() >= 4 else 1
	force = roll_index(BANDS.size()) if level() >= 3 else 1
	_new_vein()


func _new_vein() -> void:
	angle = roll_range(-1.2, 1.2)
	wedge = Vector2.INF
	cooldown = 0.0
	knots.clear()
	if level() < 2:
		return
	var side := 1.0 if roll() < 0.5 else -1.0
	knots.append(vein_point(side * roll_range(0.2, 0.45)))
	knots.append(vein_point(-side * roll_range(0.5, 0.7)))
	knots.append(Vector2.from_angle(roll_range(0.0, TAU)) * roll_range(0.3, 0.7))


func _play(delta: float) -> void:
	left -= delta
	elapsed += delta
	cooldown = maxf(0.0, cooldown - delta)
	if left <= 0.0:
		lose_life("La bûche n'est pas fendue")
		return
	if level() >= 5 and wedge != Vector2.INF and elapsed - placed_clock > SLIP:
		wedge = Vector2.INF
		cooldown = COOLDOWN
		outcome = "Le coin a glissé"
		outcome_clock = clock


func _act(seat: int, action: String, value: Variant) -> void:
	if action == "place" and role(seat) == GUIDE and value is Array and value.size() == 2:
		_place(Vector2(float(value[0]), float(value[1])))
	elif action == "strike" and role(seat) == ACTOR and cooldown <= 0.0:
		var seen := float(value) if value is float or value is int else elapsed
		_strike(seen if seen > elapsed - LAG and seen <= elapsed + 0.05 else elapsed)


func _place(at: Vector2) -> void:
	if wedge != Vector2.INF or at.length() > 1.0:
		return
	for knot: Vector2 in knots:
		if at.distance_to(knot) < KNOT:
			lose_life("Le coin a ricoché sur un nœud")
			return
	var along := at.dot(Vector2.from_angle(angle))
	var across := absf(at.dot(Vector2.from_angle(angle + PI * 0.5)))
	if across > VEIN_WIDTH or absf(along) > VEIN_REACH:
		outcome = "Pas sur la fente"
		outcome_clock = clock
		return
	wedge = at
	placed_clock = elapsed


func _strike(time: float) -> void:
	cooldown = COOLDOWN
	last_strike = clock
	if wedge == Vector2.INF:
		outcome = "Pas de coin !"
		outcome_clock = clock
		return
	var hit := needle_at(time)
	if hit < band().x:
		outcome = "Trop doux"
		outcome_clock = clock
		return
	if hit > band().y:
		lose_life("Trop fort : le coin a sauté")
		return
	done += 1
	if done >= needed:
		win_round("Fendue !")
		return
	_new_vein()


func _view(seat: int) -> Dictionary:
	var state := {
		"left": snappedf(left, 0.1),
		"time": snappedf(elapsed, 0.01),
		"period": FAST_PERIOD if level() >= 3 else PERIOD,
		"wedge": [wedge.x, wedge.y] if wedge != Vector2.INF else [],
		"done": done,
		"needed": needed,
		"struck": clock - last_strike < 0.4,
		"tag": "Posez le coin" if role(seat) == GUIDE else "Frappez",
	}
	if role(seat) == GUIDE:
		state["angle"] = angle
		state["knots"] = knots.map(func(k: Vector2) -> Array: return [k.x, k.y])
		state["force"] = force
		state["slip"] = SLIP - (elapsed - placed_clock) if level() >= 5 else -1.0
	return state


func _dump() -> Dictionary:
	return {"force": force, "placed": wedge != Vector2.INF, "done": done}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	if role(seat) == GUIDE:
		_bot_guide(seat)
		return
	memory["aim"] = memory.get("aim", roll_range(-BOT_AIM, BOT_AIM))
	var heard := _heard_force(1 - seat)
	if heard < 0 or wedge == Vector2.INF or cooldown > 0.0:
		return
	var wanted_band := BANDS[heard]
	var target: float = (
		(wanted_band.x + wanted_band.y) * 0.5
		+ (wanted_band.y - wanted_band.x) * 0.5 * memory["aim"]
	)
	var now := needle_at(elapsed)
	var after := needle_at(elapsed + delta)
	if (now - target) * (after - target) <= 0.0:
		_act(seat, "strike", elapsed)
		memory.erase("aim")


func _bot_guide(seat: int) -> void:
	var said := _heard_force(seat)
	if elapsed > BOT_SIGN and said != force:
		input(seat, "sign", force)
	if elapsed > BOT_PLACE and wedge == Vector2.INF and clock - last_strike > 0.4:
		for s: float in [0.0, 0.3, -0.3, 0.6, -0.6, 0.15, -0.15]:
			var at := vein_point(s)
			if knots.all(func(k: Vector2) -> bool: return at.distance_to(k) >= KNOT + 0.05):
				_place(at)
				return


func _heard_force(seat: int) -> int:
	for k in range(signs.size() - 1, -1, -1):
		if signs[k][2] == seat and signs[k][0] != Sign.WAIT:
			return signs[k][0]
	return -1
