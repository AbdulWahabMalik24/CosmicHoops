class_name ChallengeController
extends Node
## Applies a round's physics rules from its RoundConfig:
## ball gravity, hoop motion and (stretch goal) cosmic wind.
## Listens to GameManager.round_started(config) once that autoload exists.
## You can also call apply_round() directly with a RoundConfig or a Dictionary.

@export var hoop_path: NodePath
@export var ball_group: StringName = &"balls"

var gravity_scale: float = 1.0   ## Alex's ball can read this on respawn
var wind: Vector3 = Vector3.ZERO ## sideways acceleration on balls in flight (m/s^2)

var _hoop: Hoop


func _ready() -> void:
	_hoop = get_node_or_null(hoop_path) as Hoop
	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_started", apply_round)
	WorldUtil.try_connect(gm, &"session_ended", func(_total, _best): clear())


func apply_round(config: Variant) -> void:
	gravity_scale = float(WorldUtil.config_field(config, "gravity_scale", 1.0))
	var w: Variant = WorldUtil.config_field(config, "wind", Vector3.ZERO)
	wind = w if w is Vector3 else Vector3.ZERO
	if _hoop:
		_hoop.set_motion(_parse_motion(WorldUtil.config_field(config, "hoop_motion", "none")))
		_hoop.reset_scoring()


func clear() -> void:
	gravity_scale = 1.0
	wind = Vector3.ZERO
	if _hoop:
		_hoop.set_motion(Hoop.Motion.NONE)


func _physics_process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(ball_group):
		var ball := node as RigidBody3D
		if ball == null or ball.freeze:
			continue
		if not is_equal_approx(ball.gravity_scale, gravity_scale):
			ball.gravity_scale = gravity_scale
		if wind != Vector3.ZERO and not ball.sleeping and not WorldUtil.is_held(ball):
			ball.apply_central_force(wind * ball.mass)


## hoop_motion may be a String ("none" / "slide") or an enum int (0 / 1),
## depending on how RoundConfig ends up being written.
static func _parse_motion(value: Variant) -> Hoop.Motion:
	if value is int:
		return Hoop.Motion.SLIDE if value == 1 else Hoop.Motion.NONE
	if value is String or value is StringName:
		return Hoop.Motion.SLIDE if String(value).to_lower() == "slide" else Hoop.Motion.NONE
	return Hoop.Motion.NONE
