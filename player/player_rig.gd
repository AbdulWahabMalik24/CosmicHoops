class_name PlayerRig
extends Node
## Abdul's player rig (PRD epic D). Add player/player_rig.tscn to the main scene next to XROrigin3D.
##
## Player API (README contract, used by the game loop):
##   place_at(position, facing)     put the player's HEAD at `position` (feet on position.y), facing `facing`
##   set_movement_enabled(enabled)  freeze or unfreeze all locomotion (snap turn still works)
## Extras:
##   reset_to_spawn()               back to the shooting spot, facing the hoop
##   set_movement_mode(mode)        ComfortSettings.Movement.TELEPORT or .SMOOTH
##
## Controls (grab is the trigger and belongs to the ball code, so it is never read here):
##   Grip (hold)              aim the teleport arc; release to glide there      [teleport mode]
##   Thumbstick while aiming  choose the direction you face on arrival           [teleport mode]
##   Lean from your centre    move; farther = faster                             [smooth mode]
##   Thumbstick left / right  snap turn
##   A / X                    smooth: re-centre here; teleport: back to the shooting spot
##   Left Menu button         comfort panel (movement mode, turn angle, vignette)
##
## Locomotion pauses while any menu is open (Will's laser pointer uses the trigger then), while the game
## loop has disabled movement, and while a ball is held: smooth movement stops (so leaning to shoot never
## moves you) and the grip aims the shot instead of a teleport.

signal teleported(head_position: Vector3)
signal placed(head_position: Vector3)
signal movement_mode_changed(mode: int)

const PANEL_SCENE: PackedScene = preload("res://player/ui/comfort_panel.tscn")

@export_group("Nodes")
## Leave empty to use the sibling nodes from root.tscn (../XROrigin3D and its children).
@export var origin: XROrigin3D
@export var camera: XRCamera3D
@export var left_hand: XRController3D
@export var right_hand: XRController3D

@export_group("Play area")
## The shooting spot. Will's layout: origin, facing the hoop 5 m down -Z.
@export var spawn_position := Vector3.ZERO
@export var spawn_facing := Vector3(0, 0, -1)
@export var court_center := Vector2.ZERO
## Will's floor is 12 x 16 m; keep the head 0.3 m inside its edges.
@export var court_half_extents := Vector2(5.7, 7.7)

@export_group("Teleport")
@export var max_teleport_distance := 10.0
## Length of the glide to the destination (s). 0 = instant jump.
@export var glide_time := 0.2
## OpenXR float action that aims and confirms a teleport (the trigger grabs balls).
@export var teleport_action: StringName = &"grip"
@export_range(0.0, 1.0) var trigger_press := 0.6
@export_range(0.0, 1.0) var trigger_release := 0.3
@export_range(0.0, 1.0) var stick_deadzone := 0.5

@export_group("Snap turn")
@export_range(0.3, 1.0) var snap_threshold := 0.7
@export_range(0.0, 0.6) var snap_reset := 0.3

@export_group("Comfort")
@export var settings: ComfortSettings
## Load the player's saved comfort choices at start and save them when changed.
@export var persist_settings := true
## Vignette restriction (0..1) during the teleport glide.
@export_range(0.0, 1.0) var glide_vignette := 0.5
## Seconds after start (or switching to smooth) before the lean centre is set automatically.
@export var auto_calibrate_delay := 1.0
## Turn the player toward the hoop (spawn_position / spawn_facing) once the headset starts tracking.
## The headset's own "forward" is wherever its play area was set up, which can be any direction, so
## without this the game can start with the hoop and the start menu behind the player.
@export var face_hoop_on_start := true

@export_group("Integration")
@export var ball_group: StringName = &"balls"
@export var menu_group: StringName = &"world_menus"

var movement_enabled := true
## True while gliding to a teleport destination.
var busy := false
## The hand currently aiming a teleport, or null.
var aiming_hand: XRController3D = null

@onready var lean: LeanLocomotion = $Lean
var vignette: FovVignette
var lean_guide: LeanGuide
var comfort_panel: ComfortPanel

var _aims := {}         # hand -> TeleportAim
var _aim_nodes := {}    # hand -> XRController3D on the aim pose
var _teleport_down := {} # hand -> bool
var _stick_ready := {}  # hand -> bool (snap-turn hysteresis)
var _calibrate_timer := 0.0
var _start_facing_done := false
var _tracking_time := 0.0
var _last_mode := -1
var _tween: Tween


