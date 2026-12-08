class_name TeleportAim
extends Node3D
## The teleport arc and landing marker for one hand (PRD D2), ported from our Assignment 4 technique.
## compute() simulates a parabola from the hand's aim pose to the floor, works out whether the landing
## spot is allowed, and which way the player will face on arrival. PlayerRig decides when to teleport.

const COLOR_VALID := Color(0.2, 0.9, 1.0)
const COLOR_INVALID := Color(1.0, 0.3, 0.25)
const COLOR_ARROW := Color(1.0, 0.95, 0.3)

## Launch speed of the aiming arc (m/s). Higher = longer reach.
@export var arc_speed := 9.0
@export var arc_gravity := 9.8
@export var arc_steps := 50
@export var arc_step_time := 0.04
@export var floor_height := 0.0

var has_landing := false
var landing_valid := false
var landing_point := Vector3.ZERO
var facing := Vector3(0, 0, -1)
var arc_points := PackedVector3Array()

var _dots: MultiMeshInstance3D
var _dot_material: StandardMaterial3D
var _marker: Node3D
var _disc_material: StandardMaterial3D


func _ready() -> void:
	top_level = true  # everything here is placed in world space
	_build()
	hide_visuals()


## Recompute the arc from `aim` (an aim-pose transform; the arc leaves along its -Z).
## `travel_fallback` is used for facing when there is no landing; `is_valid` decides if a spot is allowed.
## `stick` rotates the arrival direction: up = face the way you travel, right = turn 90 deg right, ...
func compute(aim: Transform3D, head: Vector3, travel_fallback: Vector3, stick: Vector2, deadzone: float, is_valid: Callable) -> void:
	_simulate_arc(aim)
	landing_valid = has_landing and bool(is_valid.call(landing_point))
	var travel := travel_fallback
	if has_landing:
		var to_target := landing_point - head
		to_target.y = 0.0
		if to_target.length() > 0.05:
			travel = to_target.normalized()
	facing = travel.rotated(Vector3.UP, -atan2(stick.x, stick.y)) if stick.length() > deadzone else travel
	_update_visuals()


func hide_visuals() -> void:
	_dots.visible = false
	_marker.visible = false


func visuals_visible() -> bool:
	return _dots.visible or _marker.visible


func _simulate_arc(aim: Transform3D) -> void:
	arc_points.clear()
	has_landing = false
	var p := aim.origin
	var v := -aim.basis.z.normalized() * arc_speed
	var gravity := Vector3(0.0, -arc_gravity, 0.0)
	var dt := arc_step_time
	arc_points.append(p)
	for i in arc_steps:
		var next_p := p + v * dt + gravity * (0.5 * dt * dt)
		if p.y > floor_height and next_p.y <= floor_height:
			var t := (p.y - floor_height) / maxf(p.y - next_p.y, 0.0001)
			landing_point = p.lerp(next_p, t)
			landing_point.y = floor_height
			arc_points.append(landing_point)
			has_landing = true
			return
		arc_points.append(next_p)
		p = next_p
		v += gravity * dt


func _build() -> void:
	# Arc: a row of small dots (one MultiMesh, so one draw call).
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.02
	dot_mesh.height = 0.04
	dot_mesh.radial_segments = 6
	dot_mesh.rings = 3
	_dot_material = _unshaded(COLOR_VALID)
	dot_mesh.material = _dot_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dot_mesh
	multimesh.instance_count = arc_steps + 2
	multimesh.visible_instance_count = 0
	_dots = MultiMeshInstance3D.new()
	_dots.multimesh = multimesh
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dots)

	# Landing marker: a disc plus an arrow showing which way you will face.
	_marker = Node3D.new()
	add_child(_marker)
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.35
	disc_mesh.bottom_radius = 0.35
	disc_mesh.height = 0.01
	disc_mesh.radial_segments = 24
	_disc_material = _unshaded(Color(COLOR_VALID, 0.45))
	var disc := MeshInstance3D.new()
	disc.mesh = disc_mesh
	disc.material_override = _disc_material
	_marker.add_child(disc)
	var arrow_mesh := PrismMesh.new()
	arrow_mesh.size = Vector3(0.32, 0.5, 0.02)
	var arrow := MeshInstance3D.new()
	arrow.mesh = arrow_mesh
	arrow.material_override = _unshaded(COLOR_ARROW)
	arrow.rotation_degrees = Vector3(-90, 0, 0)  # lie flat; the tip points along the marker's -Z
	arrow.position = Vector3(0, 0.015, 0)
	_marker.add_child(arrow)


func _update_visuals() -> void:
	var colour := COLOR_VALID if landing_valid else COLOR_INVALID
	_dot_material.albedo_color = colour
	_disc_material.albedo_color = Color(colour, 0.45)
	var multimesh := _dots.multimesh
	var count := mini(arc_points.size(), multimesh.instance_count)
	for i in count:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, arc_points[i]))
	multimesh.visible_instance_count = count
	_dots.visible = true
	_marker.visible = has_landing
	if has_landing:
		_marker.global_position = landing_point + Vector3(0, 0.01, 0)
		_marker.global_rotation = Vector3(0, atan2(-facing.x, -facing.z), 0)


func _unshaded(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
