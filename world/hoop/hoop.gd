class_name Hoop
extends Node3D
## Hoop with pole, backboard, rim and two scoring sensors.
## Emits basket_scored() when a free ball passes down through the rim.
## Built in code from flat-colour primitives: cheap on Quest and easy to tune
## from the inspector. The node's origin sits on the floor under the rim,
## and the backboard is on the -Z side (the player shoots toward -Z).

signal basket_scored()

enum Motion { NONE, SLIDE }

@export_group("Size")
@export var rim_height: float = 3.05
@export var rim_radius: float = 0.23            ## inner radius of the ring
@export var rim_thickness: float = 0.02
@export var backboard_size: Vector2 = Vector2(1.8, 1.05)
@export var rim_to_board: float = 0.15          ## gap from back of rim to board

@export_group("Motion")
@export var slide_travel: float = 1.5           ## total side-to-side distance (m)
@export var slide_speed: float = 0.5            ## peak speed (m/s)

@export_group("Scoring")
@export var max_sensor_gap: float = 1.0         ## max seconds from top to bottom sensor

var motion: Motion = Motion.NONE

var _detector := BasketDetector.new()
var _body: AnimatableBody3D
var _motion_time := 0.0


func _ready() -> void:
	_detector.max_gap = max_sensor_gap
	_build()


## Rim centre in world space (handy for aiming, audio and tests).
func rim_global_position() -> Vector3:
	return _body.to_global(Vector3(0, rim_height, 0))


## Where the rim centre will be `seconds` from now (used by the aim assist to lead the sliding hoop).
func predicted_rim_position(seconds: float) -> Vector3:
	if motion != Motion.SLIDE or _body == null:
		return rim_global_position()
	var amp := slide_travel * 0.5
	var omega := slide_speed / maxf(amp, 0.001)
	return to_global(Vector3(amp * sin((_motion_time + seconds) * omega), rim_height, 0))


func set_motion(mode: Motion) -> void:
	motion = mode
	_motion_time = 0.0
	if _body:
		_body.position = Vector3.ZERO


func reset_scoring() -> void:
	_detector.reset()


func _physics_process(delta: float) -> void:
	if motion != Motion.SLIDE or _body == null:
		return
	# Sine slide: peak speed = amplitude * omega = slide_speed.
	_motion_time += delta
	var amp := slide_travel * 0.5
	var omega := slide_speed / maxf(amp, 0.001)
	_body.position.x = amp * sin(_motion_time * omega)


func _build() -> void:
	# Everything that moves with the hoop lives under one AnimatableBody3D,
	# so rim and board collisions push balls correctly when the hoop slides.
	_body = AnimatableBody3D.new()
	_body.name = "HoopBody"
	_body.sync_to_physics = true
	_body.collision_layer = WorldUtil.LAYER_WORLD
	_body.collision_mask = 0
	add_child(_body)

	var orange := WorldUtil.flat(Color(1.0, 0.42, 0.08))
	var board_white := WorldUtil.flat(Color(0.9, 0.93, 1.0))
	var steel := WorldUtil.flat(Color(0.32, 0.34, 0.42))

	var rim_outer := rim_radius + rim_thickness * 2.0
	var board_depth := 0.05
	var board_z := -(rim_outer + rim_to_board + board_depth * 0.5)
	var board_y := rim_height - 0.15 + backboard_size.y * 0.5

	# Backboard
	var board := BoxMesh.new()
	board.size = Vector3(backboard_size.x, backboard_size.y, board_depth)
	WorldUtil.add_mesh(_body, board, board_white, Vector3(0, board_y, board_z))
	WorldUtil.add_box_collider(_body, board.size, Vector3(0, board_y, board_z))

	# Target square above the rim
	var square := BoxMesh.new()
	square.size = Vector3(0.59, 0.45, 0.01)
	WorldUtil.add_mesh(_body, square, orange, Vector3(0, rim_height + 0.15, board_z + board_depth * 0.5 + 0.006))

	# Pole behind the board
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.08
	pole.height = board_y
	pole.radial_segments = 12
	var pole_z := board_z - 0.3
	WorldUtil.add_mesh(_body, pole, steel, Vector3(0, board_y * 0.5, pole_z))
	WorldUtil.add_box_collider(_body, Vector3(0.16, board_y, 0.16), Vector3(0, board_y * 0.5, pole_z))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.1, 0.1, 0.3)
	WorldUtil.add_mesh(_body, arm, steel, Vector3(0, board_y, board_z - 0.15))

	# Rim: smooth torus to look at, low-poly torus for collision
	var rim := TorusMesh.new()
	rim.inner_radius = rim_radius
	rim.outer_radius = rim_outer
	WorldUtil.add_mesh(_body, rim, orange, Vector3(0, rim_height, 0))
	var rim_col_mesh := TorusMesh.new()
	rim_col_mesh.inner_radius = rim_radius
	rim_col_mesh.outer_radius = rim_outer
	rim_col_mesh.rings = 24
	rim_col_mesh.ring_segments = 6
	var rim_col := CollisionShape3D.new()
	rim_col.shape = rim_col_mesh.create_trimesh_shape()
	rim_col.position = Vector3(0, rim_height, 0)
	_body.add_child(rim_col)

	# Bracket from rim to board
	var bracket := BoxMesh.new()
	bracket.size = Vector3(0.12, 0.03, rim_to_board + 0.02)
	WorldUtil.add_mesh(_body, bracket, orange, Vector3(0, rim_height, -(rim_outer + rim_to_board * 0.5)))

	# Scoring sensors. Kept narrower than the rim so a ball sitting on or
	# falling outside the rim cannot touch both.
	var top := _make_sensor("TopSensor", rim_height, rim_radius * 0.6)
	var bottom := _make_sensor("BottomSensor", rim_height - 0.3, rim_radius * 0.6)
	top.body_entered.connect(_on_top_entered)
	bottom.body_entered.connect(_on_bottom_entered)


func _make_sensor(sensor_name: String, y: float, radius: float) -> Area3D:
	var area := Area3D.new()
	area.name = sensor_name
	area.collision_layer = WorldUtil.LAYER_HOOP_SENSORS
	area.collision_mask = WorldUtil.LAYER_BALLS
	area.monitorable = false
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.06
	cs.shape = shape
	area.add_child(cs)
	area.position = Vector3(0, y, 0)
	_body.add_child(area)
	return area


func _on_top_entered(body: Node3D) -> void:
	var ball := body as RigidBody3D
	if ball == null:
		return
	_detector.on_top_entered(ball.get_instance_id(), _now(), ball.linear_velocity.y, WorldUtil.is_held(ball))


func _on_bottom_entered(body: Node3D) -> void:
	var ball := body as RigidBody3D
	if ball == null:
		return
	if _detector.on_bottom_entered(ball.get_instance_id(), _now(), ball.linear_velocity.y, WorldUtil.is_held(ball)):
		basket_scored.emit()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
