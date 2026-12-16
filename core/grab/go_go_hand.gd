class_name GoGoHand
extends Node3D
## Go-Go grab and throw for one hand (PRD B2, B3, B5). Put core/grab/go_go_hand.tscn under each
## XRController3D (main.tscn does).
##
## Controls (button names are the `grab_action` / `aim_action` settings below):
## TRIGGER grabs, letting go of the trigger throws with your hand's swing. While you hold a ball the
## GRIP aims instead: an arc shows where the ball will go (green when it locks onto the hoop) and
## releasing the grip shoots. Teleport (also on the grip, player_rig.gd) is off while a ball is in
## either hand, so the grip never moves you during a shot.
##
## Each frame it estimates the chest from the headset, measures how far the real hand is from it, maps
## that through Go-Go (GoGoSettings) and places a virtual hand (the blue sphere) along the same direction.
## Pull the trigger with the virtual hand on a ball to hold it; let go to throw it with the REAL hand's speed
## (the virtual hand moves many times faster near full extension, which would make throws wild).

signal ball_grabbed(ball: Basketball)
signal ball_thrown(ball: Basketball, velocity: Vector3)
signal aim_lock_changed(locked: bool)

@export var settings: GoGoSettings
## OpenXR float action that grabs (hold) and throws (let go).
@export var grab_action: StringName = &"trigger"
## OpenXR float action that aims a shot while holding a ball (let go to shoot).
@export var aim_action: StringName = &"grip"
## Grab radius (m) around the virtual hand.
@export var grab_radius := 0.18
@export_range(0.0, 1.0) var press_threshold := 0.7
@export_range(0.0, 1.0) var release_threshold := 0.4
## Thrown speed = real hand speed x this (a VR swing is shorter than a real one).
@export var throw_speed_scale := 2.0
@export var max_throw_speed := 14.0
## Hand motion over this many seconds is averaged into the release velocity.
@export var velocity_window := 0.1

const COLOR_IDLE := Color(0.25, 0.75, 1.0)
const COLOR_READY := Color(0.3, 1.0, 0.4)
const COLOR_HOLD := Color(1.0, 0.85, 0.2)
const COLOR_ARC := Color(1.0, 1.0, 1.0, 0.55)
const COLOR_ARC_LOCKED := Color(0.3, 1.0, 0.4, 0.9)
const ARC_DOTS := 36

var controller: XRController3D
var camera: XRCamera3D
var virtual_position := Vector3.ZERO
var real_distance := 0.0
var virtual_distance := 0.0
var held_ball: Basketball = null
var candidate: Basketball = null
## True while the aim button (grip) is held with a ball in this hand (aiming a shot).
var aiming := false
## True while an aimed shot is locked onto the hoop.
var aim_locked := false
## Whether the last throw was bent by the aim assist (for tests and tuning).
var last_throw_assisted := false
var hoop_velocity := Vector3.ZERO

var _grab_down := false
var _aim_down := false
var _hoop: Hoop
var _challenges: ChallengeController
var _rim_previous := Vector3.INF
var _arc: MultiMeshInstance3D
var _arc_material: StandardMaterial3D
var _samples: Array = []  # [seconds, real hand position]
var _last_heading := Vector3(0, 0, -1)
var _anchor: Node3D
var _core_material: StandardMaterial3D
var _zone_material: StandardMaterial3D
var _rod: MeshInstance3D


func _ready() -> void:
	controller = get_parent() as XRController3D
	assert(controller != null, "GoGoHand must be a child of an XRController3D")
	camera = controller.get_parent().get_node_or_null(^"XRCamera3D") as XRCamera3D
	if settings == null:
		settings = GoGoSettings.new()
	_build_visuals()


func _process(delta: float) -> void:
	if camera == null:
		return
	update_virtual_hand()
	_record_sample()
	track_hoop(delta)
	var grab := controller.get_float(grab_action)
	if not _grab_down and grab >= press_threshold:
		_grab_down = true
		try_grab()
	elif _grab_down and grab <= release_threshold:
		_grab_down = false
		throw()
	var aim := controller.get_float(aim_action)
	if not _aim_down and aim >= press_threshold:
		_aim_down = true
		begin_shot_aim()
	elif _aim_down and aim <= release_threshold:
		_aim_down = false
		release_shot()
	update_selection()
	_update_held_ball()
	_update_visuals()
	update_aim_preview()


## Estimated chest: below and slightly behind the head, using only the head's yaw.
func chest_position() -> Vector3:
	var forward := -camera.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.2:
		forward = _last_heading
	else:
		forward = forward.normalized()
		_last_heading = forward
	return camera.global_position + Vector3.DOWN * settings.chest_drop - forward * settings.chest_back


