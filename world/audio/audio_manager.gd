extends Node
## Sound effects and the ambient loop. Until real sounds are added, it plays
## generated placeholder tones so you can hear that events fire.
## Add any sound files to the Credits section of the main README with a source link.

@export var hoop_path: NodePath
@export var swish: AudioStream
@export var buzzer: AudioStream
@export var countdown_beep: AudioStream
@export var ambient_loop: AudioStream     ## set Loop on in the import settings
@export var use_placeholder_tones := true

var _ui_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _hoop_player: AudioStreamPlayer3D
var _last_whole_second := -1


func _ready() -> void:
	if use_placeholder_tones:
		if swish == null: swish = make_tone(880.0, 0.18)
		if buzzer == null: buzzer = make_tone(180.0, 0.7)
		if countdown_beep == null: countdown_beep = make_tone(660.0, 0.08)

	_ui_player = AudioStreamPlayer.new()
	add_child(_ui_player)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.volume_db = -12.0
	add_child(_ambient_player)
	if ambient_loop:
		_ambient_player.stream = ambient_loop
		_ambient_player.play()

	var hoop := get_node_or_null(hoop_path) as Hoop
	if hoop:
		_hoop_player = AudioStreamPlayer3D.new()
		_hoop_player.position = Vector3(0, hoop.rim_height, 0)
		hoop.add_child.call_deferred(_hoop_player)
		hoop.basket_scored.connect(func(): _play_3d(swish))

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_ended", func(_score): play(buzzer))
	WorldUtil.try_connect(gm, &"time_changed", on_time_changed)


func play(stream: AudioStream) -> void:
	if stream:
		_ui_player.stream = stream
		_ui_player.play()


## Beeps once per second for the last 3 seconds, however often time_changed fires.
func on_time_changed(seconds_left: float) -> void:
	var whole := int(ceil(seconds_left))
	if whole != _last_whole_second and whole > 0 and whole <= 3:
		play(countdown_beep)
	_last_whole_second = whole


func _play_3d(stream: AudioStream) -> void:
	if stream and _hoop_player and _hoop_player.is_inside_tree():
		_hoop_player.stream = stream
		_hoop_player.play()


static func make_tone(freq: float, seconds: float, volume := 0.4) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var envelope := 1.0 - float(i) / n
		var sample := sin(TAU * freq * float(i) / rate) * envelope * volume
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
