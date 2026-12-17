class_name Basketball
extends RigidBody3D
## A basketball (PRD B4), following the README ball contract: grab(hand), release(velocity), respawn().
## Rests frozen in its rack slot until grabbed. While held it is a frozen (kinematic) body that the hand
## moves every frame. After a throw it returns to its slot by itself when it:
##   - has been nearly still for `still_seconds` (it rolled to a stop somewhere),
##   - has been loose for `loose_seconds` (it is bouncing around in a corner), or
##   - falls below `fall_limit_y` or leaves the court area.
## Will's hoop and ChallengeController and Abdul's PlayerRig all read is_held().

const HIGHLIGHT := Color(0.3, 1.0, 0.4)

@export var still_seconds := 4.0
@export var loose_seconds := 8.0
@export var still_speed := 0.15
@export var fall_limit_y := -2.0
## Balls farther than this (m, horizontally) from the court centre are returned.
@export var court_half_extents := Vector2(7.0, 9.0)

## The hand holding this ball, or null.
var held_by: Node = null
## Where the ball returns to (its rack slot).
var home := Transform3D.IDENTITY

var _loose_time := 0.0
var _still_time := 0.0
var _highlighters := {}
var _material: StandardMaterial3D


func _ready() -> void:
	add_to_group(&"balls")
	collision_layer = WorldUtil.LAYER_BALLS
	collision_mask = WorldUtil.LAYER_WORLD | WorldUtil.LAYER_BALLS
	continuous_cd = true
	mass = 0.6
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0  # no air drag: it made long shots fall short in Assignment 3
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.3
	# Frozen balls (in the rack or in a hand) are STATIC, not kinematic. Jolt moves a kinematic body by
	# sweeping it to its new position on the next step, so a held ball sent back to the rack (at the
	# buzzer, say) smacked any ball in its path at about 40 m/s. A static body just teleports.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	var bounce := PhysicsMaterial.new()
	bounce.bounce = 0.6
	bounce.friction = 0.8
	physics_material_override = bounce
	_build()
	if home == Transform3D.IDENTITY:
		home = global_transform
	_rest()


func is_held() -> bool:
	return held_by != null


## True while the ball sits frozen in its slot.
func is_resting() -> bool:
	return freeze and held_by == null


func grab(hand: Node) -> void:
	held_by = hand
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_loose_time = 0.0
	_still_time = 0.0


func release(velocity: Vector3) -> void:
	held_by = null
	# The held ball is frozen (kinematic) and moved by setting its position. Jolt treats that as a move
	# to make on the next physics step, and unfreezing before that step (Quest renders at 72-90 Hz,
	# physics runs at 60) would drop it and launch the ball from where it was a moment ago. So unfreeze
	# first, then place the now-dynamic body exactly at the release point.
	var release_at := global_transform
	freeze = false
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, release_at)
	global_transform = release_at
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	_loose_time = 0.0
	_still_time = 0.0


## Back to the rack slot, frozen, not held.
func respawn() -> void:
	held_by = null
	_highlighters.clear()
	_refresh_highlight()
	global_transform = home
	_rest()


## Called by the Go-Go hand while its virtual hand is on this ball.
func set_highlighted(on: bool, source: Object) -> void:
	if on:
		_highlighters[source.get_instance_id()] = true
	else:
		_highlighters.erase(source.get_instance_id())
	_refresh_highlight()


func is_highlighted() -> bool:
	return not _highlighters.is_empty()


func _physics_process(delta: float) -> void:
	if freeze:
		return
	_loose_time += delta
	_still_time = _still_time + delta if linear_velocity.length() < still_speed else 0.0
	var p := global_position
	var out_of_court := absf(p.x) > court_half_extents.x or absf(p.z) > court_half_extents.y
	if p.y < fall_limit_y or out_of_court or _still_time >= still_seconds or _loose_time >= loose_seconds:
		respawn()


func _rest() -> void:
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_loose_time = 0.0
	_still_time = 0.0


func _build() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	sphere.radial_segments = 20
	sphere.rings = 10
	_material = WorldUtil.flat(Color(0.93, 0.45, 0.1))
	_material.emission_enabled = true
	_material.emission = Color.BLACK
	WorldUtil.add_mesh(self, sphere, _material)
	# Two dark seams so spin and orientation are visible.
	var seam_material := WorldUtil.flat(Color(0.08, 0.05, 0.03))
	for rotation_x in [0.0, 90.0]:
		var seam := TorusMesh.new()
		seam.inner_radius = 0.1195
		seam.outer_radius = 0.1235
		seam.rings = 24
		seam.ring_segments = 4
		var seam_instance := WorldUtil.add_mesh(self, seam, seam_material)
		seam_instance.rotation_degrees = Vector3(rotation_x, 0, 0)


func _refresh_highlight() -> void:
	if _material != null:
		_material.emission = HIGHLIGHT * 0.6 if is_highlighted() else Color.BLACK
