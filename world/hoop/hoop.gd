class_name Hoop
extends Node3D
## Hoop with pole, backboard and rim.
## Emits basket_scored() when a free ball's centre passes down through the rim
## (checked every physics step by BasketDetector; see basket_detector.gd).
## Built in code: glass backboard with a lit frame, metal rim, net and pole. Cheap on Quest and easy
## to tune from the inspector. Scoring plays a net swish, a rim flash and a floating "+1". The node's origin sits on the floor under the rim,
## and the backboard is on the -Z side (the player shoots toward -Z).

signal basket_scored()

const NET_SHADER := preload("res://world/hoop/net.gdshader")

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
@export var ball_group: StringName = &"balls"

var motion: Motion = Motion.NONE

var _detector := BasketDetector.new()
var _body: AnimatableBody3D
var _motion_time := 0.0
var _prune_counter := 0
var _rim_material: StandardMaterial3D
var _net_pivot: Node3D


func _ready() -> void:
	_detector.radius = rim_radius
	_build()
	basket_scored.connect(_play_score_effects)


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
	if _body == null:
		return
	if motion == Motion.SLIDE:
		# Sine slide: peak speed = amplitude * omega = slide_speed.
		_motion_time += delta
		var amp := slide_travel * 0.5
		var omega := slide_speed / maxf(amp, 0.001)
		_body.position.x = amp * sin(_motion_time * omega)
	_check_baskets()


func _check_baskets() -> void:
	var rim_centre := Vector3(0, rim_height, 0)
	var ids: Array = []
	for node in get_tree().get_nodes_in_group(ball_group):
		var ball := node as Node3D
		if ball == null:
			continue
		var id := ball.get_instance_id()
		ids.append(id)
		# In the hoop body's space, so a sliding hoop is handled too.
		var local := _body.to_local(ball.global_position) - rim_centre
		if _detector.update(id, local, WorldUtil.is_held(ball)):
			basket_scored.emit()
	_prune_counter += 1
	if _prune_counter >= 300:
		_prune_counter = 0
		_detector.keep_only(ids)


