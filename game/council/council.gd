class_name Council
extends Node

signal stage_changed(stage: Stage)
signal ballot_cast(voter: StringName)
signal verdict_reached(condemned: StringName, tally: Dictionary)
signal examined_target(target: StringName, marked: bool)
signal finished
signal alarm_started(summons: String)
signal alarm_raised(caller: StringName)

enum Stage { IDLE, GATHERING, DEBATE, VOTE, VERDICT }

const STAGE_NAMES := {
	Stage.IDLE: "idle",
	Stage.GATHERING: "gathering",
	Stage.DEBATE: "debate",
	Stage.VOTE: "vote",
	Stage.VERDICT: "verdict",
}
const GROUP := &"council"
const BELLRINGER := "bellringer"
const NOBODY := &""
const BELL_LABEL := "Sonner la cloche (B)"
const PYRE_SCENE := preload("res://council/pyre.tscn")

@export var settings: CouncilSettings
@export var roster: Roster
@export var characters: Node3D
@export var cycle: DayNightCycle
@export var seat_center := Vector3(0, 0, 7.8)
@export var seat_radius := 3.0
@export var pyre_offset := Vector3(0, 0, -3.8)
@export_range(0.0, 180.0) var pyre_gap_degrees := 100.0

var stage := Stage.IDLE
var time_left := 0.0
var ballots := {}
var verdicts := {}
var examined := NOBODY
var examined_marked := false
var tally := {}
var weights := {}
var condemned := NOBODY
var all_voted := false
var caller := NOBODY
var summons := ""
var bells_rung := {}
var alarm_left := -1.0

var _next_caller := NOBODY
var _next_summons := ""

var _pyre: Node3D


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	set_process(false)


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0 and multiplayer.is_server():
		skip_stage()


func _physics_process(delta: float) -> void:
	if alarm_left < 0.0 or not multiplayer.is_server():
		return
	alarm_left = maxf(0.0, alarm_left - delta)
	if alarm_left > 0.0:
		return
	var waiting := false
	for node in get_tree().get_nodes_in_group(Carrier.GROUP):
		var carrier := node as Carrier
		if not carrier.character.alive or carrier.state == Carrier.State.HUMAN:
			continue
		waiting = true
		carrier.start_revert()
	if not waiting:
		alarm_left = -1.0
		alarm_raised.emit(_next_caller)


func start() -> void:
	ballots.clear()
	verdicts.clear()
	tally.clear()
	condemned = NOBODY
	examined = NOBODY
	examined_marked = false
	all_voted = false
	caller = _next_caller
	summons = _next_summons
	_next_caller = NOBODY
	_next_summons = ""
	alarm_left = -1.0
	_seat_characters()
	_enter(Stage.GATHERING)


func abort() -> void:
	if stage == Stage.IDLE:
		return
	_release_characters()
	_enter(Stage.IDLE)


func is_running() -> bool:
	return stage != Stage.IDLE


func skip_stage() -> void:
	match stage:
		Stage.GATHERING:
			_enter(Stage.DEBATE)
		Stage.DEBATE:
			_enter(Stage.VOTE)
		Stage.VOTE:
			_resolve()
		Stage.VERDICT:
			_release_characters()
			_enter(Stage.IDLE)
			if condemned != NOBODY:
				roster.eliminate(condemned, &"pyre")
			finished.emit()


func alarm_label(character: Character) -> String:
	return BELL_LABEL if _can_ring(character) else ""


func raise_alarm(character: Character) -> bool:
	if not multiplayer.is_server() or not _can_ring(character):
		return false
	bells_rung[character.name] = cycle.day
	if character.has_upgrade(&"bell_knell"):
		_knell()
	_next_summons = "%s sonné la cloche du beffroi !" % _subject(character)
	_next_caller = character.name
	alarm_left = settings.alarm_seconds
	ActionFeedback.send(get_tree(), &"alarm", character)
	alarm_started.emit(_next_summons)
	return true


func request_vote(target: StringName, examine := false) -> void:
	_request_vote.rpc_id(1, target, examine)


func is_voting() -> bool:
	return stage == Stage.DEBATE or stage == Stage.VOTE


func can_vote(voter: StringName) -> bool:
	return is_voting() and roster.is_alive(voter)