func _ready() -> void:
	add_to_group(&"player_rig")  # so the game loop can find it: get_tree().get_first_node_in_group(&"player_rig")
	_resolve_nodes()
	if settings == null:
		settings = ComfortSettings.new()
	else:
		settings = settings.duplicate()  # never write the player's choices into the scene file
	if persist_settings:
		settings.load_from()
	settings.changed.connect(_on_settings_changed)
	_last_mode = settings.movement

	vignette = FovVignette.new()
	vignette.name = "FovVignette"
	camera.add_child(vignette)
	lean_guide = LeanGuide.new()
	lean_guide.name = "LeanGuide"
	add_child(lean_guide)
	lean_guide.setup(self)
	comfort_panel = PANEL_SCENE.instantiate() as ComfortPanel
	comfort_panel.rig = self
	add_child(comfort_panel)

	for hand in hands():
		_teleport_down[hand] = false
		_stick_ready[hand] = true
		var aim_node := XRController3D.new()
		aim_node.name = String(hand.name) + "Aim"
		aim_node.tracker = hand.tracker
		aim_node.pose = &"aim"
		origin.add_child(aim_node)
		_aim_nodes[hand] = aim_node
		var aim := TeleportAim.new()
		aim.name = String(hand.name) + "Teleport"
		add_child(aim)
		_aims[hand] = aim
		hand.button_pressed.connect(_on_button_pressed.bind(hand))
	if origin.has_signal(&"pose_recentered"):
		origin.connect(&"pose_recentered", recentre)
	if origin.has_signal(&"focus_gained"):
		origin.connect(&"focus_gained", _on_headset_focus_gained)
	_calibrate_timer = auto_calibrate_delay


func _process(delta: float) -> void:
	_tick_start_facing(delta)
	_tick_auto_calibration(delta)
	for hand in hands():
		_poll_teleport(hand)
		process_stick(hand, hand.get_vector2(&"primary").x)
	step(delta)


## Movement and comfort for one frame: smooth movement, court bounds and the vignette.
## Separate from input polling so tests (and a future desktop simulator) can drive it directly.
func step(delta: float) -> void:
	if settings.movement == ComfortSettings.Movement.SMOOTH and not busy:
		var velocity := lean.step(delta, can_move() and not is_holding_ball(), camera.position, origin.global_basis)
		origin.global_position += velocity * delta
	else:
		lean.stop()
	if not busy:
		_keep_head_on_court()
	var restriction := 0.0
	if settings.vignette:
		if busy:
			restriction = glide_vignette
		elif settings.movement == ComfortSettings.Movement.SMOOTH:
			restriction = lean.restriction_for_speed(lean.velocity.length())
	vignette.apply_restriction(restriction, delta)


# --- Player API -----------------------------------------------------------------------------------

## Put the player's head at `position` (x, z), feet at position.y, facing `facing` (flattened).
## A zero `facing` keeps the current direction. Cancels any aim, glide or smooth movement.
func place_at(position: Vector3, facing: Vector3 = Vector3.ZERO) -> void:
	_stop_glide()
	cancel_aim()
	lean.stop()
	origin.global_transform = compute_destination(position, facing)
	placed.emit(head_position())


func set_movement_enabled(enabled: bool) -> void:
	movement_enabled = enabled
	if not enabled:
		cancel_aim()
		lean.stop()


func is_movement_enabled() -> bool:
	return movement_enabled


func reset_to_spawn() -> void:
	place_at(spawn_position, spawn_facing)


func set_movement_mode(mode: ComfortSettings.Movement) -> void:
	settings.movement = mode


## True when the player may move right now (game loop allows it, no menu open, not mid-glide).
func can_move() -> bool:
	return movement_enabled and not busy and not is_menu_open()


func is_menu_open() -> bool:
	for menu in get_tree().get_nodes_in_group(menu_group):
		var node := menu as Node3D
		if node != null and node.is_visible_in_tree():
			return true
	return false


## True if any ball is in a hand. Works with Alex's ball whether it exposes is_held() or held / is_held.
func is_holding_ball() -> bool:
	for ball in get_tree().get_nodes_in_group(ball_group):
		if ball.has_method(&"is_held"):
			if bool(ball.call(&"is_held")):
				return true
		elif "is_held" in ball and bool(ball.get(&"is_held")):
			return true
		elif "held" in ball and bool(ball.get(&"held")):
			return true
	return false


func hands() -> Array[XRController3D]:
	var result: Array[XRController3D] = []
	for hand in [left_hand, right_hand]:
		if hand != null:
			result.append(hand)
	return result


func aim_node(hand: XRController3D) -> XRController3D:
	return _aim_nodes.get(hand)


func teleport_aim(hand: XRController3D) -> TeleportAim:
	return _aims.get(hand)


# --- Head helpers ---------------------------------------------------------------------------------

func head_position() -> Vector3:
	return camera.global_position


## The direction the head faces, flattened onto the floor.
func head_forward_flat() -> Vector3:
	var forward := -camera.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.05:  # looking straight up or down
		forward = -origin.global_basis.z
		forward.y = 0.0
	return forward.normalized()


