class_name LaserPointer
extends RayCast3D
## Menu laser pointer. Add laser_pointer.tscn as a child of an XRController3D.
## Shows a beam only while a menu is open (so it never fights teleport for the trigger),
## highlights WorldButtons and presses them with the trigger. The beam turns orange over a button,
## a dot marks where it hits, and the controller gives a tiny buzz when you move onto a button.
## The beam follows the controller's AIM pose (straight out of the front of the controller) from
## Abdul's rig, not the grip pose the hand nodes use, whose forward axis tilts steeply upward.

const BEAM_SHADER := preload("res://world/ui/laser_beam.gdshader")

@export var press_action: StringName = &"trigger_click"  ## must match the OpenXR action map
@export var length: float = 6.0
@export var always_on: bool = false

var _beam: MeshInstance3D
var _beam_material: ShaderMaterial
var _dot: MeshInstance3D
var _dot_material: StandardMaterial3D
var _target: WorldButton
var _controller: XRController3D
var _aim: XRController3D  ## the rig's aim-pose node for this hand, once found
var _hover_sound: AudioStreamPlayer3D


func _ready() -> void:
	target_position = Vector3(0, 0, -length)
	collide_with_areas = true
	collide_with_bodies = false
	collision_mask = WorldUtil.LAYER_UI

	# Thin tapered cylinder along -Z, 1 m long, scaled to the hit distance each frame.
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.0025
	cylinder.bottom_radius = 0.0012
	cylinder.height = 1.0
	cylinder.radial_segments = 6
	cylinder.rings = 1
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	_beam_material = ShaderMaterial.new()
	_beam_material.shader = BEAM_SHADER
	_beam = WorldUtil.add_mesh(self, cylinder, _beam_material)
	_beam.rotation_degrees = Vector3(90, 0, 0)  # cylinder top (UV.y = 0) points +Z, back at the controller

	var sphere := SphereMesh.new()
	sphere.radius = 0.008
	sphere.height = 0.016
	sphere.radial_segments = 8
	sphere.rings = 4
	_dot_material = WorldUtil.glow(WorldUtil.COLOR_CYAN, 1.4)
	_dot = WorldUtil.add_mesh(self, sphere, _dot_material)
	_dot.top_level = true

	_hover_sound = AudioStreamPlayer3D.new()
	_hover_sound.stream = Synth.hover()
	_hover_sound.volume_db = -8.0
	add_child(_hover_sound)

	_controller = get_parent() as XRController3D
	if _controller:
		_controller.button_pressed.connect(_on_controller_button)


func _physics_process(_delta: float) -> void:
	_follow_aim_pose()
	var active := always_on or _menu_open()
	enabled = active
	_beam.visible = active
	if not active:
		_dot.visible = false
		_set_target(null)
		return
	var hit_distance := length
	var hit: WorldButton = null
	if is_colliding():
		hit = get_collider() as WorldButton
		hit_distance = global_position.distance_to(get_collision_point())
	_set_target(hit)
	# The cylinder is rotated so its height runs along -Z; scale.y stretches it along the beam.
	_beam.scale = Vector3(1, hit_distance, 1)
	_beam.position = Vector3(0, 0, -hit_distance * 0.5)
	_dot.visible = hit != null
	if hit:
		_dot.global_position = get_collision_point()


## Point along the aim pose. The parent XRController3D still delivers the trigger presses.
func _follow_aim_pose() -> void:
	if _controller == null:
		return
	if _aim == null or not is_instance_valid(_aim):
		var rig := get_tree().get_first_node_in_group(&"player_rig")
		if rig and rig.has_method(&"aim_node"):
			_aim = rig.call(&"aim_node", _controller) as XRController3D
	if _aim and _aim.get_has_tracking_data():
		top_level = true
		global_transform = _aim.global_transform
		force_raycast_update()


func _on_controller_button(action_name: String) -> void:
	if action_name == press_action and _target:
		_target.press()


func _set_target(button: WorldButton) -> void:
	if button == _target:
		return
	if _target and is_instance_valid(_target):
		_target.set_hovered(false)
	_target = button
	var colour := WorldUtil.COLOR_ORANGE if _target else WorldUtil.COLOR_CYAN
	_beam_material.set_shader_parameter(&"color", colour)
	_dot_material.albedo_color = Color(colour.r * 1.4, colour.g * 1.4, colour.b * 1.4)
	if _target:
		_target.set_hovered(true)
		if _hover_sound.is_inside_tree():
			_hover_sound.play()
		if _controller:
			_controller.trigger_haptic_pulse(&"haptic", 0.0, 0.25, 0.02, 0.0)


func _menu_open() -> bool:
	for menu in get_tree().get_nodes_in_group(&"world_menus"):
		if (menu as Node3D).is_visible_in_tree():
			return true
	return false