func cast_vote(voter: StringName, target: StringName, examine := false) -> bool:
	if not multiplayer.is_server():
		return false
	if not can_vote(voter) or target == voter or (target != NOBODY and not roster.is_alive(target)):
		return false
	var first := not ballots.has(voter)
	ballots[voter] = target
	verdicts[voter] = examine and target != NOBODY
	if first:
		ActionFeedback.send(
			get_tree(), &"vote", characters.get_node_or_null(NodePath(voter)) as Character
		)
		ballot_cast.emit(voter)
		if _online():
			_mirror_ballot.rpc(voter)
	if voted_count() >= roster.alive_ids().size():
		all_voted = true
		_resolve()
	return true


func voted_count() -> int:
	return roster.alive_ids().filter(func(id: StringName) -> bool: return ballots.has(id)).size()


func stage_name() -> String:
	return STAGE_NAMES[stage]


func dump_state() -> Dictionary:
	return {
		"stage": stage_name(),
		"time_left": snappedf(time_left, 0.1),
		"ballots": ballots.size(),
		"voted": voted_count(),
		"votes": ballots.duplicate(),
		"visible_targets":
		ballots.values().filter(func(t: StringName) -> bool: return t != NOBODY).size(),
		"all_voted": all_voted,
		"tally": tally.duplicate(),
		"condemned": String(condemned),
		"exam_votes": verdicts.values().filter(func(e: bool) -> bool: return e).size(),
		"examined": String(examined),
		"examined_marked": examined_marked,
		"caller": String(caller),
		"summons": summons,
		"bells_rung": bells_rung.size(),
		"alarm_left": snappedf(alarm_left, 0.1),
	}


func _enter(next: Stage) -> void:
	stage = next
	time_left = _duration(next)
	set_process(next != Stage.IDLE)
	stage_changed.emit(next)
	if _online():
		_mirror_stage.rpc(next, time_left, caller, summons)


func _resolve() -> void:
	tally.clear()
	for voter: StringName in ballots:
		if roster.is_alive(voter):
			tally[ballots[voter]] = tally.get(ballots[voter], 0) + weights.get(voter, 1)
	var best := 0
	var leaders: Array[StringName] = []
	for target: StringName in tally:
		if tally[target] > best:
			best = tally[target]
			leaders = [target]
		elif tally[target] == best:
			leaders.append(target)
	condemned = leaders[0] if leaders.size() == 1 else NOBODY
	if condemned != NOBODY and _wants_exam(condemned):
		examined = condemned
		condemned = NOBODY
		var marks := get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
		examined_marked = marks != null and marks.has_mark(examined)
	if condemned != NOBODY:
		_raise_pyre(condemned)
	_enter(Stage.VERDICT)
	if examined != NOBODY:
		ActionFeedback.send(
			get_tree(),
			&"examine",
			null,
			characters.get_node_or_null(NodePath(examined)) as Character
		)
		examined_target.emit(examined, examined_marked)
	verdict_reached.emit(condemned, tally.duplicate())
	if _online():
		var was_mue := condemned != NOBODY and roster.team_of(condemned) == Roster.Team.MUE
		_mirror_verdict.rpc(condemned, tally.duplicate(), was_mue, examined, examined_marked)


func _wants_exam(target: StringName) -> bool:
	var exams := 0
	var burns := 0
	for voter: StringName in ballots:
		if ballots[voter] == target and roster.is_alive(voter):
			if verdicts.get(voter, false):
				exams += weights.get(voter, 1)
			else:
				burns += weights.get(voter, 1)
	return exams >= burns


func _seat_characters() -> void:
	var seated := roster.alive_ids()
	var arc := TAU - deg_to_rad(pyre_gap_degrees)
	var step := arc / maxi(1, seated.size() - 1)
	for i in seated.size():
		var side := 1 if i % 2 == 1 else -1
		var angle := side * ceili(i / 2.0) * step
		if seated.size() % 2 == 0:
			angle -= step / 2
		var body := characters.get_node(NodePath(seated[i])) as Character
		var seat := seat_center + Vector3(sin(angle), 0, cos(angle)) * seat_radius
		body.teleport(seat.x, 1.0, seat.z)
		body.face(seat_center)
		body.frozen = true


