class_name PauseMenu
extends Node3D
## Pause menu (PRD A5): RESUME, RESTART and CONTROLS. Opens in front of the player with B / Y.
## CONTROLS swaps the panel for Will's ControlsPanel (world/ui/controls_panel.gd); its BACK returns here.
## Joins Will's "world_menus" group, so his laser pointer clicks it and Abdul's rig pauses movement.
## Built with Will's WorldButton, in the same style as his menus.

signal resume_pressed
signal restart_pressed

@export var distance := 1.3
@export var drop := 0.15
@export var text_pixel_size := 0.0022

var _buttons: Array[WorldButton] = []
var _main_view: Array[Node3D] = []  # everything except the controls panel
var _controls: ControlsPanel


func _ready() -> void:
	add_to_group(&"world_menus")
	top_level = true
	var panel := QuadMesh.new()
	panel.size = Vector2(0.9, 0.82)
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.06, 0.05, 0.18), true), Vector3(0, -0.08, -0.02))
	var title := WorldUtil.make_label("PAUSED", 80, Color(1.0, 0.6, 0.2))
	title.pixel_size = text_pixel_size
	title.position = Vector3(0, 0.2, 0)
	add_child(title)
	_add_button("RESUME", Vector3(0, 0.02, 0), resume_pressed.emit)
	_add_button("RESTART", Vector3(0, -0.17, 0), restart_pressed.emit)
	_add_button("CONTROLS", Vector3(0, -0.36, 0), show_controls.bind(true))
	for child in get_children():
		if child is Node3D:
			_main_view.append(child)
	_controls = ControlsPanel.new()
	_controls.text_pixel_size = text_pixel_size
	add_child(_controls)
	_controls.back_pressed.connect(show_controls.bind(false))
	close()


func open_facing(head: Vector3, forward: Vector3) -> void:
	global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), head + forward * distance + Vector3.DOWN * drop)
	visible = true
	show_controls(false)


func close() -> void:
	visible = false
	for button in _buttons:
		button.enabled = false
	_controls.set_open(false)


## Swap between the pause buttons and the controls list (the menu itself stays open).
func show_controls(on: bool) -> void:
	for node in _main_view:
		node.visible = not on
	for button in _buttons:
		button.enabled = not on
	_controls.set_open(on)


func controls_panel() -> ControlsPanel:
	return _controls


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
