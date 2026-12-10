class_name ControlsPanel
extends Node3D
## A panel listing the controller layout, with a BACK button.
## The pause menu (core/ui/pause_menu.gd) shows it from its CONTROLS button; any other menu can
## reuse it the same way: add it as a child, call set_open(true), listen for back_pressed.
## Keep CONTROLS in step with player/player_rig.gd and core/grab/go_go_hand.gd.

signal back_pressed()

const CONTROLS := [
	["GRIP", "Grab a ball, let go to throw"],
	["TRIGGER + ball", "Aim the shot, let go to shoot"],
	["TRIGGER", "Aim a teleport, let go to move"],
	["STICK while aiming", "Pick the way you face"],
	["STICK left / right", "Snap turn"],
	["A / X", "Back to the shooting spot"],
	["B / Y", "Pause"],
	["LEFT MENU", "Comfort settings"],
]
const FOOTER := "Smooth movement: lean to move, A / X re-centres"

@export var text_pixel_size := 0.0022
@export var panel_size := Vector2(1.6, 0.95)

var _back: WorldButton


func _ready() -> void:
	var panel := QuadMesh.new()
	panel.size = panel_size
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.06, 0.05, 0.18), true), Vector3(0, 0, -0.02))

	var top := panel_size.y * 0.5
	_add_label("CONTROLS", 80, Vector3(0, top - 0.1, 0), HORIZONTAL_ALIGNMENT_CENTER, Color(1.0, 0.6, 0.2))

	var inputs := PackedStringArray()
	var actions := PackedStringArray()
	for row in CONTROLS:
		inputs.append(row[0])
		actions.append(row[1])
	# Two columns with the same font size and line count, so the rows line up.
	_add_label("\n".join(inputs), 22, Vector3(-0.1, 0.04, 0), HORIZONTAL_ALIGNMENT_RIGHT, Color(0.5, 0.85, 1.0))
	_add_label("\n".join(actions), 22, Vector3(-0.02, 0.04, 0), HORIZONTAL_ALIGNMENT_LEFT, Color.WHITE)
	_add_label(FOOTER, 18, Vector3(0, -top + 0.22, 0), HORIZONTAL_ALIGNMENT_CENTER, Color(0.7, 0.72, 0.85))

	_back = WorldButton.new()
	_back.size = Vector2(0.5, 0.13)
	_back.position = Vector3(0, -top + 0.1, 0)
	add_child(_back)
	_back.text = "BACK"
	for child in _back.get_children():
		if child is Label3D:
			(child as Label3D).pixel_size = text_pixel_size
	_back.pressed.connect(back_pressed.emit)
	set_open(false)


func set_open(open: bool) -> void:
	visible = open
	if _back:
		_back.enabled = open


func is_open() -> bool:
	return visible


func back_button() -> WorldButton:
	return _back


func _add_label(text: String, font_size: int, pos: Vector3, align: HorizontalAlignment, color: Color) -> Label3D:
	var l := WorldUtil.make_label(text, font_size, color)
	l.pixel_size = text_pixel_size
	l.horizontal_alignment = align
	l.position = pos
	add_child(l)
	return l
