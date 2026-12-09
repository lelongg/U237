class_name DuoMinigame
extends ScoreMinigame

const PAD_HEIGHT := 44.0
const PAD_PER_ROW := 6
const PAD_WIDTH := 132.0
const PAD_GAP := 8.0
const BANNER_SECONDS := 1.6
const SIGN_SECONDS := 2.5
const GUIDE_TEXT := "À vous de guider"
const ACTOR_TEXT := "À vous d'agir"
const WAITING_TEXT := "En attente d'un partenaire au poste…"

var station := ""
var view := {}
var sign_names: Array[String] = []
var autoplay := false

var _local: DuoGame
var _table: DuoTable
var _role := ""
var _banner := 0.0
var _flash := 0.0
var _bannered := false
var _last_signs := 0
var _last_outcome := ""


func _init() -> void:
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _exit_tree() -> void:
	if _table and is_instance_valid(_table):
		_table.request("leave")


func connect_station(id: String) -> void:
	station = id
	var model := DuoCatalog.create_game(game_id)
	if model:
		sign_names = model.sign_names
	if id.is_empty():
		_local = model
		_local.start(5011 if Harness.fixed_seed() else randi())
		return
	_table = DuoTable.of(get_tree(), id)
	if _table:
		_table.local_view = {}
		_table.request("join")


func play_both(value: bool) -> void:
	autoplay = value
	if _table:
		_table.autoplay(value)


func report() -> void:
	pass


func role() -> String:
	return view.get("role", "")


func guiding() -> bool:
	return role() == DuoGame.GUIDE


func playing() -> bool:
	return view.get("playing", false)


func send(action: String, value: Variant = null) -> void:
	if _local:
		_local.input(0, action, value)
	elif _table:
		_table.request(action, value)


func last_sign() -> int:
	var signs := _heard()
	return signs.back()[0] if signs else -1


func last_sign_age() -> float:
	var signs := _heard()
	return signs.back()[1] if signs else INF


func shows_pad() -> bool:
	return guiding() or view.get("pad_all", false)


func _heard() -> Array:
	return view.get("signs", []).filter(func(s: Array) -> bool: return not s[2])


func _said() -> Array:
	return view.get("signs", []).filter(func(s: Array) -> bool: return s[2])


func _process(delta: float) -> void:
	if _local:
		if autoplay:
			_local.bot(0, delta)
		_local.bot(1, delta)
		_local.tick(delta)
		view = _local.view(0)
	elif _table:
		view = _table.local_view if _table.local_view.get("game_id", "") == game_id else {}
	_banner = maxf(0.0, _banner - delta)
	_flash = maxf(0.0, _flash - delta)
	if role() != _role:
		_role = role()
		if not _role.is_empty():
			_flash = BANNER_SECONDS
			if not _bannered:
				_bannered = true
				_banner = BANNER_SECONDS
			Sfx.play(&"ui_notice")
	var signs: Array = view.get("signs", [])
	var count := signs.size() + int(view.get("round", 0)) * 100
	if count != _last_signs:
		if signs.size() > 0 and count > _last_signs:
			Sfx.play(&"task_hit")
		_last_signs = count
	var outcome: String = view.get("outcome", "")
	if outcome != _last_outcome:
		_last_outcome = outcome
		if not outcome.is_empty():
			Sfx.play(&"task_ring" if outcome.ends_with("!") else &"task_miss")
	if view.has("score"):
		record(int(view["score"]))
	_tick_view(delta)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if shows_pad() and event is InputEventMouseButton and event.pressed:
		var index := _pad_at(event.position)
		if index >= 0:
			send("sign", index)
			accept_event()
			return
	if not view.is_empty():
		_game_input(event)


func _draw() -> void:
	if view.is_empty() or view.get("waiting", false):
		MinigameArt.backdrop(
			self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.4, 0.4, 0.42)
		)
		MinigameArt.vignette(self, size)
		MinigameArt.caption(self, Vector2(0, size.y * 0.5), size.x, WAITING_TEXT, 24)
		return
	_draw_scene()
	MinigameArt.vignette(self, size)
	_draw_hud()
	if shows_pad():
		_draw_pad()
	if not guiding():
		_draw_received()
	var outcome: String = view.get("outcome", "")
	if not outcome.is_empty():
		MinigameArt.caption(self, Vector2(0, size.y * 0.42), size.x, outcome, 30)
	if _banner > 0.0:
		var text: String = view.get("banner", GUIDE_TEXT if guiding() else ACTOR_TEXT)
		var band := Rect2(0, size.y * 0.5 - 30, size.x, 52)
		draw_rect(band, Color(0.05, 0.03, 0.02, 0.8 * minf(1.0, _banner * 3.0)))
		MinigameArt.caption(self, Vector2(0, size.y * 0.5 + 8), size.x, text, 30)
	var news: String = view.get("news", "")
	if not news.is_empty():
		var top := Rect2(0, 0, size.x, 38)
		draw_rect(top, Color(0.05, 0.03, 0.02, 0.85))
		MinigameArt.caption(self, Vector2(0, 27), size.x, news, 22)


