class_name PauseMenu
extends Node3D
## Pause menu (PRD A5): RESUME and RESTART. Opens in front of the player with B / Y.
## Joins Will's "world_menus" group, so his laser pointer clicks it and Abdul's rig pauses movement.
## Built with Will's WorldButton, in the same style as his menus.

signal resume_pressed
signal restart_pressed

@export var distance := 1.3
@export var drop := 0.15
@export var text_pixel_size := 0.0022

var _buttons: Array[WorldButton] = []


func _ready() -> void:
	add_to_group(&"world_menus")
	top_level = true
	var panel := QuadMesh.new()
	panel.size = Vector2(0.9, 0.62)
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.06, 0.05, 0.18), true), Vector3(0, 0, -0.02))
	var title := WorldUtil.make_label("PAUSED", 80, Color(1.0, 0.6, 0.2))
	title.pixel_size = text_pixel_size
	title.position = Vector3(0, 0.2, 0)
	add_child(title)
	_add_button("RESUME", Vector3(0, 0.02, 0), resume_pressed.emit)
	_add_button("RESTART", Vector3(0, -0.17, 0), restart_pressed.emit)
	close()


func open_facing(head: Vector3, forward: Vector3) -> void:
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), head + forward * distance + Vector3.DOWN * drop)
	visible = true
	for button in _buttons:
		button.enabled = true


func close() -> void:
	visible = false
	for button in _buttons:
		button.enabled = false


func is_open() -> bool:
	return visible


func button(index: int) -> WorldButton:
	return _buttons[index]


func _add_button(text: String, pos: Vector3, handler: Callable) -> void:
	var b := WorldButton.new()
	b.size = Vector2(0.6, 0.14)
	b.position = pos
	add_child(b)
	b.text = text
	for child in b.get_children():
		if child is Label3D:
			(child as Label3D).pixel_size = text_pixel_size
	b.pressed.connect(handler)
	_buttons.append(b)
