class_name BasketDetector
extends RefCounted
## The scoring rule on its own, with no physics, so it can be tested headless.
## A basket = a free ball's centre crosses the rim plane going DOWN, inside the ring.
##
## Positions are in the hoop's local space with the rim centre at the origin (y = 0 is the rim
## plane). The hoop calls update() for every ball on every physics step with its current position.
## Comparing each step with the last one means fast shots can't skip past it, slow low-gravity
## shots have no time limit, and a ball rattling on the rim counts once when it finally drops.
## (The first version used two thin sensors, which fast and angled real throws could miss.)

## Inner radius of the ring (m). The ball's centre must pass inside it.
var radius: float = 0.23

var _previous: Dictionary = {}  # ball instance id -> last local position


## Returns true when this step completes a basket for this ball.
func update(ball_id: int, local_position: Vector3, held: bool) -> bool:
	var had_previous := _previous.has(ball_id)
	var before: Vector3 = _previous.get(ball_id, Vector3.ZERO)
	_previous[ball_id] = local_position
	if held or not had_previous:
		return false
	if not (before.y > 0.0 and local_position.y <= 0.0):
		return false
	# Where the centre was when it crossed the rim plane.
	var t := before.y / (before.y - local_position.y)
	var crossing := before.lerp(local_position, t)
	return Vector2(crossing.x, crossing.z).length() < radius


func forget(ball_id: int) -> void:
	_previous.erase(ball_id)


## Drop balls that no longer exist (freed sandbox balls).
func keep_only(ball_ids: Array) -> void:
	for id in _previous.keys():
		if not ball_ids.has(id):
			_previous.erase(id)


func reset() -> void:
	_previous.clear()