func update_virtual_hand() -> void:
	var chest := chest_position()
	var offset := controller.global_position - chest
	real_distance = offset.length()
	settings.observe_reach(real_distance)
	if real_distance < 0.001:
		virtual_distance = real_distance
		virtual_position = controller.global_position
		return
	virtual_distance = settings.map_distance(real_distance)
	virtual_position = chest + offset / real_distance * virtual_distance


## The nearest grabbable ball inside the grab zone becomes the candidate (and glows).
func update_selection() -> void:
	if held_ball != null or not _game_allows_grab():
		_set_candidate(null)
		return
	var best: Basketball = null
	var best_distance := grab_radius
	for node in get_tree().get_nodes_in_group(&"balls"):
		var ball := node as Basketball
		if ball == null or ball.is_held():
			continue
		var d := ball.global_position.distance_to(virtual_position)
		if d <= best_distance:
			best = ball
			best_distance = d
	_set_candidate(best)


func try_grab() -> bool:
	if held_ball != null or candidate == null or candidate.is_held() or not _game_allows_grab():
		return false
	var ball := candidate
	_set_candidate(null)
	held_ball = ball
	ball.grab(self)
	controller.trigger_haptic_pulse(&"haptic", 0.0, 0.6, 0.08, 0.0)
	ball_grabbed.emit(ball)
	return true


## Let go: the ball leaves with the real hand's average velocity over the last `velocity_window`.
func throw() -> Vector3:
	if held_ball == null:
		return Vector3.ZERO
	var ball := held_ball
	if ball.held_by == self:
		# Shoot from the virtual hand. The ball's own position can be one physics step stale: Jolt syncs
		# a frozen body back to where it was before the last move (right after a grab, the rack slot).
		ball.global_position = virtual_position
	var velocity: Vector3
	if aiming:
		velocity = aimed_shot_velocity()
		last_throw_assisted = aim_locked
	else:
		var raw := (real_hand_velocity() * throw_speed_scale).limit_length(max_throw_speed)
		velocity = assist_throw(ball.global_position, raw)
	held_ball = null
	_end_aim()
	if ball.held_by == self:  # it may have been returned to the rack in the meantime
		ball.gravity_scale = _gravity_scale()  # the challenge controller only sets it on free balls
		ball.release(velocity)
		var gm := get_node_or_null(^"/root/GameManager")
		if gm != null:
			gm.set(&"last_thrower", controller)
		ball_thrown.emit(ball, velocity)
	return velocity


# --- Aiming and aim assist -------------------------------------------------------------------------

## Aim button (grip) pressed: start aiming if this hand holds a ball.
func begin_shot_aim() -> bool:
	if held_ball == null:
		return false
	aiming = true
	aim_locked = false
	return true


## Aim button (grip) released: shoot the aimed ball.
func release_shot() -> Vector3:
	if not aiming or held_ball == null:
		_end_aim()
		return Vector3.ZERO
	return throw()


## Where the hand is pointing (the controller's aim pose from Abdul's rig when tracked).
func aim_direction() -> Vector3:
	var source: Node3D = controller
	var rig := get_tree().get_first_node_in_group(&"player_rig")
	if rig != null and rig.has_method(&"aim_node"):
		var aim_node := rig.call(&"aim_node", controller) as XRController3D
		if aim_node != null and aim_node.get_has_tracking_data():
			source = aim_node
	return -source.global_basis.z


## The ideal shot from `from` into the hoop (leading a sliding hoop), or {} if there is no hoop.
func ideal_shot(from: Vector3) -> Dictionary:
	var hoop := find_hoop()
	if hoop == null:
		return {}
	var target_at: Callable
	if hoop.has_method(&"predicted_rim_position"):
		target_at = hoop.predicted_rim_position
	else:  # older hoop: lead with the measured velocity
		var velocity := hoop_velocity
		target_at = func(seconds: float) -> Vector3: return hoop.rim_global_position() + velocity * seconds
	return AimAssist.solve(from, hoop.rim_global_position(), shot_acceleration(), settings.entry_degrees,
		1.0 / Engine.physics_ticks_per_second, target_at)


