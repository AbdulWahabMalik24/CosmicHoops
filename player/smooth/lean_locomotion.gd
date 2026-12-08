class_name LeanLocomotion
extends Node
## "Human joystick" smooth movement (PRD D3), ported from our Assignment 4 technique.
## The player stands at a calibrated centre point in tracking space. Leaning away from it moves the
## player in the direction of the lean, faster the farther they lean. Speed changes are limited by an
## acceleration, because sudden changes in speed are what the inner ear notices.
## PlayerRig owns this node and decides when it is allowed to move (never while a ball is held).

## Leaning less than this far (m) from the centre does nothing, so standing still never drifts.
@export_range(0.02, 0.2, 0.01) var dead_zone := 0.08
## Leaning this far (m) gives full speed.
@export_range(0.15, 0.6, 0.01) var max_lean := 0.35
## Top speed in m/s. The court is small, so this is lower than in Assignment 4.
@export_range(0.5, 6.0, 0.1) var max_speed := 2.5
## Speed changes by at most this many m/s per second.
@export_range(1.0, 20.0, 0.5) var acceleration := 6.0
## Vignette: none below this speed (m/s), full at restriction_full_speed and above.
@export_range(0.0, 2.0, 0.05) var restriction_start_speed := 0.3
@export_range(0.5, 6.0, 0.1) var restriction_full_speed := 2.5

## Centre of the joystick in tracking space (x, z).
var centre := Vector2.ZERO
var is_calibrated := false
## Current velocity in world space (m/s).
var velocity := Vector3.ZERO


## Target speed (m/s) for a lean of `distance` metres.
func speed_for_lean(distance: float) -> float:
	if distance <= dead_zone:
		return 0.0
	return max_speed * clampf((distance - dead_zone) / (max_lean - dead_zone), 0.0, 1.0)


## Vignette restriction (0..1) for a speed in m/s.
func restriction_for_speed(speed: float) -> float:
	var span := maxf(restriction_full_speed - restriction_start_speed, 0.001)
	return clampf((speed - restriction_start_speed) / span, 0.0, 1.0)


## Use the head's current position in tracking space (XRCamera3D.position) as the centre.
func calibrate(head_local: Vector3) -> void:
	centre = Vector2(head_local.x, head_local.z)
	is_calibrated = true
	velocity = Vector3.ZERO


## How far the head is from the centre, in tracking space (x, z).
func lean_vector(head_local: Vector3) -> Vector2:
	return Vector2(head_local.x, head_local.z) - centre


## Advance one frame and return the velocity to apply. With `active` false the player slows to a stop.
func step(delta: float, active: bool, head_local: Vector3, origin_basis: Basis) -> Vector3:
	var target := Vector3.ZERO
	if active and is_calibrated:
		var lean := lean_vector(head_local)
		var speed := speed_for_lean(lean.length())
		if speed > 0.0:
			target = origin_basis * Vector3(lean.x, 0.0, lean.y).normalized() * speed
	velocity = velocity.move_toward(target, acceleration * delta)
	return velocity


func stop() -> void:
	velocity = Vector3.ZERO
