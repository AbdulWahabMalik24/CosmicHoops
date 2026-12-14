extends Node
## Sound: the score swish and chime at the hoop, the end-of-round horn, 3-2-1-GO beeps, the last
## three seconds of each round, and a low ambient hum. The sounds are generated in code (Synth), so
## there are no audio files to license. Set any export below to a real recording to replace one;
## add recordings to the Credits section of the main README with a source link.

@export var hoop_path: NodePath
@export var swish: AudioStream            ## basket scored (default: Synth.score())
@export var buzzer: AudioStream           ## round over (default: Synth.horn())
@export var countdown_beep: AudioStream   ## 3, 2, 1 and the last seconds (default: Synth.beep())
@export var go_beep: AudioStream          ## "GO!" (default: Synth.beep(true))
@export var ambient_loop: AudioStream     ## set Loop on in the import settings (default: Synth.build_ambient())
@export var use_generated_sounds := true
@export var ambient_volume_db := -20.0

var _ui_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _hoop_player: AudioStreamPlayer3D
var _last_whole_second := -1
var _ambient_task := -1
var _built_ambient: AudioStreamWAV  ## written by the worker thread, read once it has finished


func _ready() -> void:
	if use_generated_sounds:
		if swish == null: swish = Synth.score()
		if buzzer == null: buzzer = Synth.horn()
		if countdown_beep == null: countdown_beep = Synth.beep()
		if go_beep == null: go_beep = Synth.beep(true)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.volume_db = -3.0
	add_child(_ui_player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = ambient_volume_db
	add_child(_ambient_player)
	if ambient_loop:
		_start_ambient(ambient_loop)
	elif use_generated_sounds:
		# Building the hum takes a moment, so do it off the main thread.
		_ambient_task = WorkerThreadPool.add_task(func() -> void: _built_ambient = Synth.build_ambient())

	var hoop := get_node_or_null(hoop_path) as Hoop
	if hoop:
		_hoop_player = AudioStreamPlayer3D.new()
		_hoop_player.position = Vector3(0, hoop.rim_height, 0)
		_hoop_player.unit_size = 6.0
		hoop.add_child.call_deferred(_hoop_player)
		hoop.basket_scored.connect(func(): _play_3d(swish))

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_ended", func(_score): play(buzzer))
	WorldUtil.try_connect(gm, &"time_changed", on_time_changed)
	WorldUtil.try_connect(gm, &"countdown_changed", on_countdown_changed)


func _process(_delta: float) -> void:
	if _ambient_task >= 0 and WorkerThreadPool.is_task_completed(_ambient_task):
		WorkerThreadPool.wait_for_task_completion(_ambient_task)
		_ambient_task = -1
		_start_ambient(_built_ambient)


func _exit_tree() -> void:
	if _ambient_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ambient_task)
		_ambient_task = -1


func play(stream: AudioStream) -> void:
	if stream and _ui_player and _ui_player.is_inside_tree():
		_ui_player.stream = stream
		_ui_player.play()


## Beeps once per second for the last 3 seconds, however often time_changed fires.
func on_time_changed(seconds_left: float) -> void:
	var whole := int(ceil(seconds_left))
	if whole != _last_whole_second and whole > 0 and whole <= 3:
		play(countdown_beep)
	_last_whole_second = whole


## 3, 2, 1 beep low; GO (0) beeps high.
func on_countdown_changed(seconds: int) -> void:
	play(go_beep if seconds <= 0 else countdown_beep)


func _start_ambient(stream: AudioStream) -> void:
	_ambient_player.stream = stream
	_ambient_player.play()


func _play_3d(stream: AudioStream) -> void:
	if stream and _hoop_player and _hoop_player.is_inside_tree():
		_hoop_player.stream = stream
		_hoop_player.play()
