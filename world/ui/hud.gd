extends Node3D
## In-world scoreboard above the hoop: round name, time left (with a bar), score and the alien target.
## The score pops when it goes up; the clock turns red and pulses in the last 10 seconds.

@export var hoop_path: NodePath  ## fallback score source if there is no GameManager

const PANEL_SIZE := Vector2(2.5, 1.2)
const BAR_WIDTH := 1.0

var score: int = 0

var _round_label: Label3D
var _time_label: Label3D
var _score_label: Label3D
var _alien_label: Label3D
var _bar_pivot: Node3D
var _bar_material: StandardMaterial3D
var _duration := 60.0
var _last_whole_second := -1
var _counting_baskets_locally := true


func _ready() -> void:
	WorldUtil.add_panel(self, PANEL_SIZE, Vector3(0, 0, -0.02), 0.025)

	_round_label = _add(WorldUtil.make_caption("GET READY", 56, WorldUtil.COLOR_CYAN), Vector3(0, 0.44, 0))
	_add(WorldUtil.make_caption("TIME", 34), Vector3(-0.62, 0.26, 0))
	_add(WorldUtil.make_caption("SCORE", 34), Vector3(0.62, 0.26, 0))
	_time_label = _add(WorldUtil.make_label("1:00", 120, WorldUtil.COLOR_TEXT, 700, 0), Vector3(-0.62, -0.05, 0))
	_score_label = _add(WorldUtil.make_label("0", 120, WorldUtil.COLOR_ORANGE, 700, 0), Vector3(0.62, -0.05, 0))
	_alien_label = _add(WorldUtil.make_caption("", 30, WorldUtil.COLOR_GREEN), Vector3(0.62, -0.42, 0))
	WorldUtil.add_divider(self, 0.62, Vector3(0, -0.02, 0), WorldUtil.COLOR_CYAN, true, 0.014)  # thick enough to see from the court

	# Time bar: a dim track with a bright fill that shrinks from the right.
	var track := QuadMesh.new()
	track.size = Vector2(BAR_WIDTH, 0.035)
	var track_mat := WorldUtil.glow(Color(0.4, 0.82, 1.0, 0.15), 1.0)
	track_mat.render_priority = -2
	WorldUtil.add_mesh(self, track, track_mat, Vector3(-0.62, -0.42, 0))
	_bar_pivot = Node3D.new()
	_bar_pivot.position = Vector3(-0.62 - BAR_WIDTH * 0.5, -0.42, 0.002)
	add_child(_bar_pivot)
	var fill := QuadMesh.new()
	fill.size = Vector2(BAR_WIDTH, 0.035)
	_bar_material = WorldUtil.glow(WorldUtil.COLOR_CYAN, 1.2)
	_bar_material.render_priority = -1
	WorldUtil.add_mesh(_bar_pivot, fill, _bar_material, Vector3(BAR_WIDTH * 0.5, 0, 0))

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"time_changed", set_time)
	WorldUtil.try_connect(gm, &"round_started", on_round_started)
	if WorldUtil.try_connect(gm, &"score_changed", set_score):
		_counting_baskets_locally = false
	if _counting_baskets_locally:
		var hoop := get_node_or_null(hoop_path)
		if hoop:
			hoop.connect(&"basket_scored", func(): set_score(score + 1))
	_duration = _first_round_seconds(gm)
	set_time(_duration)
	set_score(0)


## Idle clock: the first round's length from the GameManager, so it matches the real rounds (45 s now).
func _first_round_seconds(gm: Node) -> float:
	var rounds: Array = gm.get(&"rounds") if gm and &"rounds" in gm else []
	if rounds.is_empty():
		return 45.0
	return float(WorldUtil.config_field(rounds[0], "duration", 45.0))


func on_round_started(config: Variant) -> void:
	_round_label.text = str(WorldUtil.config_field(config, "name", "ROUND")).to_upper()
	var alien := int(WorldUtil.config_field(config, "alien_score", 0))
	_alien_label.text = "ALIEN  %d" % alien if alien > 0 else ""
	_duration = maxf(float(WorldUtil.config_field(config, "duration", 60.0)), 0.01)
	set_time(_duration)
	if _counting_baskets_locally:
		set_score(0)


func set_time(seconds_left: float) -> void:
	var s := int(ceil(maxf(seconds_left, 0.0)))
	_time_label.text = "%d:%02d" % [floori(s / 60.0), s % 60]
	var urgent := s <= 10 and s > 0
	var colour := WorldUtil.COLOR_RED if s <= 10 else WorldUtil.COLOR_TEXT
	_time_label.modulate = colour
	var bar_colour := WorldUtil.COLOR_RED if s <= 10 else WorldUtil.COLOR_CYAN
	_bar_material.albedo_color = Color(bar_colour.r * 1.2, bar_colour.g * 1.2, bar_colour.b * 1.2)
	_bar_pivot.scale = Vector3(clampf(seconds_left / _duration, 0.0, 1.0), 1, 1)
	if urgent and s != _last_whole_second and is_inside_tree():
		_pop(_time_label, 1.12)
	_last_whole_second = s


func set_score(value: int) -> void:
	var went_up := value > score
	score = value
	_score_label.text = str(value)
	if went_up and is_inside_tree():
		_pop(_score_label, 1.3)


func _pop(label: Label3D, amount: float) -> void:
	label.scale = Vector3.ONE * amount
	var t := create_tween()
	t.tween_property(label, ^"scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _add(label: Label3D, pos: Vector3) -> Label3D:
	label.position = pos
	add_child(label)
	return label