func _build() -> void:
	# Everything that moves with the hoop lives under one AnimatableBody3D,
	# so rim and board collisions push balls correctly when the hoop slides.
	_body = AnimatableBody3D.new()
	_body.name = "HoopBody"
	_body.sync_to_physics = false  # moved directly each physics frame (see ChallengeController's rocks)
	_body.collision_layer = WorldUtil.LAYER_WORLD
	_body.collision_mask = 0
	add_child(_body)

	var steel := WorldUtil.metal(Color(0.12, 0.13, 0.18), 0.7, 0.4)
	var frame_glow := WorldUtil.glow(WorldUtil.COLOR_CYAN, 1.2)
	var target_glow := WorldUtil.glow(WorldUtil.COLOR_ORANGE, 1.3)
	_rim_material = WorldUtil.metal(Color(1.0, 0.42, 0.1), 0.55, 0.3)
	_rim_material.emission_enabled = true
	_rim_material.emission = Color(1.0, 0.5, 0.15)
	_rim_material.emission_energy_multiplier = 0.0

	var rim_outer := rim_radius + rim_thickness * 2.0
	var board_depth := 0.05
	var board_z := -(rim_outer + rim_to_board + board_depth * 0.5)
	var board_y := rim_height - 0.15 + backboard_size.y * 0.5
	var front_z := board_z + board_depth * 0.5

	# Glass backboard with a lit frame
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.6, 0.82, 1.0, 0.16)
	glass.metallic = 0.6
	glass.roughness = 0.05
	var board_size := Vector3(backboard_size.x, backboard_size.y, board_depth)
	WorldUtil.add_box(_body, board_size, glass, Vector3(0, board_y, board_z))
	WorldUtil.add_box_collider(_body, board_size, Vector3(0, board_y, board_z))
	var fw := 0.035
	var hx := backboard_size.x * 0.5
	var hy := backboard_size.y * 0.5
	for side in [-1.0, 1.0]:
		WorldUtil.add_box(_body, Vector3(backboard_size.x + fw, fw, board_depth + 0.01), frame_glow, Vector3(0, board_y + side * hy, board_z))
		WorldUtil.add_box(_body, Vector3(fw, backboard_size.y + fw, board_depth + 0.01), frame_glow, Vector3(side * hx, board_y, board_z))

	# Target square outline on the front of the glass
	var sq := Vector2(0.59, 0.45)
	var sq_y := rim_height + 0.2
	var tw := 0.03
	var tz := front_z + 0.006
	for side in [-1.0, 1.0]:
		WorldUtil.add_box(_body, Vector3(sq.x + tw, tw, 0.01), target_glow, Vector3(0, sq_y + side * sq.y * 0.5, tz))
		WorldUtil.add_box(_body, Vector3(tw, sq.y + tw, 0.01), target_glow, Vector3(side * sq.x * 0.5, sq_y, tz))

	# Pole, arm and base, with a light strip up the front of the pole
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.09
	pole.height = board_y
	pole.radial_segments = 16
	var pole_z := board_z - 0.3
	WorldUtil.add_mesh(_body, pole, steel, Vector3(0, board_y * 0.5, pole_z))
	WorldUtil.add_box_collider(_body, Vector3(0.16, board_y, 0.16), Vector3(0, board_y * 0.5, pole_z))
	WorldUtil.add_box(_body, Vector3(0.012, board_y * 0.8, 0.012), frame_glow, Vector3(0, board_y * 0.45, pole_z + 0.088))
	WorldUtil.add_box(_body, Vector3(0.7, 0.14, 0.9), steel, Vector3(0, 0.07, pole_z - 0.05))
	WorldUtil.add_box(_body, Vector3(0.12, 0.12, 0.3), steel, Vector3(0, board_y, board_z - 0.15))

	# Rim: smooth torus to look at, low-poly torus for collision
	var rim := TorusMesh.new()
	rim.inner_radius = rim_radius
	rim.outer_radius = rim_outer
	WorldUtil.add_mesh(_body, rim, _rim_material, Vector3(0, rim_height, 0))
	var rim_col_mesh := TorusMesh.new()
	rim_col_mesh.inner_radius = rim_radius
	rim_col_mesh.outer_radius = rim_outer
	rim_col_mesh.rings = 24
	rim_col_mesh.ring_segments = 6
	var rim_col := CollisionShape3D.new()
	rim_col.shape = rim_col_mesh.create_trimesh_shape()
	rim_col.position = Vector3(0, rim_height, 0)
	_body.add_child(rim_col)
	WorldUtil.add_box(_body, Vector3(0.12, 0.03, rim_to_board + 0.02), _rim_material, Vector3(0, rim_height, -(rim_outer + rim_to_board * 0.5)))

	# Net (no collision; it only swishes). Hung from a pivot at the rim so it stretches downward.
	_net_pivot = Node3D.new()
	_net_pivot.position = Vector3(0, rim_height, 0)
	_body.add_child(_net_pivot)
	var net := CylinderMesh.new()
	net.top_radius = rim_radius + rim_thickness
	net.bottom_radius = rim_radius * 0.62
	net.height = 0.42
	net.radial_segments = 20
	net.rings = 3
	net.cap_top = false
	net.cap_bottom = false
	var net_material := ShaderMaterial.new()
	net_material.shader = NET_SHADER
	WorldUtil.add_mesh(_net_pivot, net, net_material, Vector3(0, -0.21, 0))


## Score feedback: the net swishes, the rim flashes and a "+1" floats up.
func _play_score_effects() -> void:
	if not is_inside_tree():
		return
	var swish := create_tween()
	swish.tween_property(_net_pivot, ^"scale", Vector3(0.88, 1.2, 0.88), 0.1).set_trans(Tween.TRANS_SINE)
	swish.tween_property(_net_pivot, ^"scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var flash := create_tween()
	flash.tween_property(_rim_material, ^"emission_energy_multiplier", 0.0, 0.6).from(3.0)

	var popup := WorldUtil.make_label("+1", 90, WorldUtil.COLOR_ORANGE, 800, 0)
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	popup.position = Vector3(0, rim_height + 0.2, 0.25)  # stays below the scoreboard
	_body.add_child(popup)
	var rise := popup.create_tween().set_parallel()
	rise.tween_property(popup, ^"position:y", rim_height + 0.6, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rise.tween_property(popup, ^"modulate:a", 0.0, 0.6).set_delay(0.3)
	rise.tween_property(popup, ^"outline_modulate:a", 0.0, 0.6).set_delay(0.3)
	rise.chain().tween_callback(popup.queue_free)