## Velocity for an aimed shot (grip held). Pointing within the assist cone locks onto the hoop; otherwise the
## ball flies the same kind of arc toward where you point (and misses).
func aimed_shot_velocity() -> Vector3:
	var from := virtual_position  # where the held ball is (see throw())
	var direction := aim_direction()
	var shot := ideal_shot(from)
	var was_locked := aim_locked
	if shot.is_empty():
		aim_locked = false
		var flat := Vector3(direction.x, 0, direction.z).normalized()
		_notify_lock(was_locked)
		return AimAssist.solve(from, from + flat * 5.0 + Vector3.UP * (3.05 - from.y), shot_acceleration(),
			settings.entry_degrees, 1.0 / Engine.physics_ticks_per_second).velocity
	var to_hoop: Vector3 = shot.target - from
	aim_locked = settings.aim_lock and settings.aim_assist > 0.0 \
		and AimAssist.flat_angle(direction, to_hoop) <= settings.assist_cone_degrees
	_notify_lock(was_locked)
	if aim_locked:
		return shot.velocity
	var flat_dir := Vector3(direction.x, 0, direction.z)
	if flat_dir.length() < 0.01:
		flat_dir = Vector3(to_hoop.x, 0, to_hoop.z)
	var reach := Vector2(to_hoop.x, to_hoop.z).length()
	var target := from + flat_dir.normalized() * reach
	target.y = shot.target.y
	return AimAssist.solve(from, target, shot_acceleration(), settings.entry_degrees,
		1.0 / Engine.physics_ticks_per_second).velocity


## Swing throw (let go of the trigger): a throw roughly toward the hoop is turned into a clean shot. We work out where the throw
## would come down at rim height, move that point toward the rim by the assist strength (all the way
## when you throw within half the cone) and fly the same high arc to it. Drops, gentle hand-offs and
## throws well away from the hoop are left alone.
func assist_throw(from: Vector3, raw: Vector3) -> Vector3:
	last_throw_assisted = false
	if settings.aim_assist <= 0.0 or raw.length() < settings.assist_min_speed:
		return raw
	var shot := ideal_shot(from)
	if shot.is_empty():
		return raw
	var strength := AimAssist.strength_for_angle(AimAssist.flat_angle(raw, shot.target - from),
		settings.assist_cone_degrees, settings.aim_assist)
	if strength <= 0.0:
		return raw
	last_throw_assisted = true
	if strength >= 0.999:
		return shot.velocity
	var accel := shot_acceleration()
	var landing := AimAssist.landing_point(from, raw, accel, shot.target.y)
	var target: Vector3 = landing.lerp(shot.target, strength)
	target.y = shot.target.y
	return AimAssist.solve(from, target, accel, settings.entry_degrees, 1.0 / Engine.physics_ticks_per_second).velocity


## Gravity and wind the ball will feel this round (from Will's ChallengeController).
func shot_acceleration() -> Vector3:
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var accel := Vector3.DOWN * gravity * _gravity_scale()
	var challenges := _find_challenges()
	if challenges != null:
		accel += challenges.wind
	return accel


## Follow the rim to estimate the hoop's velocity (to lead the sliding hoop).
func track_hoop(delta: float) -> void:
	var hoop := find_hoop()
	if hoop == null or delta <= 0.0:
		hoop_velocity = Vector3.ZERO
		return
	var rim := hoop.rim_global_position()
	if _rim_previous != Vector3.INF:
		# limit_length: the hoop jumps back to centre when a round resets it, which is not a velocity
		hoop_velocity = hoop_velocity.lerp(((rim - _rim_previous) / delta).limit_length(3.0), 0.3)
	_rim_previous = rim


func find_hoop() -> Hoop:
	if _hoop == null or not is_instance_valid(_hoop) or not _hoop.is_inside_tree():
		_hoop = _find_in_scene(func(n: Node) -> bool: return n is Hoop) as Hoop
	return _hoop


func _find_challenges() -> ChallengeController:
	if _challenges == null or not is_instance_valid(_challenges) or not _challenges.is_inside_tree():
		_challenges = _find_in_scene(func(n: Node) -> bool: return n is ChallengeController) as ChallengeController
	return _challenges


