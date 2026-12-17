extends Node3D
## One floating glass panel that shows the start, round summary and final screens.
## Follows GameManager signals; buttons call GameManager.start_session(), next_round() and restart()
## and also emit signals (the sandbox and main.gd use those). The start screen has a CONTROLS button
## that swaps in the ControlsPanel. Screens ease in with a short scale-and-fade.

signal start_pressed()
signal next_pressed()
signal play_again_pressed()

enum Screen { NONE, START, SUMMARY, FINAL }

const PANEL_SIZE := Vector2(1.3, 0.92)
const TEXT_PIXEL := 0.0014  ## metres per font pixel; the panel sits about 1.8 m away

var _screen: Screen = Screen.NONE
var _round_config: Variant = null

var _eyebrow: Label3D
var _title: Label3D
var _body: Label3D
var _hero: Label3D
var _hero_caption: Label3D
var _badge: Node3D
var _badge_label: Label3D
var _badge_material: ShaderMaterial
var _button: WorldButton        ## the main action (START / NEXT ROUND / PLAY AGAIN)
var _controls_button: WorldButton
var _content: Node3D  ## everything on the normal screens (hidden while CONTROLS is shown)
var _controls: ControlsPanel
var _intro: Tween


func _ready() -> void:
	add_to_group(&"world_menus")
	_content = Node3D.new()
	add_child(_content)
	WorldUtil.add_panel(_content, PANEL_SIZE, Vector3(0, 0, -0.02), 0.012)

	_eyebrow = _text(WorldUtil.make_caption("", 30, WorldUtil.COLOR_ORANGE), Vector3(0, 0.35, 0))
	_title = _text(WorldUtil.make_label("", 100), Vector3(0, 0.25, 0))
	WorldUtil.add_divider(_content, 0.36, Vector3(0, 0.17, 0))
	_hero = _text(WorldUtil.make_label("", 180, WorldUtil.COLOR_ORANGE, 700, 0), Vector3(0, 0.07, 0))
	_hero_caption = _text(WorldUtil.make_caption("", 26), Vector3(0, -0.09, 0))
	_body = _text(WorldUtil.make_label("", 36, WorldUtil.COLOR_TEXT, 500, 0), Vector3(0, 0.04, 0))
	_body.width = 1.1 / TEXT_PIXEL
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.line_spacing = 6.0

	_badge = Node3D.new()
	_badge.position = Vector3(0, -0.1, 0)
	_content.add_child(_badge)
	var pill := QuadMesh.new()
	pill.size = Vector2(0.72, 0.075)
	_badge_material = WorldUtil.panel_material(pill.size, 0.0375)
	_badge_material.render_priority = -2
	WorldUtil.add_mesh(_badge, pill, _badge_material)
	_badge_label = WorldUtil.make_caption("", 28, WorldUtil.COLOR_TEXT)
	_badge_label.pixel_size = TEXT_PIXEL
	_badge_label.position = Vector3(0, 0, 0.01)
	_badge.add_child(_badge_label)

	_button = _make_button(true)
	_button.pressed.connect(_on_button_pressed)
	_controls_button = _make_button(false)
	_controls_button.text = "CONTROLS"
	_controls_button.pressed.connect(_show_controls.bind(true))

	_controls = ControlsPanel.new()
	_controls.text_pixel_size = 0.002
	add_child(_controls)
	_controls.back_pressed.connect(_show_controls.bind(false))

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_started", on_round_started)
	WorldUtil.try_connect(gm, &"round_ended", show_summary)
	WorldUtil.try_connect(gm, &"session_ended", show_final)
	show_start()


func on_round_started(config: Variant) -> void:
	_round_config = config
	hide_menu()


func show_start() -> void:
	_show(Screen.START, _session_text(), "COSMIC HOOPS", "START")
	_body.text = "Score as many baskets as you can.\nTrigger to grab, let go to throw. Hold the grip to aim."
	_body.position.y = 0.03
	_controls_button.visible = true
	_controls_button.enabled = true
	_button.position = Vector3(0.29, -0.33, 0)
	_controls_button.position = Vector3(-0.29, -0.33, 0)


