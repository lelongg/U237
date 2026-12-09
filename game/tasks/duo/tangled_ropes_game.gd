extends DuoGame

const ROUND_SECONDS := 14.0
const BOT_FIRST := 1.2
const BOT_PER_CROSS := 0.12
const BOT_REACT := 0.6
const BOT_GIVE_UP := 8.0

var ropes := 3
var crossings: Array = []
var targets: Array = []
var pulled: Array = []
var left := ROUND_SECONDS
var elapsed := 0.0


func _init() -> void:
	sign_names.assign(["1", "2", "3", "4", "5"])
	level_at.assign([0, 3, 6, 9, 12])
	(
		level_news
		. assign(
			[
				"Quatre cordes, plus de croisements",
				"Il fait noir : promenez la lanterne pour suivre les cordes",
				"Le nœud bouge pendant qu'on le suit",
				"Deux seaux pleins à remonter, dans l'ordre",
			]
		)
	)


func bottom_of(top: int) -> int:
	var lane := top
	for cross: Array in crossings:
		if lane == cross[1]:
			lane = cross[1] + 1
		elif lane == cross[1] + 1:
			lane = cross[1]
	return lane


func _start_round() -> void:
	left = ROUND_SECONDS
	elapsed = 0.0
	ropes = 3 if level() < 2 else 4 + int(level() >= 4)
	crossings.clear()
	var count := 4 + level() * 2
	for i in count:
		crossings.append([(i + 1.0) / (count + 1.0), roll_index(ropes - 1)])
	var full: Array = []
	var bottoms: Array = range(ropes)
	for k in 2 if level() >= 5 else 1:
		var pick: int = bottoms[roll_index(bottoms.size())]
		bottoms.erase(pick)
		full.append(pick)
	targets.clear()
	for bucket: int in full:
		for top in ropes:
			if bottom_of(top) == bucket:
				targets.append(top)
	pulled.clear()


func _play(delta: float) -> void:
	left -= delta
	elapsed += delta
	if left <= 0.0:
		lose_life("Le temps de puiser est passé")


func _act(seat: int, action: String, value: Variant) -> void:
	if action != "pull" or role(seat) != ACTOR:
		return
	var rope := int(value)
	if rope < 0 or rope >= ropes or rope in pulled:
		return
	pulled.append(rope)
	if rope != targets[pulled.size() - 1]:
		lose_life("Un seau plein de rats !")
	elif pulled.size() >= targets.size():
		win_round("De l'eau claire !")


func _view(seat: int) -> Dictionary:
	var state := {
		"ropes": ropes,
		"pulled": pulled.duplicate(),
		"left": snappedf(left, 0.1),
		"pad": range(ropes),
		"wanted": targets.size(),
	}
	if role(seat) == GUIDE:
		var shift := sin(clock * 1.3) * 0.05 if level() >= 4 else 0.0
		state["crossings"] = crossings.map(
			func(c: Array) -> Array:
				return [snappedf(c[0] + shift * (1 if c[1] % 2 else -1), 0.001), c[1]]
		)
		state["full"] = targets.map(func(t: int) -> int: return bottom_of(t))
		state["dark"] = level() >= 3
	return state


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	if role(seat) == GUIDE:
		memory["wait"] = memory.get("wait", BOT_FIRST + crossings.size() * BOT_PER_CROSS) - delta
		var told: int = memory.get("told", 0)
		if memory["wait"] <= 0.0 and told < targets.size():
			input(seat, "sign", targets[told])
			memory["told"] = told + 1
			memory["wait"] = 0.8
		return
	if last_sign_age() < BOT_REACT and elapsed < BOT_GIVE_UP:
		return
	var heard: Array = signs.map(func(s: Array) -> int: return s[0])
	for rope: int in heard:
		if rope not in pulled:
			_act(seat, "pull", rope)
			return
	if elapsed >= BOT_GIVE_UP:
		_act(seat, "pull", range(ropes).filter(func(r: int) -> bool: return r not in pulled)[0])
