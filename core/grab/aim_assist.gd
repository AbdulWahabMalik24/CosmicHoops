class_name AimAssist
extends RefCounted
## Shot maths for the aim assist. Pure functions, so they are easy to test.
##
## A shot is a ballistic arc under a constant acceleration (gravity x the round's gravity scale, plus
## Will's wind). We pick the flight time so the ball comes DOWN into the rim at `entry_degrees` (a high,
## soft arc that drops through the ring), then solve for the launch velocity:
##   target = from + v*T + a*T^2/2        ->   v = (target - from)/T - a*T/2
## Godot steps physics with semi-implicit Euler, which lands a ball a*T*dt/2 off the exact curve; the
## extra  - a*dt/2  term cancels that, so the ball goes through the middle of the ring at any tick rate.


## Flight time for a shot that enters the target at `entry_degrees` below horizontal.
## From vertical speed at arrival = horizontal speed * tan(entry):  g*T^2/2 = d*tan(entry) + dy.
static func flight_time(from: Vector3, target: Vector3, gravity: float, entry_degrees: float) -> float:
	var d := Vector2(target.x - from.x, target.z - from.z).length()
	var dy := target.y - from.y
	var lift := maxf(d * tan(deg_to_rad(entry_degrees)) + dy, 0.05)
	return maxf(sqrt(2.0 * lift / maxf(gravity, 0.01)), 0.25)


## Launch velocity that reaches `target` after `time` seconds under acceleration `accel`.
static func launch_velocity(from: Vector3, target: Vector3, accel: Vector3, time: float, physics_dt: float) -> Vector3:
	return (target - from) / time - accel * (0.5 * time) - accel * (0.5 * physics_dt)


## Full solve. `target_at` (optional, seconds -> position) leads a moving hoop: the aim point is where
## the rim will be when the ball arrives. Returns {velocity, time, target}.
static func solve(from: Vector3, target: Vector3, accel: Vector3, entry_degrees: float,
		physics_dt: float, target_at := Callable()) -> Dictionary:
	var gravity := maxf(-accel.y, 0.01)
	var aim := target
	var time := flight_time(from, aim, gravity, entry_degrees)
	if target_at.is_valid():
		for i in 6:  # flight time and lead depend on each other; a few passes settle it
			aim = target_at.call(time)
			time = flight_time(from, aim, gravity, entry_degrees)
	return {
		"velocity": launch_velocity(from, aim, accel, time, physics_dt),
		"time": time,
		"target": aim,
	}


## Where a throw would come down through height `height` (or reach the floor if it never gets that
## high), simulated under `accel`. Used to measure how far off a grip throw is.
static func landing_point(from: Vector3, velocity: Vector3, accel: Vector3, height: float) -> Vector3:
	var p := from
	var v := velocity
	var step := 1.0 / 60.0
	var reached := from.y >= height
	for i in 600:
		v += accel * step
		var next := p + v * step
		if next.y >= height:
			reached = true
		if (reached and v.y < 0.0 and next.y <= height) or next.y <= 0.0:
			return next
		p = next
	return p


## Horizontal angle (degrees, 0..180) between two directions, ignoring height.
static func flat_angle(a: Vector3, b: Vector3) -> float:
	var fa := Vector2(a.x, a.z)
	var fb := Vector2(b.x, b.z)
	if fa.length() < 0.0001 or fb.length() < 0.0001:
		return 180.0
	return rad_to_deg(absf(fa.angle_to(fb)))


## How much of a throw's miss to take away: full strength inside half the cone, fading to
## nothing at the cone's edge.
static func strength_for_angle(angle: float, cone_degrees: float, assist: float) -> float:
	if angle >= cone_degrees:
		return 0.0
	var half := cone_degrees * 0.5
	if angle <= half:
		return assist
	return assist * (1.0 - (angle - half) / maxf(cone_degrees - half, 0.001))
