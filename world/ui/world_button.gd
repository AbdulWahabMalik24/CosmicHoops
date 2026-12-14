class_name WorldButton
extends Area3D
## A 3D button the LaserPointer can hover and press (or a mouse ray in the sandbox).
## Glass with a glowing edge; `primary` buttons are solid orange for the main action on a screen.
## Hovering grows it slightly and lights it up; pressing flashes it and plays a click.
## Keeps exactly one Label3D child, which menus may restyle (pixel_size).

signal pressed()

@export var text: String = "BUTTON":
	set = set_text
@export var size: Vector2 = Vector2(0.5, 0.12)
@export var primary: bool = false:
	set = set_primary
## Metres per font pixel for the label. Menus closer to the player may set it smaller.
@export var text_pixel_size: float = 0.0016

var enabled: bool = true:
	set = set_enabled

var _label: Label3D
var _material: ShaderMaterial
var _visual: MeshInstance3D
var _click: AudioStreamPlayer3D
var _hovered := false
var _tween: Tween


func _ready() -> void:
	collision_mask = 0
	monitoring = false
	_material = WorldUtil.panel_material(size, size.y * 0.5)
	_material.render_priority = -2
	var quad := QuadMesh.new()
	quad.size = size
	_visual = WorldUtil.add_mesh(self, quad, _material)
	WorldUtil.add_box_collider(self, Vector3(size.x, size.y, 0.03))
	_label = WorldUtil.make_label(text, 36, WorldUtil.COLOR_TEXT, 700, 3)
	_label.pixel_size = text_pixel_size
	_label.position = Vector3(0, 0, 0.012)
	add_child(_label)
	_click = AudioStreamPlayer3D.new()
	_click.stream = Synth.click()
	_click.volume_db = -4.0
	add_child(_click)
	set_enabled(enabled)
	_refresh()


func set_text(value: String) -> void:
	text = value
	if _label:
		_label.text = value


func set_primary(value: bool) -> void:
	primary = value
	_refresh()


func set_enabled(value: bool) -> void:
	enabled = value
	# Hidden buttons must not catch rays, so drop off the UI layer.
	collision_layer = WorldUtil.LAYER_UI if value else 0
	if not value:
		set_hovered(false)


func set_hovered(value: bool) -> void:
	if value == _hovered:
		return
	_hovered = value
	_refresh()
	if _visual == null:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var s := 1.05 if value else 1.0
	_tween.tween_property(self, ^"scale", Vector3(s, s, 1.0), 0.08).set_trans(Tween.TRANS_SINE)


func is_hovered() -> bool:
	return _hovered


func press() -> void:
	if not enabled:
		return
	if _click and _click.is_inside_tree():
		_click.play()
	if _material:
		var flash := create_tween()
		flash.tween_method(_set_highlight, 1.0, 0.35 if _hovered else 0.0, 0.25)
	pressed.emit()


func _set_highlight(value: float) -> void:
	_material.set_shader_parameter(&"highlight", value)


func _refresh() -> void:
	if _material == null:
		return
	var fill_top: Color
	var fill_bottom: Color
	var border: Color
	var text_color := WorldUtil.COLOR_TEXT
	if primary:
		var o := WorldUtil.COLOR_ORANGE
		fill_top = Color(o.r, o.g * 1.08, o.b, 0.97) if _hovered else Color(o.r * 0.92, o.g * 0.9, o.b * 0.9, 0.93)
		fill_bottom = Color(o.r * 0.82, o.g * 0.68, o.b * 0.6, 0.97) if _hovered else Color(o.r * 0.7, o.g * 0.58, o.b * 0.5, 0.93)
		border = Color(1.0, 0.85, 0.65, 0.9 if _hovered else 0.5)
		text_color = WorldUtil.COLOR_NAVY
	else:
		var c := WorldUtil.COLOR_CYAN
		fill_top = Color(c.r * 0.35, c.g * 0.4, c.b * 0.5, 0.92) if _hovered else Color(0.1, 0.13, 0.24, 0.85)
		fill_bottom = Color(c.r * 0.2, c.g * 0.25, c.b * 0.35, 0.92) if _hovered else Color(0.05, 0.07, 0.14, 0.85)
		border = Color(c.r, c.g, c.b, 1.0 if _hovered else 0.6)
	_material.set_shader_parameter(&"fill_top", fill_top)
	_material.set_shader_parameter(&"fill_bottom", fill_bottom)
	_material.set_shader_parameter(&"border_color", border)
	_material.set_shader_parameter(&"highlight", 0.35 if _hovered else 0.0)
	if _label:
		_label.modulate = text_color
		# A dark outline on dark text would look muddy; drop it on primary buttons.
		_label.outline_modulate.a = 0.0 if primary else 0.55
