class_name ControlsPanel
extends Node3D
## A panel listing the controller layout, with a BACK button.
## The pause menu (core/ui/pause_menu.gd) and the start screen (menu_screens.gd) show it from their
## CONTROLS buttons; any other menu can reuse it the same way: add it as a child, call
## set_open(true), listen for back_pressed.
## Keep CONTROLS in step with player/player_rig.gd and core/grab/go_go_hand.gd.

signal back_pressed()

const CONTROLS := [
	["GRIP", "Grab a ball, let go to throw"],
	["TRIGGER + BALL", "Aim the shot, let go to shoot"],
	["TRIGGER", "Aim a teleport, let go to move"],
	["STICK WHILE AIMING", "Pick the way you face"],
	["STICK LEFT / RIGHT", "Snap turn"],
	["A / X", "Back to the shooting spot"],
	["B / Y", "Pause"],
	["LEFT MENU", "Comfort settings"],
]
const FOOTER := "Smooth movement: lean to move, A / X re-centres"

@export var text_pixel_size := 0.0022
@export var panel_size := Vector2(1.6, 1.1)

var _back: WorldButton


func _ready() -> void:
	WorldUtil.add_panel(self, panel_size, Vector3(0, 0, -0.02), 0.012)

	var top := panel_size.y * 0.5
	_add_label("CONTROLS", 80, Vector3(0, top - 0.11, 0), HORIZONTAL_ALIGNMENT_CENTER, WorldUtil.COLOR_TEXT, 700, 4)
	WorldUtil.add_divider(self, 0.36, Vector3(0, top - 0.19, 0))

	var inputs := PackedStringArray()
	var actions := PackedStringArray()
	for row in CONTROLS:
		inputs.append(row[0])
		actions.append(row[1])
	# Two columns with the same font size and line count, so the rows line up.
	var rows_y := 0.02
	_add_label("\n".join(inputs), 22, Vector3(-0.08, rows_y, 0), HORIZONTAL_ALIGNMENT_RIGHT, WorldUtil.COLOR_CYAN, 700, 2)
	_add_label("\n".join(actions), 22, Vector3(0.0, rows_y, 0), HORIZONTAL_ALIGNMENT_LEFT, WorldUtil.COLOR_TEXT, 500, 0)
	WorldUtil.add_divider(self, 0.56, Vector3(-0.04, rows_y, 0), WorldUtil.COLOR_CYAN, true)
	_add_label(FOOTER, 18, Vector3(0, -top + 0.21, 0), HORIZONTAL_ALIGNMENT_CENTER, WorldUtil.COLOR_TEXT_DIM, 500, 0)

	_back = WorldButton.new()
	_back.size = Vector2(0.45, 0.11)
	_back.text_pixel_size = text_pixel_size
	_back.position = Vector3(0, -top + 0.1, 0)
	add_child(_back)
	_back.text = "BACK"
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


func _add_label(text: String, font_size: int, pos: Vector3, align: HorizontalAlignment, color: Color, weight: int, tracking: int) -> Label3D:
	var l := WorldUtil.make_label(text, font_size, color, weight, tracking)
	l.pixel_size = text_pixel_size
	l.horizontal_alignment = align
	l.line_spacing = 8.0
	l.position = pos
	add_child(l)
	return l
