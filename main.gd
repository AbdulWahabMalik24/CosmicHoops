extends Node3D
## Main scene glue. main.tscn inherits the course's root.tscn and instances each area's scene:
## world/ (Will), player/ (Abdul) and, once it exists, core/ (Alex).
##
## TEMPORARY until Alex's GameManager autoload exists: the START / NEXT / PLAY AGAIN buttons on Will's
## menu call GameManager methods, so without it the start menu never closes and you cannot move (all
## locomotion pauses while a menu is open). This fallback just closes the menu so the court can be
## tested on a headset. It switches itself off as soon as /root/GameManager exists.

@onready var _menus: Node = get_node_or_null(^"World/Menus")


func _ready() -> void:
	if has_node(^"/root/GameManager") or _menus == null:
		return
	push_warning("main.gd: no GameManager yet, so the menu buttons only close the menu (dev fallback)")
	for signal_name in [&"start_pressed", &"next_pressed", &"play_again_pressed"]:
		if _menus.has_signal(signal_name):
			_menus.connect(signal_name, _close_menu_without_game_manager)


func _close_menu_without_game_manager() -> void:
	if _menus.has_method(&"hide_menu"):
		_menus.call(&"hide_menu")
