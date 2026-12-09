extends DuoGame

enum Sign { FIRE, BEAM, WASTE, SHOW_BARK, SHOW_RINGS, SHOW_HEART, SHOW_FUNGUS }
enum Feature { BARK, RINGS, HEART, FUNGUS }

const ROUND_SECONDS := 26.0
const LOGS := 3
const VALUES: Array[int] = [2, 2, 3, 2]
const FUNGUS_CHANCE := 0.3
const BOT_REACT := 0.5
const BOT_REPEAT := 2.5

var rules: Array = []
var fallback := 0
var log_features: Array[int] = [0, 0, 0, 0]
var shown := {}
var sorted := 0
var left := ROUND_SECONDS


func _init() -> void:
	(
		sign_names
		. assign(
			[
				"Au feu",
				"Charpente",
				"Rebut",
				"L'écorce ?",
				"Les cernes ?",
				"Le cœur ?",
				"Champignon ?",
			]
		)
	)
	level_at.assign([0, 2, 4, 6, 9])
	(
		level_news
		. assign(
			[
				"Les règles parlent de deux détails à la fois",
				"Une exception : elle passe avant le reste",
				"Les bûches pourries : seul le carnet les reconnaît",
				"Le carnet change de page entre deux bûches",
			]
		)
	)


func bin_for(features: Array[int]) -> int:
	for clause: Array in rules:
		if clause[0].all(func(c: Array) -> bool: return features[c[0]] == c[1]):
			return clause[1]
	return fallback


func needed() -> Array:
	var features: Array = []
	for clause: Array in rules:
		for c: Array in clause[0]:
			if c[0] not in features:
				features.append(c[0])
	return features


func _start_round() -> void:
	left = ROUND_SECONDS
	sorted = 0
	_new_page()
	_new_log()


func _new_page() -> void:
	rules.clear()
	var a := roll_index(2)
	fallback = 1 - a
	var first := roll_index(2)
	var conds: Array = [[first, roll_index(VALUES[first])]]
	if level() >= 2:
		var second := 1 - first if roll() < 0.6 else Feature.HEART
		conds.append([second, roll_index(VALUES[second])])
	rules.append([conds, a])
	if level() >= 3:
		rules.push_front([[[Feature.HEART, 2]], Sign.WASTE])
	if level() >= 4:
		rules.push_front([[[Feature.FUNGUS, 1]], Sign.WASTE])


func _new_log() -> void:
	shown.clear()
	for f in Feature.size():
		log_features[f] = roll_index(VALUES[f])
	log_features[Feature.FUNGUS] = 1 if level() >= 4 and roll() < FUNGUS_CHANCE else 0
	if roll() < 0.4:
		var clause: Array = rules.back()
		for c: Array in clause[0]:
			log_features[c[0]] = c[1]
		if level() >= 3 and log_features[Feature.HEART] == 2:
			log_features[Feature.HEART] = roll_index(2)


func _play(delta: float) -> void:
	left -= delta
	if left <= 0.0:
		lose_life("Les bûches attendent encore")


func _act(seat: int, action: String, value: Variant) -> void:
	if role(seat) != ACTOR or not (value is float or value is int):
		return
	var index := int(value)
	match action:
		"show":
			if index >= 0 and index < Feature.size():
				shown[index] = log_features[index]
				if index == Feature.BARK and level() >= 4:
					shown[Feature.FUNGUS] = log_features[Feature.FUNGUS]
		"sort":
			_sort(index)


func _sort(bin: int) -> void:
	if bin < 0 or bin > Sign.WASTE:
		return
	if bin != bin_for(log_features):
		lose_life("Mauvais tas : le contremaître râle")
		return
	sorted += 1
	if sorted >= LOGS:
		win_round("Bûches rangées !")
		return
	if level() >= 5 and sorted == 1:
		_new_page()
		outcome = "Nouvelle page du carnet !"
		outcome_clock = clock
	_new_log()


func _view(seat: int) -> Dictionary:
	var state := {
		"left": snappedf(left, 0.1),
		"sorted": sorted,
		"logs": LOGS,
		"tag": "Lisez le carnet" if role(seat) == GUIDE else "Rangez les bûches",
	}
	if role(seat) == GUIDE:
		state["rules"] = rules.duplicate(true)
		state["fallback"] = fallback
		state["shown"] = shown.duplicate()
		state["pad"] = range(7 if level() >= 4 else 6)
	else:
		state["log"] = log_features.duplicate()
		state["shown"] = shown.keys()
	return state


func _dump() -> Dictionary:
	return {"sorted": sorted, "log": log_features.duplicate(), "answer": bin_for(log_features)}


func _bot(seat: int, delta: float, memory: Dictionary) -> void:
	memory["react"] = memory.get("react", 0.0) + delta
	if memory["react"] < BOT_REACT:
		return
	memory["react"] = 0.0
	if role(seat) == GUIDE:
		_bot_guide(seat, memory)
	else:
		_bot_actor(seat, memory)


func _bot_guide(seat: int, memory: Dictionary) -> void:
	var key := "%d:%d" % [sorted, rules.size()]
	if memory.get("log", "") != key:
		memory["log"] = key
		memory["asked_at"] = -INF
		memory["told"] = false
	for feature: int in needed():
		if feature == Feature.FUNGUS and shown.has(Feature.BARK):
			continue
		if not shown.has(feature):
			if clock - float(memory["asked_at"]) > BOT_REPEAT:
				memory["asked_at"] = clock
				input(seat, "sign", Sign.SHOW_BARK + feature)
			return
	if not memory["told"]:
		memory["told"] = true
		input(seat, "sign", bin_for(log_features))


func _bot_actor(seat: int, memory: Dictionary) -> void:
	var seen: float = memory.get("seen", -INF)
	for s: Array in signs:
		if s[2] == seat or float(s[1]) <= seen:
			continue
		memory["seen"] = float(s[1])
		var index := int(s[0])
		if index <= Sign.WASTE:
			_act(seat, "sort", index)
		else:
			var feature := Feature.BARK if index == Sign.SHOW_FUNGUS else index - Sign.SHOW_BARK
			_act(seat, "show", feature)
		return