## The origin transform that puts the head at `target` (x, z) with feet on target.y, facing `facing`.
## The player is not at the origin's centre in room-scale VR, so we solve for the head, not the origin.
func compute_destination(target: Vector3, facing: Vector3) -> Transform3D:
	var yaw := _yaw_to(facing)
	var new_basis := Basis(Vector3.UP, yaw) * origin.global_basis
	var offset := new_basis * camera.position
	return Transform3D(new_basis, Vector3(target.x - offset.x, target.y, target.z - offset.z))


func is_inside_court(point: Vector3) -> bool:
	var local := Vector2(point.x, point.z) - court_center
	return absf(local.x) <= court_half_extents.x and absf(local.y) <= court_half_extents.y


func is_valid_teleport_target(point: Vector3) -> bool:
	var head := head_position()
	return is_inside_court(point) and Vector2(point.x - head.x, point.z - head.z).length() <= max_teleport_distance


# --- Teleport -------------------------------------------------------------------------------------

func begin_aim(hand: XRController3D) -> bool:
	# With a ball in either hand the grip aims the shot (core/grab/go_go_hand.gd), never a teleport.
	if settings.movement != ComfortSettings.Movement.TELEPORT or not can_move() or is_holding_ball():
		return false
	if aiming_hand != null and aiming_hand != hand:
		return false
	aiming_hand = hand
	return true


## Recompute the arc for the aiming hand. `aim` defaults to that hand's aim pose.
func update_aim(hand: XRController3D, stick: Vector2, aim: Variant = null) -> void:
	if hand != aiming_hand:
		return
	if not can_move() or is_holding_ball():
		cancel_aim()
		return
	var aim_xform: Transform3D = aim if aim is Transform3D else _aim_nodes[hand].global_transform
	_aims[hand].compute(aim_xform, head_position(), head_forward_flat(), stick, stick_deadzone, is_valid_teleport_target)


## Release: glide to the marker if it is valid, otherwise cancel. Returns true if a teleport started.
func end_aim(hand: XRController3D) -> bool:
	if hand != aiming_hand:
		return false
	var aim: TeleportAim = _aims[hand]
	aiming_hand = null
	aim.hide_visuals()
	if aim.landing_valid and can_move() and teleport_to(aim.landing_point, aim.facing):
		hand.trigger_haptic_pulse(&"haptic", 0.0, 0.4, 0.08, 0.0)
		return true
	return false


func cancel_aim() -> void:
	if aiming_hand != null:
		_aims[aiming_hand].hide_visuals()
		aiming_hand = null


## Glide so the head lands on `target`, facing `facing`. The head moves in a straight line while the
## view turns about the head, so it reads as a quick slide, never a swing around the room.
func teleport_to(target: Vector3, facing: Vector3) -> bool:
	if busy:
		return false
	var destination := compute_destination(target, facing)
	if glide_time <= 0.0:
		origin.global_transform = destination
		teleported.emit(head_position())
		return true
	busy = true
	var start_basis := origin.global_basis
	var start_head := head_position()
	var start_y := origin.global_position.y
	var yaw := _yaw_to(facing)
	var camera_local := camera.position
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_glide_step.bind(start_basis, start_head, start_y, yaw, camera_local, target), 0.0, 1.0, glide_time)
	_tween.tween_callback(_finish_glide.bind(destination))
	return true


func _glide_step(t: float, start_basis: Basis, start_head: Vector3, start_y: float, yaw: float, camera_local: Vector3, target: Vector3) -> void:
	var basis_t := Basis(Vector3.UP, yaw * t) * start_basis
	var head_t := start_head.lerp(target, t)
	var offset := basis_t * camera_local
	origin.global_transform = Transform3D(basis_t, Vector3(head_t.x - offset.x, lerpf(start_y, target.y, t), head_t.z - offset.z))


func _finish_glide(destination: Transform3D) -> void:
	origin.global_transform = destination
	busy = false
	teleported.emit(head_position())


func _stop_glide() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	busy = false


func _poll_teleport(hand: XRController3D) -> void:
	var pressed := hand.get_float(teleport_action)
	if not _teleport_down[hand] and pressed >= trigger_press:
		_teleport_down[hand] = true
		begin_aim(hand)
	elif _teleport_down[hand] and pressed <= trigger_release:
		_teleport_down[hand] = false
		end_aim(hand)
	if aiming_hand == hand:
		update_aim(hand, hand.get_vector2(&"primary"))


# --- Snap turn ------------------------------------------------------------------------------------

