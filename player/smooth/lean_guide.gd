class_name LeanGuide
extends Node3D
## Floor markings for smooth (lean) movement: a grey disc for the dead zone, a ring at full lean and a
## dot under the head that is green at rest, yellow while leaning and red at full lean.
## Shown only in smooth mode after the centre is calibrated.

const COLOR_IDLE := Color(0.3, 1.0, 0.5)
const COLOR_LEAN := Color(1.0, 0.85, 0.2)
const COLOR_MAX := Color(1.0, 0.3, 0.25)

var rig: PlayerRig

var _dot: MeshInstance3D
var _dot_material: StandardMaterial3D


func setup(owner_rig: PlayerRig) -> void:
	rig = owner_rig
	top_level = true
	var lean := rig.lean

	var dead_mesh := CylinderMesh.new()
	dead_mesh.top_radius = lean.dead_zone
	dead_mesh.bottom_radius = lean.dead_zone
	dead_mesh.height = 0.004
	dead_mesh.radial_segments = 24
	_add(dead_mesh, _unshaded(Color(0.7, 0.7, 0.7, 0.35)))

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = lean.max_lean - 0.012
	ring_mesh.outer_radius = lean.max_lean + 0.012
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 4
	_add(ring_mesh, _unshaded(Color(1, 1, 1, 0.6)))

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.025
	dot_mesh.height = 0.05
	dot_mesh.radial_segments = 12
	dot_mesh.rings = 6
	_dot_material = _unshaded(COLOR_IDLE)
	_dot = _add(dot_mesh, _dot_material)
	visible = false


func _process(_delta: float) -> void:
	if rig == null:
		return
	var lean := rig.lean
	visible = rig.settings.movement == ComfortSettings.Movement.SMOOTH and lean.is_calibrated
	if not visible:
		return
	var floor_y := rig.origin.global_position.y + 0.012
	var centre_world := rig.origin.global_transform * Vector3(lean.centre.x, 0.0, lean.centre.y)
	global_position = Vector3(centre_world.x, floor_y, centre_world.z)
	var head := rig.camera.global_position
	_dot.global_position = Vector3(head.x, floor_y + 0.005, head.z)
	var amount := lean.lean_vector(rig.camera.position).length()
	if amount <= lean.dead_zone:
		_dot_material.albedo_color = COLOR_IDLE
	elif amount < lean.max_lean:
		_dot_material.albedo_color = COLOR_LEAN
	else:
		_dot_material.albedo_color = COLOR_MAX


func dot_color() -> Color:
	return _dot_material.albedo_color


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _unshaded(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
