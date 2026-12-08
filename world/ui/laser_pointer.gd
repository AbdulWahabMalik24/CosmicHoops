class_name LaserPointer
extends RayCast3D
## Menu laser pointer. Add laser_pointer.tscn as a child of an XRController3D.
## Shows a beam only while a menu is open (so it never fights teleport for the
## trigger), highlights WorldButtons and presses them with the trigger.

@export var press_action: StringName = &"trigger_click"  ## must match the OpenXR action map
@export var length: float = 6.0
@export var always_on: bool = false

var _beam: MeshInstance3D
var _target: WorldButton


func _ready() -> void:
	target_position = Vector3(0, 0, -length)
	collide_with_areas = true
	collide_with_bodies = false
	collision_mask = WorldUtil.LAYER_UI
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.004, 0.004, 1.0)
	_beam = WorldUtil.add_mesh(self, mesh, WorldUtil.flat(Color(0.4, 0.9, 1.0), true))
	var controller := get_parent() as XRController3D
	if controller:
		controller.button_pressed.connect(_on_controller_button)


func _physics_process(_delta: float) -> void:
	var active := always_on or _menu_open()
	enabled = active
	_beam.visible = active
	if not active:
		_set_target(null)
		return
	var hit_distance := length
	var hit: WorldButton = null
	if is_colliding():
		hit = get_collider() as WorldButton
		hit_distance = global_position.distance_to(get_collision_point())
	_set_target(hit)
	_beam.scale.z = hit_distance
	_beam.position.z = -hit_distance * 0.5


func _on_controller_button(action_name: String) -> void:
	if action_name == press_action and _target:
		_target.press()


func _set_target(button: WorldButton) -> void:
	if button == _target:
		return
	if _target and is_instance_valid(_target):
		_target.set_hovered(false)
	_target = button
	if _target:
		_target.set_hovered(true)


func _menu_open() -> bool:
	for menu in get_tree().get_nodes_in_group(&"world_menus"):
		if (menu as Node3D).is_visible_in_tree():
			return true
	return false