## Snap-turn logic for one thumbstick reading `x` (-1 left .. +1 right). The stick must come back toward
## the centre between turns, and a hand that is aiming a teleport uses its stick for direction instead.
func process_stick(hand: XRController3D, x: float) -> void:
	if hand == aiming_hand:
		_stick_ready[hand] = false  # avoid a turn when the grip is released with the stick held over
		return
	if _stick_ready.get(hand, true):
		if absf(x) >= snap_threshold:
			snap_turn(1 if x > 0.0 else -1)
			_stick_ready[hand] = false
	elif absf(x) <= snap_reset:
		_stick_ready[hand] = true


## Turn by one snap step about the head. +1 = right, -1 = left.
func snap_turn(direction: int) -> void:
	if busy:
		return
	var head := head_position()
	var angle := -deg_to_rad(settings.snap_turn_degrees) * signf(float(direction))
	var new_basis := Basis(Vector3.UP, angle) * origin.global_basis
	var offset := new_basis * camera.position
	origin.global_transform = Transform3D(new_basis, Vector3(head.x - offset.x, origin.global_position.y, head.z - offset.z))
	lean.velocity = Basis(Vector3.UP, angle) * lean.velocity


# --- Smooth movement ------------------------------------------------------------------------------

## Use where the head is now as the lean centre (smooth mode). Also called when the headset recentres.
func recentre() -> void:
	lean.calibrate(camera.position)


## Once, at startup: as soon as the headset has tracked for a moment, put the player on the shooting
## spot facing the hoop. Only runs with a real headset (use_xr), so tests and the desktop are unaffected.
func _tick_start_facing(delta: float) -> void:
	if _start_facing_done or not face_hoop_on_start:
		return
	if not get_viewport().use_xr or not _head_is_tracked():
		return
	_tracking_time += delta
	if _tracking_time >= 0.3:  # let the first head poses settle
		_start_facing_done = true
		reset_to_spawn()


## Putting the headset on (or coming back from the Meta menu) faces the hoop again, unless a round is
## being played: the first facing may have happened while the headset sat on a desk pointing elsewhere.
func _on_headset_focus_gained() -> void:
	var gm := get_node_or_null(^"/root/GameManager")
	if gm != null and gm.get(&"state") in [1, 2]:  # GameManager.State.COUNTDOWN, PLAYING
		return
	_start_facing_done = false
	_tracking_time = 0.0


## True once the headset reports a real head pose (XRCamera3D itself has no tracking flag).
func _head_is_tracked() -> bool:
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	if head == null:
		return false
	var pose := head.get_pose(&"default")
	return pose != null and pose.has_tracking_data


func _tick_auto_calibration(delta: float) -> void:
	if lean.is_calibrated or settings.movement != ComfortSettings.Movement.SMOOTH:
		return
	_calibrate_timer -= delta
	if _calibrate_timer <= 0.0 and camera.position.length() > 0.01:
		recentre()


func _keep_head_on_court() -> void:
	var head := head_position()
	var low := court_center - court_half_extents
	var high := court_center + court_half_extents
	var clamped := Vector2(clampf(head.x, low.x, high.x), clampf(head.z, low.y, high.y))
	if clamped.x != head.x:
		origin.global_position.x += clamped.x - head.x
		lean.velocity.x = 0.0
	if clamped.y != head.z:
		origin.global_position.z += clamped.y - head.z
		lean.velocity.z = 0.0


# --- Buttons, settings and setup ------------------------------------------------------------------

func _on_button_pressed(action: String, hand: XRController3D) -> void:
	match action:
		"ax_button":
			if is_menu_open() or not movement_enabled:
				return
			if settings.movement == ComfortSettings.Movement.SMOOTH:
				recentre()
			else:
				reset_to_spawn()
		"menu_button":
			if hand == left_hand:  # the right Menu button is the system (Meta) button
				comfort_panel.toggle()


func _on_settings_changed() -> void:
	cancel_aim()
	if settings.movement == ComfortSettings.Movement.SMOOTH:
		if not lean.is_calibrated:
			_calibrate_timer = auto_calibrate_delay
	else:
		lean.stop()
	if persist_settings:
		settings.save_to()
	if settings.movement != _last_mode:
		_last_mode = settings.movement
		movement_mode_changed.emit(settings.movement)


func _yaw_to(facing: Vector3) -> float:
	var wanted := Vector3(facing.x, 0.0, facing.z)
	if wanted.length() < 0.001:
		return 0.0
	return head_forward_flat().signed_angle_to(wanted.normalized(), Vector3.UP)


func _resolve_nodes() -> void:
	if origin == null:
		origin = get_node_or_null(^"../XROrigin3D") as XROrigin3D
	assert(origin != null, "PlayerRig: set `origin` or put the rig next to XROrigin3D")
	if camera == null:
		camera = origin.get_node_or_null(^"XRCamera3D") as XRCamera3D
	if left_hand == null:
		left_hand = origin.get_node_or_null(^"LeftHand") as XRController3D
	if right_hand == null:
		right_hand = origin.get_node_or_null(^"RightHand") as XRController3D
