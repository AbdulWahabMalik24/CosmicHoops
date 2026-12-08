extends Node3D
## One floating panel that shows the start, round summary and final screens.
## Follows GameManager signals; buttons call the proposed GameManager methods
## start_session(), next_round() and restart(), and also emit signals.

signal start_pressed()
signal next_pressed()
signal play_again_pressed()

enum Screen { NONE, START, SUMMARY, FINAL }

var _screen: Screen = Screen.NONE
var _title: Label3D
var _body: Label3D
var _button: WorldButton
var _round_config: Variant = null


func _ready() -> void:
	add_to_group(&"world_menus")
	var panel := QuadMesh.new()
	panel.size = Vector2(1.6, 1.0)
	WorldUtil.add_mesh(self, panel, WorldUtil.flat(Color(0.06, 0.05, 0.18), true), Vector3(0, 0, -0.02))

	_title = WorldUtil.make_label("", 96, Color(1.0, 0.6, 0.2))
	_title.position = Vector3(0, 0.3, 0)
	add_child(_title)
	_body = WorldUtil.make_label("", 44)
	_body.position = Vector3(0, 0.02, 0)
	_body.width = 1400
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_body)
	_button = WorldButton.new()
	_button.position = Vector3(0, -0.32, 0)
	add_child(_button)
	_button.pressed.connect(_on_button_pressed)

	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_started", on_round_started)
	WorldUtil.try_connect(gm, &"round_ended", show_summary)
	WorldUtil.try_connect(gm, &"session_ended", show_final)
	show_start()


func on_round_started(config: Variant) -> void:
	_round_config = config
	hide_menu()


func show_start() -> void:
	_show(Screen.START, "COSMIC HOOPS",
		"Score as many baskets as you can in 60 seconds.\nGrip to grab, let go to throw.", "START")


func show_summary(round_score: int) -> void:
	var round_name := str(WorldUtil.config_field(_round_config, "name", "Round"))
	var alien := int(WorldUtil.config_field(_round_config, "alien_score", 0))
	var text := "You scored %d" % round_score
	if alien > 0:
		text += "\n" + ("You beat the alien (%d)!" % alien if round_score > alien else "The alien scored %d" % alien)
	_show(Screen.SUMMARY, round_name.to_upper(), text, "NEXT ROUND")


func show_final(total: int, best: int) -> void:
	_show(Screen.FINAL, "GAME OVER", "Total: %d\nBest: %d" % [total, best], "PLAY AGAIN")


func hide_menu() -> void:
	_screen = Screen.NONE
	visible = false
	_button.enabled = false


func _show(screen: Screen, title: String, body: String, button_text: String) -> void:
	_screen = screen
	_title.text = title
	_body.text = body
	_button.text = button_text
	_button.enabled = true
	visible = true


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