func show_summary(round_score: int) -> void:
	var round_name := str(WorldUtil.config_field(_round_config, "name", "Round"))
	var alien := int(WorldUtil.config_field(_round_config, "alien_score", 0))
	_show(Screen.SUMMARY, _round_progress_text(), round_name.to_upper(), "NEXT ROUND")
	var text := "You scored %d" % round_score
	if alien > 0:
		text += "  ·  the alien scored %d" % alien
		if round_score > alien:
			_set_badge("You beat the alien", WorldUtil.COLOR_GREEN)
		elif round_score == alien:
			_set_badge("Tied with the alien", WorldUtil.COLOR_CYAN)
		else:
			_set_badge("The alien wins this one", WorldUtil.COLOR_RED)
	_body.text = text
	_body.position.y = 0.06


func show_final(total: int, best: int) -> void:
	_show(Screen.FINAL, "Session complete", "GAME OVER", "PLAY AGAIN")
	_hero.text = str(total)
	_hero.visible = true
	_hero_caption.text = "TOTAL SCORE"
	_hero_caption.visible = true
	var new_best := total > 0 and total >= best
	_body.text = ("New best!  " if new_best else "") + "Best: %d" % best
	_body.modulate = WorldUtil.COLOR_GREEN if new_best else WorldUtil.COLOR_TEXT_DIM
	_body.position.y = -0.17


func hide_menu() -> void:
	_screen = Screen.NONE
	visible = false
	_button.enabled = false
	_controls_button.enabled = false
	_controls.set_open(false)


## Resets every element, fills the shared ones, then plays the intro.
func _show(screen: Screen, eyebrow: String, title: String, button_text: String) -> void:
	_screen = screen
	_show_controls(false)
	_eyebrow.text = eyebrow.to_upper()
	_title.text = title
	_body.modulate = WorldUtil.COLOR_TEXT
	_hero.visible = false
	_hero_caption.visible = false
	_badge.visible = false
	_controls_button.visible = false
	_controls_button.enabled = false
	_button.text = button_text
	_button.position = Vector3(0, -0.33, 0)
	_button.enabled = true
	visible = true
	_play_intro()


func _set_badge(text: String, color: Color) -> void:
	_badge.visible = true
	_badge_label.text = text.to_upper()
	_badge_label.modulate = color
	_badge_material.set_shader_parameter(&"fill_top", Color(color.r * 0.25, color.g * 0.25, color.b * 0.25, 0.85))
	_badge_material.set_shader_parameter(&"fill_bottom", Color(color.r * 0.15, color.g * 0.15, color.b * 0.15, 0.85))
	_badge_material.set_shader_parameter(&"border_color", Color(color.r, color.g, color.b, 0.8))


## "4 rounds · 45 seconds", read from the GameManager's rounds so it stays true if they change.
func _session_text() -> String:
	var gm := WorldUtil.game_manager(self)
	var rounds: Array = gm.get(&"rounds") if gm and &"rounds" in gm else []
	if rounds.is_empty():
		return "4 rounds  ·  45 seconds"
	var seconds := int(WorldUtil.config_field(rounds[0], "duration", 45.0))
	return "%d rounds  ·  %d seconds" % [rounds.size(), seconds]


func _round_progress_text() -> String:
	var gm := WorldUtil.game_manager(self)
	if gm and gm.has_method(&"is_attached") and gm.call(&"is_attached"):
		var rounds: Array = gm.get(&"rounds")
		return "Round %d of %d complete" % [int(gm.get(&"round_index")) + 1, rounds.size()]
	return "Round complete"


func _show_controls(on: bool) -> void:
	_content.visible = not on
	_button.enabled = not on and _screen != Screen.NONE
	_controls_button.enabled = not on and _screen == Screen.START
	_controls.set_open(on)


func _play_intro() -> void:
	if not is_inside_tree():
		return
	if _intro:
		_intro.kill()
	scale = Vector3.ONE * 0.94
	_intro = create_tween()
	_intro.tween_property(self, ^"scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _make_button(is_primary: bool) -> WorldButton:
	var b := WorldButton.new()
	b.size = Vector2(0.5, 0.12)
	b.primary = is_primary
	_content.add_child(b)
	return b


func _text(label: Label3D, pos: Vector3) -> Label3D:
	label.pixel_size = TEXT_PIXEL
	label.position = pos
	_content.add_child(label)
	return label


func _on_button_pressed() -> void:
	var gm := WorldUtil.game_manager(self)
	match _screen:
		Screen.START:
			start_pressed.emit()
			if gm: WorldUtil.try_call(gm, &"start_session")
		Screen.SUMMARY:
			next_pressed.emit()
			if gm: WorldUtil.try_call(gm, &"next_round")
		Screen.FINAL:
			play_again_pressed.emit()
			if gm: WorldUtil.try_call(gm, &"restart")