func dump_state() -> Dictionary:
	var state := {
		"role": role(),
		"score": view.get("score", 0),
		"lives": view.get("lives", 0),
		"level": view.get("level", 0),
		"round": view.get("round", 0),
		"waiting": view.is_empty() or view.get("waiting", false),
		"sign": last_sign(),
		"said": _said().size(),
		"practice": _local != null,
	}
	state.merge(dump_medals())
	state.merge(_dump_view())
	return state


func pad_center(index: int) -> Vector2:
	return _pad_rect(index).get_center()


func pad_signs() -> Array:
	return view.get("pad", range(sign_names.size()))


func pad_top() -> float:
	var rows := ceili(pad_signs().size() / float(PAD_PER_ROW))
	return size.y - rows * (PAD_HEIGHT + PAD_GAP) - 2.0


func _pad_rect(index: int) -> Rect2:
	var shown := pad_signs()
	var slot := shown.find(index)
	if slot < 0:
		return Rect2()
	var rows := ceili(shown.size() / float(PAD_PER_ROW))
	var row := slot / PAD_PER_ROW
	var in_row := mini(PAD_PER_ROW, shown.size() - row * PAD_PER_ROW)
	var width := minf(PAD_WIDTH, (size.x - PAD_GAP * (in_row + 1)) / maxi(in_row, 1))
	var total := in_row * width + (in_row - 1) * PAD_GAP
	var left := (size.x - total) * 0.5
	var top := size.y - (rows - row) * (PAD_HEIGHT + PAD_GAP)
	return Rect2(left + (slot % PAD_PER_ROW) * (width + PAD_GAP), top, width, PAD_HEIGHT)


func _pad_at(at: Vector2) -> int:
	for i: int in pad_signs():
		if _pad_rect(i).grow(3).has_point(at):
			return i
	return -1


func _draw_pad() -> void:
	var said := _said()
	var lit: int = said.back()[0] if said and said.back()[1] < 0.3 else -1
	for i: int in pad_signs():
		var rect := _pad_rect(i)
		draw_rect(rect, Color(0.95, 0.75, 0.35) if i == lit else Color(0.16, 0.11, 0.07, 0.92))
		draw_rect(rect, Color(0.85, 0.66, 0.32), false, 2.0)
		var text_y := rect.size.y * 0.5 + 6
		MinigameArt.caption(
			self, rect.position + Vector2(0, text_y), rect.size.x, sign_names[i], 17
		)


func _draw_received() -> void:
	var signs := _heard()
	if signs.is_empty():
		return
	var age := last_sign_age()
	if age < SIGN_SECONDS:
		var alpha := clampf((SIGN_SECONDS - age) / 0.6, 0.0, 1.0)
		var rect := Rect2(size.x * 0.5 - 150, _sign_top(), 300, 56)
		draw_rect(rect, Color(0.08, 0.05, 0.03, 0.85 * alpha))
		draw_rect(rect, Color(0.95, 0.75, 0.35, alpha), false, 3.0)
		MinigameArt.caption(self, rect.position + Vector2(0, 40), rect.size.x, _sign_text(), 30)
	var older: PackedStringArray = []
	for s: Array in signs.slice(0, signs.size() - 1):
		older.append(_name(int(s[0])))
	if older and not shows_pad():
		MinigameArt.caption(self, Vector2(0, size.y - 14), size.x, " · ".join(older), 16)


func _sign_top() -> float:
	return 46.0


func _sign_text() -> String:
	return "« %s »" % _name(last_sign())


func _name(index: int) -> String:
	return sign_names[index] if index >= 0 and index < sign_names.size() else ""


func _draw_hud() -> void:
	MinigameArt.caption(self, Vector2(0, 34), size.x, str(view.get("score", 0)), 34)
	MinigameArt.caption(self, Vector2(16, 22), 160, "Record %d" % best, 16)
	var tag: String = view.get("tag", "Guide" if guiding() else "Acteur")
	if _flash > 0.0:
		var pulse := 0.5 + 0.5 * sin(_flash * 12.0)
		MinigameArt.glow(self, Vector2(96, 38), 70, Color(1.0, 0.75, 0.35, 0.5 * pulse))
		tag = GUIDE_TEXT if guiding() and not view.has("tag") else tag
		if not guiding() and not view.has("tag"):
			tag = ACTOR_TEXT
	MinigameArt.caption(self, Vector2(16, 44), 160, tag, 18 if _flash > 0.0 else 16)
	for k in DuoGame.LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < int(view.get("lives", 0)) else Color(0.3, 0.3, 0.3)
		draw_circle(Vector2(30 + k * 22, 60), 8, color)
	draw_medals(Vector2(size.x - 236, 14), 220)


func _tick_view(_delta: float) -> void:
	pass


func _game_input(_event: InputEvent) -> void:
	pass


func _draw_scene() -> void:
	pass


func _dump_view() -> Dictionary:
	return {}
