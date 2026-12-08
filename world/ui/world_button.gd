class_name WorldButton
extends Area3D
## A 3D button the LaserPointer can hover and press (or a mouse ray in the sandbox).

signal pressed()

@export var text: String = "BUTTON":
	set = set_text
@export var size: Vector2 = Vector2(0.55, 0.15)

var enabled: bool = true:
	set = set_enabled

var _label: Label3D
var _material: StandardMaterial3D
var _hovered := false

const COLOR_IDLE := Color(0.18, 0.32, 0.85)
const COLOR_HOVER := Color(0.35, 0.65, 1.0)


func _ready() -> void:
	collision_mask = 0
	monitoring = false
	_material = WorldUtil.flat(COLOR_IDLE, true)
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, 0.03)
	WorldUtil.add_mesh(self, box, _material)
	WorldUtil.add_box_collider(self, box.size)
	_label = WorldUtil.make_label(text, 48)
	_label.position = Vector3(0, 0, 0.02)
	add_child(_label)
	set_enabled(enabled)


func set_text(value: String) -> void:
	text = value
	if _label:
		_label.text = value


func set_enabled(value: bool) -> void:
	enabled = value
	# Hidden buttons must not catch rays, so drop off the UI layer.
	collision_layer = WorldUtil.LAYER_UI if value else 0
	if not value:
		set_hovered(false)


func set_hovered(value: bool) -> void:
	_hovered = value
	if _material:
		_material.albedo_color = COLOR_HOVER if value else COLOR_IDLE


func press() -> void:
	if enabled:
		pressed.emit()
