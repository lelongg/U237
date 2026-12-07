class_name Council
extends Node

signal stage_changed(stage: Stage)
signal ballot_cast(voter: StringName)
signal verdict_reached(condemned: StringName, tally: Dictionary)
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
const REPORT_LABEL := "Signaler le corps (B)"
const BELL_LABEL := "Sonner la cloche (B)"
const NEAR_BELFRY := 10.0
const VOWELS := "aeiouyàâéèêëîïôûü"
const DIRECTIONS := [
	"au nord",
	"au nord-est",
	"à l'est",
	"au sud-est",
	"au sud",
	"au sud-ouest",
	"à l'ouest",
	"au nord-ouest"
]
const PYRE_SCENE := preload("res://council/pyre.tscn")

@export var settings: CouncilSettings
@export var roster: Roster
@export var characters: Node3D
@export var clue_board: ClueBoard
@export var cycle: DayNightCycle
@export var bell_position := Vector3.ZERO
@export var bell_radius := 5.0
@export var seat_center := Vector3(0, 0, 7)
@export var seat_radius := 3.0
@export var pyre_offset := Vector3(0, 0, -3.8)
@export_range(0.0, 180.0) var pyre_gap_degrees := 100.0

var stage := Stage.IDLE
var time_left := 0.0
var ballots := {}
var tally := {}
var condemned := NOBODY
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
	tally.clear()
	condemned = NOBODY
	caller = _next_caller
	summons = _next_summons
	_next_caller = NOBODY
	_next_summons = ""
	alarm_left = -1.0
	if clue_board:
		clue_board.mark_bodies_reported()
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
	if _can_report(character):
		return REPORT_LABEL
	if _can_ring(character):
		return BELL_LABEL
	return ""


func raise_alarm(character: Character) -> bool:
	if not multiplayer.is_server():
		return false
	if _can_report(character):
		var body := clue_board.reportable_body(character)
		clue_board.mark_bodies_reported()
		var victim: String = body["victim"]
		_next_summons = (
			"%s signalé le corps %s%s, %s du beffroi."
			% [
				_subject(character),
				"d'" if victim.left(1).to_lower() in VOWELS else "de ",
				victim,
				_where(body["node"].global_position)
			]
		)
	elif _can_ring(character):
		bells_rung[character.name] = cycle.day
		_next_summons = "%s sonné la cloche du beffroi !" % _subject(character)
	else:
		return false
	_next_caller = character.name
	alarm_left = settings.alarm_seconds
	alarm_started.emit(_next_summons)
	return true


func request_vote(target: StringName) -> void:
	_request_vote.rpc_id(1, target)


func can_vote(voter: StringName) -> bool:
	return stage == Stage.VOTE and roster.is_alive(voter) and not ballots.has(voter)


func cast_vote(voter: StringName, target: StringName) -> bool:
	if not multiplayer.is_server():
		return false
	if not can_vote(voter) or target == voter or (target != NOBODY and not roster.is_alive(target)):
		return false
	ballots[voter] = target
	ballot_cast.emit(voter)
	if _online():
		_mirror_ballot.rpc(voter)
	if ballots.size() >= roster.alive_ids().size():
		_resolve()
	return true


func stage_name() -> String:
	return STAGE_NAMES[stage]


func dump_state() -> Dictionary:
	return {
		"stage": stage_name(),
		"time_left": snappedf(time_left, 0.1),
		"ballots": ballots.size(),
		"votes": ballots.duplicate(),
		"tally": tally.duplicate(),
		"condemned": String(condemned),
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
	for target in ballots.values():
		tally[target] = tally.get(target, 0) + 1
	var best := 0
	var leaders: Array[StringName] = []
	for target: StringName in tally:
		if tally[target] > best:
			best = tally[target]
			leaders = [target]
		elif tally[target] == best:
			leaders.append(target)
	condemned = leaders[0] if leaders.size() == 1 else NOBODY
	if condemned != NOBODY:
		_raise_pyre(condemned)
	_enter(Stage.VERDICT)
	verdict_reached.emit(condemned, tally.duplicate())
	if _online():
		var was_mue := condemned != NOBODY and roster.team_of(condemned) == Roster.Team.MUE
		_mirror_verdict.rpc(condemned, tally.duplicate(), was_mue)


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


func _can_report(character: Character) -> bool:
	return (
		_can_act(character)
		and clue_board != null
		and not clue_board.reportable_body(character).is_empty()
	)


func _can_ring(character: Character) -> bool:
	if not _can_act(character) or cycle == null or cycle.phase != DayNightCycle.Phase.NIGHT:
		return false
	if bells_rung.get(character.name, 0) == cycle.day:
		return false
	var role := character.get_node_or_null("Role") as Role
	if role == null or role.role_id != BELLRINGER:
		return false
	var offset := character.global_position - bell_position
	offset.y = 0
	return offset.length() <= bell_radius


func _subject(character: Character) -> String:
	if character.display_name == Match.LOCAL_LABEL:
		return "Vous avez"
	return character.display_name + " a"


func _where(spot: Vector3) -> String:
	var offset := spot - bell_position
	offset.y = 0
	if offset.length() < NEAR_BELFRY:
		return "tout près"
	var angle := fposmod(atan2(offset.x, -offset.z), TAU)
	return DIRECTIONS[roundi(angle / (TAU / DIRECTIONS.size())) % DIRECTIONS.size()]


func _online() -> bool:
	return multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func _voter_for(peer: int) -> StringName:
	for child in characters.get_children():
		var input := child.get_node_or_null("PlayerInput")
		if child is Character and input and input.get_multiplayer_authority() == peer:
			return child.name
	return NOBODY


@rpc("any_peer", "call_remote", "reliable")
func _request_vote(target: StringName) -> void:
	var voter := _voter_for(multiplayer.get_remote_sender_id())
	if voter != NOBODY:
		cast_vote(voter, target)


@rpc("authority", "call_remote", "reliable")
func _mirror_stage(next: Stage, remaining: float, who: StringName, reason: String) -> void:
	caller = who
	summons = reason
	if next == Stage.GATHERING:
		ballots.clear()
		tally.clear()
		condemned = NOBODY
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
func _mirror_verdict(verdict: StringName, counts: Dictionary, was_mue: bool) -> void:
	condemned = verdict
	tally = counts
	if verdict != NOBODY:
		roster.reveal_teams({verdict: Roster.Team.MUE if was_mue else Roster.Team.VILLAGE})
		_pyre = PYRE_SCENE.instantiate()
		_pyre.position = seat_center + pyre_offset
		characters.get_parent().add_child(_pyre)
		Sfx.play_at(&"ignite", _pyre.position)
	verdict_reached.emit(condemned, tally.duplicate())
