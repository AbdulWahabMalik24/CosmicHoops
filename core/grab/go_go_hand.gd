class_name GoGoHand
extends Node3D
## Go-Go grab and throw for one hand (PRD B2, B3, B5). Put core/grab/go_go_hand.tscn under each
## XRController3D (main.tscn does). It reads its parent controller's grip only: the trigger belongs to
## teleport and menus.
##
## Each frame it estimates the chest from the headset, measures how far the real hand is from it, maps
## that through Go-Go (GoGoSettings) and places a virtual hand (the blue sphere) along the same direction.
## Squeeze grip with the virtual hand on a ball to hold it; let go to throw it with the REAL hand's speed
## (the virtual hand moves many times faster near full extension, which would make throws wild).

signal ball_grabbed(ball: Basketball)
signal ball_thrown(ball: Basketball, velocity: Vector3)

@export var settings: GoGoSettings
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

var controller: XRController3D
var camera: XRCamera3D
var virtual_position := Vector3.ZERO
var real_distance := 0.0
var virtual_distance := 0.0
var held_ball: Basketball = null
var candidate: Basketball = null

var _grip_down := false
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


func _process(_delta: float) -> void:
	if camera == null:
		return
	update_virtual_hand()
	_record_sample()
	var grip := controller.get_float(&"grip")
	if not _grip_down and grip >= press_threshold:
		_grip_down = true
		try_grab()
	elif _grip_down and grip <= release_threshold:
		_grip_down = false
		throw()
	update_selection()
	_update_held_ball()
	_update_visuals()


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
	held_ball = null
	var velocity := (real_hand_velocity() * throw_speed_scale).limit_length(max_throw_speed)
	if ball.held_by == self:  # it may have been returned to the rack in the meantime
		ball.release(velocity)
		var gm := get_node_or_null(^"/root/GameManager")
		if gm != null:
			gm.set(&"last_thrower", controller)
		ball_thrown.emit(ball, velocity)
	return velocity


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