func _release_characters() -> void:
	for child in characters.get_children():
		if child is Character:
			child.frozen = false
	if _pyre:
		_pyre.queue_free()
		_pyre = null


func _raise_pyre(id: StringName) -> void:
	var body := characters.get_node(NodePath(id)) as Character
	var spot := seat_center + pyre_offset
	body.teleport(spot.x, spot.y + 1.4, spot.z)
	body.face(seat_center)
	_pyre = PYRE_SCENE.instantiate()
	_pyre.position = spot
	characters.get_parent().add_child(_pyre)
	Sfx.play_at(&"ignite", spot)
	ActionFeedback.send(get_tree(), &"burn", null, body)


func _duration(s: Stage) -> float:
	match s:
		Stage.GATHERING:
			return settings.gather_seconds
		Stage.DEBATE:
			return settings.debate_seconds
		Stage.VOTE:
			return settings.vote_seconds
		Stage.VERDICT:
			return settings.verdict_seconds
	return 0.0


func _can_act(character: Character) -> bool:
	if character == null or not character.alive or stage != Stage.IDLE or alarm_left >= 0.0:
		return false
	var carrier := character.get_node_or_null("Carrier") as Carrier
	return (
		character.form == Character.Form.HUMAN
		and (carrier == null or carrier.state == Carrier.State.HUMAN)
	)


func _can_ring(character: Character) -> bool:
	if not _can_act(character) or cycle == null or cycle.phase != DayNightCycle.Phase.NIGHT:
		return false
	if bells_rung.get(character.name, 0) == cycle.day:
		return false
	var role := character.get_node_or_null("Role") as Role
	if role == null or role.role_id != BELLRINGER:
		return false
	if character.has_upgrade(&"bell_low_rope"):
		return BelfryTop.footprint(character.global_position)
	return BelfryTop.contains(character.global_position)


func _knell() -> void:
	for node in get_tree().get_nodes_in_group(Carrier.GROUP):
		(node as Carrier).stun(settings.knell_seconds)


func _subject(character: Character) -> String:
	if character.display_name == Match.LOCAL_LABEL:
		return "Vous avez"
	return character.display_name + " a"


func _online() -> bool:
	return multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func _voter_for(peer: int) -> StringName:
	for child in characters.get_children():
		var input := child.get_node_or_null("PlayerInput")
		if (
			child is Character
			and input
			and not input.autopilot
			and input.get_multiplayer_authority() == peer
		):
			return child.name
	return NOBODY


@rpc("any_peer", "call_remote", "reliable")
func _request_vote(target: StringName, examine: bool) -> void:
	var voter := _voter_for(multiplayer.get_remote_sender_id())
	if voter != NOBODY:
		cast_vote(voter, target, examine)


@rpc("authority", "call_remote", "reliable")
func _mirror_stage(next: Stage, remaining: float, who: StringName, reason: String) -> void:
	caller = who
	summons = reason
	if next == Stage.GATHERING:
		ballots.clear()
		tally.clear()
		condemned = NOBODY
		examined = NOBODY
		examined_marked = false
	if next == Stage.IDLE and _pyre:
		_pyre.queue_free()
		_pyre = null
	stage = next
	time_left = remaining
	set_process(next != Stage.IDLE)
	stage_changed.emit(next)


@rpc("authority", "call_remote", "reliable")
func _mirror_ballot(voter: StringName) -> void:
	ballots[voter] = NOBODY
	ballot_cast.emit(voter)


@rpc("authority", "call_remote", "reliable")
func _mirror_verdict(
	verdict: StringName, counts: Dictionary, was_mue: bool, exam: StringName, marked: bool
) -> void:
	condemned = verdict
	tally = counts
	examined = exam
	examined_marked = marked
	if exam != NOBODY:
		examined_target.emit(exam, marked)
	if verdict != NOBODY:
		roster.reveal_teams({verdict: Roster.Team.MUE if was_mue else Roster.Team.VILLAGE})
		_pyre = PYRE_SCENE.instantiate()
		_pyre.position = seat_center + pyre_offset
		characters.get_parent().add_child(_pyre)
		Sfx.play_at(&"ignite", _pyre.position)
	verdict_reached.emit(condemned, tally.duplicate())