func _find_in_scene(match: Callable) -> Node:
	var scene := get_tree().current_scene
	var stack: Array[Node] = [scene if scene != null else get_tree().root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if match.call(node):
			return node
		stack.append_array(node.get_children())
	return null


func _gravity_scale() -> float:
	var challenges := _find_challenges()
	return challenges.gravity_scale if challenges != null else 1.0


func _end_aim() -> void:
	var was_locked := aim_locked
	aiming = false
	aim_locked = false
	_notify_lock(was_locked)
	if _arc != null:
		_arc.visible = false


func _notify_lock(was_locked: bool) -> void:
	if aim_locked == was_locked:
		return
	if aim_locked:
		controller.trigger_haptic_pulse(&"haptic", 0.0, 0.35, 0.05, 0.0)
	aim_lock_changed.emit(aim_locked)


## Dotted arc from the ball along the shot it would take if released now.
func update_aim_preview() -> void:
	if not aiming or held_ball == null:
		if aiming:
			_end_aim()
		return
	var velocity := aimed_shot_velocity()
	var accel := shot_acceleration()
	var position := virtual_position
	var step := 1.0 / 30.0
	var shown := 0
	var multimesh := _arc.multimesh
	for i in ARC_DOTS:
		for j in 2:  # dots every 2 steps
			velocity += accel * step
			position += velocity * step
		if position.y < 0.0:
			break
		multimesh.set_instance_transform(i, Transform3D(Basis(), position))
		shown += 1
	multimesh.visible_instance_count = shown
	_arc_material.albedo_color = COLOR_ARC_LOCKED if aim_locked else COLOR_ARC
	_arc.visible = true


func real_hand_velocity() -> Vector3:
	if _samples.size() < 2:
		return Vector3.ZERO
	var first: Array = _samples[0]
	var last: Array = _samples[_samples.size() - 1]
	var dt: float = last[0] - first[0]
	if dt < 0.01:
		return Vector3.ZERO
	return (last[1] - first[1]) / dt


func _record_sample() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_samples.append([now, controller.global_position])
	while _samples.size() > 2 and now - float(_samples[0][0]) > velocity_window:
		_samples.pop_front()


func _update_held_ball() -> void:
	if held_ball == null:
		return
	if not is_instance_valid(held_ball) or held_ball.held_by != self:
		held_ball = null  # returned to the rack (round ended) or taken away
		_end_aim()
		return
	held_ball.global_position = virtual_position


func _set_candidate(ball: Basketball) -> void:
	if ball == candidate:
		return
	if candidate != null and is_instance_valid(candidate):
		candidate.set_highlighted(false, self)
	candidate = ball
	if candidate != null:
		candidate.set_highlighted(true, self)
		controller.trigger_haptic_pulse(&"haptic", 0.0, 0.25, 0.04, 0.0)


func _game_allows_grab() -> bool:
	var gm := get_node_or_null(^"/root/GameManager")
	return gm == null or bool(gm.call(&"can_grab"))


# --- Visuals: a blue virtual hand, a faint grab zone and a line from the real hand when extended ------

func _build_visuals() -> void:
	_anchor = Node3D.new()
	_anchor.top_level = true
	add_child(_anchor)
	_core_material = _unshaded(COLOR_IDLE)
	var core := SphereMesh.new()
	core.radius = 0.035
	core.height = 0.07
	core.radial_segments = 12
	core.rings = 6
	WorldUtil.add_mesh(_anchor, core, _core_material)
	_zone_material = _unshaded(Color(COLOR_IDLE, 0.1))
	var zone := SphereMesh.new()
	zone.radius = grab_radius
	zone.height = grab_radius * 2.0
	zone.radial_segments = 16
	zone.rings = 8
	WorldUtil.add_mesh(_anchor, zone, _zone_material)
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.004
	rod_mesh.bottom_radius = 0.004
	rod_mesh.height = 1.0
	rod_mesh.radial_segments = 6
	rod_mesh.rings = 1
	_rod = MeshInstance3D.new()
	_rod.top_level = true
	_rod.mesh = rod_mesh
	_rod.material_override = _unshaded(Color(COLOR_IDLE, 0.5))
	_rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rod)
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 6
	dot.rings = 3
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dot
	multimesh.instance_count = ARC_DOTS
	multimesh.visible_instance_count = 0
	_arc_material = _unshaded(COLOR_ARC)
	_arc = MultiMeshInstance3D.new()
	_arc.top_level = true
	_arc.multimesh = multimesh
	_arc.material_override = _arc_material
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.visible = false
	add_child(_arc)


func _update_visuals() -> void:
	_anchor.global_position = virtual_position
	var colour := COLOR_IDLE
	var zone_alpha := 0.1
	if held_ball != null:
		colour = COLOR_HOLD
		zone_alpha = 0.04
	elif candidate != null:
		colour = COLOR_READY
		zone_alpha = 0.28
	_core_material.albedo_color = colour
	_zone_material.albedo_color = Color(colour, zone_alpha)
	var from := controller.global_position
	var length := from.distance_to(virtual_position)
	_rod.visible = length > 0.05
	if _rod.visible:
		var direction := (virtual_position - from) / length
		var rod_basis := Basis(Quaternion(Vector3.UP, direction)) * Basis.from_scale(Vector3(1, length, 1))
		_rod.global_transform = Transform3D(rod_basis, (from + virtual_position) * 0.5)


func _unshaded(colour: Color) -> StandardMaterial3D:
	var material := WorldUtil.flat(colour, true)
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
