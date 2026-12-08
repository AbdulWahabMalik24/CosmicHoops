class_name PerfMonitor
extends Node
## Frame-time capture for the Quest 2 budget (PRD F4: 72 FPS = 13.9 ms per frame).
## Every `log_interval` seconds it prints one line, which you can read on the PC with
##   adb logcat -s godot:* | findstr PERF        (Windows)
##   adb logcat -s godot:* | grep PERF           (macOS / Linux)
## Click the left thumbstick to show the same numbers on a small panel above the left hand.
## Runs in debug builds only, unless `enabled_in_release` is on.

@export var log_interval := 5.0
@export var target_fps := 72.0
@export var enabled_in_release := false
@export var hand: XRController3D            ## where the overlay floats (optional)
@export var toggle_action: StringName = &"primary_click"

var last_report := ""
var overlay_visible := false

var _frames := 0
var _time := 0.0
var _worst := 0.0
var _slow := 0
var _label: Label3D


func _ready() -> void:
	if not OS.is_debug_build() and not enabled_in_release:
		set_process(false)
		return
	if hand != null:
		_label = Label3D.new()
		_label.font_size = 32
		_label.pixel_size = 0.0012
		_label.outline_size = 6
		_label.no_depth_test = true
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.position = Vector3(0, 0.12, 0)
		_label.visible = false
		hand.add_child(_label)
		hand.button_pressed.connect(func(action: String) -> void:
			if action == toggle_action:
				set_overlay_visible(not overlay_visible))


func _process(delta: float) -> void:
	add_frame(delta)
	if _time >= log_interval:
		report()


## Record one frame. Split out so tests can feed known frame times.
func add_frame(delta: float) -> void:
	_frames += 1
	_time += delta
	_worst = maxf(_worst, delta)
	if delta > 1.0 / target_fps * 1.05:  # 5% tolerance for timer jitter
		_slow += 1


## Print a summary of the frames since the last report and start a new window.
func report() -> String:
	if _frames == 0:
		return last_report
	var avg_ms := _time / _frames * 1000.0
	last_report = "[PERF] fps %.1f | frame avg %.1f ms, worst %.1f ms | over budget %d%% | draws %d | prims %dk | objects %d" % [
		_frames / maxf(_time, 0.0001),
		avg_ms,
		_worst * 1000.0,
		roundi(100.0 * _slow / _frames),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
	]
	print(last_report)
	if _label != null:
		_label.text = last_report.replace(" | ", "\n")
	_frames = 0
	_time = 0.0
	_worst = 0.0
	_slow = 0
	return last_report


func set_overlay_visible(on: bool) -> void:
	overlay_visible = on
	if _label != null:
		_label.visible = on
