extends Node
## The game loop (PRD epic A). Registered as the autoload "GameManager" (/root/GameManager).
##
##   MENU -> COUNTDOWN (3-2-1) -> PLAYING (60 s) -> ROUND_SUMMARY -> COUNTDOWN -> ... -> FINAL
##
## Will's world/ listens to the signals below and calls start_session(), next_round() and restart()
## from his menu buttons. The summary waits for NEXT ROUND (no auto-advance).
##
## Sessions only run while a court is attached: core/core.tscn in main.tscn calls attach(self). Without
## one (Will's world/dev/world_sandbox.tscn, which fakes its own loop), the GameManager runs no sessions
## and only keeps the HUD score counting, so the sandbox behaves as it did before this autoload existed.

signal state_changed(state: int)
signal round_started(config: RoundConfig)
signal round_ended(round_score: int)
signal session_ended(total: int, best: int)
## Fires when the displayed whole second changes (and at round start). Read time_left for the exact value.
signal time_changed(seconds_left: float)
signal score_changed(score: int)
## 3, 2, 1 during the countdown, then 0 for "GO".
signal countdown_changed(seconds: int)
signal paused_changed(paused: bool)

enum State { MENU, COUNTDOWN, PLAYING, ROUND_SUMMARY, FINAL }

const SAVE_PATH := "user://scores.cfg"

## Played in order. Edit or add .tres files in core/rounds/.
@export var rounds: Array[RoundConfig] = []
@export var countdown_seconds := 3
## Keep the best total in user://scores.cfg so it survives restarting the app (PRD A6).
@export var persist_best := true

var state: State = State.MENU
var round_index := -1
var score := 0          ## this round
var total := 0          ## this session
var best := 0
var time_left := 0.0
var paused := false
## The controller that last released a ball: it gets the haptic pulse when a basket is scored.
var last_thrower: XRController3D = null

var _court: Node = null
var _countdown_left := 0.0
var _shown_second := -1
var _detached_score := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if persist_best:
		best = load_best()
	get_tree().node_added.connect(_on_node_added)
	# In a normal run Godot adds the first scene's nodes to the tree BEFORE this autoload is ready, so
	# node_added never fires for that scene's hoop or menus and baskets would go uncounted. (Tests
	# miss this because they load scenes after startup.) Catch the nodes that are already there.
	_connect_existing.call_deferred(get_tree().root)


# --- Court (the real game scene) --------------------------------------------------------------------

## core/core.gd calls this from main.tscn. Sessions only run while a court is attached.
func attach(court: Node) -> void:
	_court = court
	_set_state(State.MENU)


func detach(court: Node) -> void:
	if _court == court:
		_court = null
		paused = false
		_set_state(State.MENU)


func is_attached() -> bool:
	return _court != null and is_instance_valid(_court)


func current_round() -> RoundConfig:
	return rounds[round_index] if round_index >= 0 and round_index < rounds.size() else null


func is_last_round() -> bool:
	return round_index >= rounds.size() - 1


## True while a ball may be grabbed: the clock is running and the game is not paused.
## With no court attached (tests, sandboxes) grabbing is always allowed.
func can_grab() -> bool:
	if not is_attached():
		return true
	return state == State.PLAYING and not paused


# --- Called by Will's menu buttons -----------------------------------------------------------------

func start_session() -> void:
	if not is_attached() or rounds.is_empty():
		return
	resume()
	total = 0
	round_index = 0
	_begin_round()


func next_round() -> void:
	if not is_attached() or state != State.ROUND_SUMMARY:
		return
	round_index += 1
	_begin_round()


func restart() -> void:
	start_session()


# --- Pause (B / Y) ----------------------------------------------------------------------------------

func toggle_pause() -> void:
	if paused:
		resume()
	else:
		pause()


func pause() -> void:
	if not is_attached() or paused or not (state == State.COUNTDOWN or state == State.PLAYING):
		return
	paused = true
	paused_changed.emit(true)


func resume() -> void:
	if not paused:
		return
	paused = false
	paused_changed.emit(false)


# --- Loop -------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_attached() or paused:
		return
	match state:
		State.COUNTDOWN:
			_countdown_left -= delta
			var whole := ceili(_countdown_left)
			if whole != _shown_second and whole > 0:
				_shown_second = whole
				countdown_changed.emit(whole)
			if _countdown_left <= 0.0:
				_shown_second = ceili(time_left)  # the clock already shows this second
				countdown_changed.emit(0)
				_set_state(State.PLAYING)
		State.PLAYING:
			time_left = maxf(time_left - delta, 0.0)
			var shown := ceili(time_left)
			if shown != _shown_second:
				_shown_second = shown
				time_changed.emit(time_left)
			if time_left <= 0.0:
				_end_round()


func _begin_round() -> void:
	var config := current_round()
	score = 0
	time_left = config.duration
	_countdown_left = float(countdown_seconds)
	_shown_second = -1
	_set_state(State.COUNTDOWN if countdown_seconds > 0 else State.PLAYING)
	if countdown_seconds <= 0:
		_shown_second = ceili(time_left)
	if _court.has_method(&"on_round_starting"):
		_court.call(&"on_round_starting", config)
	round_started.emit(config)
	score_changed.emit(0)
	time_changed.emit(time_left)
	if countdown_seconds > 0:
		_shown_second = countdown_seconds
		countdown_changed.emit(countdown_seconds)


func _end_round() -> void:
	total += score
	var last := is_last_round()
	_set_state(State.FINAL if last else State.ROUND_SUMMARY)
	if _court.has_method(&"on_round_ended"):
		_court.call(&"on_round_ended")
	round_ended.emit(score)
	if last:
		if total > best:
			best = total
			if persist_best:
				save_best(best)
		session_ended.emit(total, best)


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


# --- Scoring ----------------------------------------------------------------------------------------

## Any Hoop (Will's class) that enters the tree reports baskets here, whatever scene it is in.
func _on_node_added(node: Node) -> void:
	if node is Hoop:
		var hoop := node as Hoop
		if not hoop.basket_scored.is_connected(_on_basket_scored):
			hoop.basket_scored.connect(_on_basket_scored)
	elif node.has_signal(&"start_pressed") and node.has_signal(&"play_again_pressed"):
		# Only used without a court (Will's sandbox): his menu buttons start his fake rounds.
		for signal_name in [&"start_pressed", &"next_pressed", &"play_again_pressed"]:
			if not node.is_connected(signal_name, _reset_detached_score):
				node.connect(signal_name, _reset_detached_score)


func _connect_existing(node: Node) -> void:
	_on_node_added(node)
	for child in node.get_children():
		_connect_existing(child)


func _on_basket_scored() -> void:
	if not is_attached():
		_detached_score += 1
		score_changed.emit(_detached_score)
		return
	if state != State.PLAYING or paused:
		return
	score += 1
	score_changed.emit(score)
	if last_thrower != null and is_instance_valid(last_thrower):
		last_thrower.trigger_haptic_pulse(&"haptic", 0.0, 0.8, 0.15, 0.0)


func _reset_detached_score() -> void:
	if not is_attached():
		_detached_score = 0
		score_changed.emit(0)


# --- Best score -------------------------------------------------------------------------------------

func load_best(path: String = SAVE_PATH) -> int:
	var file := ConfigFile.new()
	return int(file.get_value("scores", "best_total", 0)) if file.load(path) == OK else 0


func save_best(value: int, path: String = SAVE_PATH) -> void:
	var file := ConfigFile.new()
	file.set_value("scores", "best_total", value)
	file.save(path)
