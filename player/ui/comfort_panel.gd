class_name ComfortPanel
extends Node3D
## Comfort settings (PRD D5): movement mode, snap-turn angle and vignette.
## Opens in front of the player with the left Menu button. It joins Will's "world_menus" group, so his
## laser pointer appears and clicks its buttons, and teleport stays off while it is open.
## Built in code with Will's WorldButton, matching the look of world/ui/menu_screens.gd.

@export var distance := 1.2   ## metres in front of the head
@export var drop := 0.2       ## metres below eye height
## Text scale. WorldButton's default text is sized for short words like "START" on a panel 1.8 m away;
## this panel is closer and its labels are longer, so they are drawn smaller.
@export var text_pixel_size := 0.0019

var rig: PlayerRig

var _title: Label3D
var _move_button: WorldButton
var _turn_button: WorldButton
var _vignette_button: WorldButton
var _close_button: WorldButton


func _ready() -> void:
	add_to_group(&"world_menus")
	top_level = true
	var panel := QuadMesh.new()
	panel.size = Vector2(1.0, 0.95)
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.06, 0.05, 0.18), true), Vector3(0, 0, -0.02))
	_title = WorldUtil.make_label("COMFORT", 80, Color(1.0, 0.6, 0.2))
	_title.pixel_size = text_pixel_size
	_title.position = Vector3(0, 0.36, 0)
	add_child(_title)
	_move_button = _add_button(Vector3(0, 0.16, 0), _on_move_pressed)
	_turn_button = _add_button(Vector3(0, -0.02, 0), _on_turn_pressed)
	_vignette_button = _add_button(Vector3(0, -0.2, 0), _on_vignette_pressed)
	_close_button = _add_button(Vector3(0, -0.38, 0), close)
	_close_button.text = "CLOSE"
	close()


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if rig != null:
		var head := rig.head_position()
		var forward := rig.head_forward_flat()
		var pos := head + forward * distance + Vector3.DOWN * drop
		# -Z points away from the player, so the panel's front (+Z) faces them.
		global_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), pos)
		rig.cancel_aim()
	refresh()
	visible = true
	for button in _buttons():
		button.enabled = true


func close() -> void:
	visible = false
	for button in _buttons():
		button.enabled = false  # hidden buttons must not catch laser rays


func refresh() -> void:
	if rig == null:
		return
	var s := rig.settings
	_move_button.text = "MOVE: " + ("SMOOTH" if s.movement == ComfortSettings.Movement.SMOOTH else "TELEPORT")
	_turn_button.text = "TURN: %d°" % roundi(s.snap_turn_degrees)
	_vignette_button.text = "VIGNETTE: " + ("ON" if s.vignette else "OFF")


func button_texts() -> PackedStringArray:
	return PackedStringArray([_move_button.text, _turn_button.text, _vignette_button.text])


func _on_move_pressed() -> void:
	var smooth := rig.settings.movement == ComfortSettings.Movement.SMOOTH
	rig.set_movement_mode(ComfortSettings.Movement.TELEPORT if smooth else ComfortSettings.Movement.SMOOTH)
	refresh()


func _on_turn_pressed() -> void:
	rig.settings.next_turn_step()
	refresh()


func _on_vignette_pressed() -> void:
	rig.settings.vignette = not rig.settings.vignette
	refresh()


func _add_button(pos: Vector3, handler: Callable) -> WorldButton:
	var button := WorldButton.new()
	button.size = Vector2(0.7, 0.14)
	button.position = pos
	add_child(button)
	for child in button.get_children():
		if child is Label3D:
			(child as Label3D).pixel_size = text_pixel_size
	button.pressed.connect(handler)
	return button


func _buttons() -> Array[WorldButton]:
	return [_move_button, _turn_button, _vignette_button, _close_button]
