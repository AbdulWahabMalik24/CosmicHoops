extends Node3D
## In-world HUD: round name, timer, score and the alien score to beat.

@export var hoop_path: NodePath  ## fallback score source until GameManager has score_changed

var score: int = 0

var _round_label: Label3D
var _time_label: Label3D
var _score_label: Label3D
var _alien_label: Label3D
var _counting_baskets_locally := true


func _ready() -> void:
	var panel := QuadMesh.new()
	panel.size = Vector2(2.2, 0.9)
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.05, 0.06, 0.16), true), Vector3(0, 0, -0.02))

	_round_label = _add_label("ROUND 1", 64, Vector3(0, 0.3, 0), Color(0.75, 0.85, 1.0))
	_time_label = _add_label("1:00", 140, Vector3(-0.5, -0.1, 0), Color.WHITE)
	_score_label = _add_label("0", 140, Vector3(0.55, -0.1, 0), Color(1.0, 0.6, 0.2))
	_alien_label = _add_label("", 48, Vector3(0.55, -0.36, 0), Color(0.5, 1.0, 0.5))

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"time_changed", set_time)
	WorldUtil.try_connect(gm, &"round_started", on_round_started)
	if WorldUtil.try_connect(gm, &"score_changed", set_score):
		_counting_baskets_locally = false
	if _counting_baskets_locally:
		var hoop := get_node_or_null(hoop_path)
		if hoop:
			hoop.connect(&"basket_scored", func(): set_score(score + 1))
	set_time(60)
	set_score(0)


func on_round_started(config: Variant) -> void:
	_round_label.text = str(WorldUtil.config_field(config, "name", "ROUND")).to_upper()
	var alien := int(WorldUtil.config_field(config, "alien_score", 0))
	_alien_label.text = "ALIEN: %d" % alien if alien > 0 else ""
	set_time(float(WorldUtil.config_field(config, "duration", 60.0)))
	if _counting_baskets_locally:
		set_score(0)


func set_time(seconds_left: float) -> void:
	var s := int(ceil(maxf(seconds_left, 0.0)))
	_time_label.text = "%d:%02d" % [floori(s / 60.0), s % 60]
	_time_label.modulate = Color(1.0, 0.35, 0.35) if s <= 10 else Color.WHITE


func set_score(value: int) -> void:
	score = value
	_score_label.text = str(value)


func _add_label(text: String, font_size: int, pos: Vector3, color: Color) -> Label3D:
	var l := WorldUtil.make_label(text, font_size, color)
	l.position = pos
	add_child(l)
	return l
