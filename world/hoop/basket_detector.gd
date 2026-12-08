class_name BasketDetector
extends RefCounted
## The scoring rule on its own, with no physics, so it can be tested headless.
## A basket = a free ball enters the top sensor, then the bottom sensor,
## moving downward both times, within max_gap seconds.

var max_gap: float = 1.0
var _entered_top: Dictionary = {}  # ball instance id -> time it entered the top sensor


func on_top_entered(ball_id: int, now: float, velocity_y: float, held: bool) -> void:
	if held or velocity_y > 0.0:
		_entered_top.erase(ball_id)  # coming up from below, or carried: not a shot
		return
	_entered_top[ball_id] = now


## Returns true when this entry completes a basket.
func on_bottom_entered(ball_id: int, now: float, velocity_y: float, held: bool) -> bool:
	if not _entered_top.has(ball_id):
		return false
	var entered_at: float = _entered_top[ball_id]
	_entered_top.erase(ball_id)
	if held or velocity_y > 0.0:
		return false
	return now - entered_at <= max_gap


func forget(ball_id: int) -> void:
	_entered_top.erase(ball_id)


func reset() -> void:
	_entered_top.clear()
