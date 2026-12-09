extends Node3D
## Alex's part of the main scene: the "court" the GameManager runs sessions on.
## It attaches itself to the GameManager, owns the ball rack, the 3-2-1 countdown and the pause menu,
## and uses Abdul's Player API at the start and end of each round.
##   Round starts: every ball back in the rack, player on the shooting spot facing the hoop, movement on.
##   Round ends:   every ball back in the rack (in-flight shots don't count after the buzzer), movement off.
##   B / Y:        pause menu (resume, restart).

@export var rack: BallRack
@export var countdown_label: Label3D
@export var pause_menu: PauseMenu
## Leave empty to use ../XROrigin3D's LeftHand and RightHand.
@export var left_hand: XRController3D
@export var right_hand: XRController3D

var _gm: Node


func _ready() -> void:
	_gm = get_node_or_null(^"/root/GameManager")
	if _gm == null:
		push_warning("core.gd: no GameManager autoload; check Project Settings > Globals")
		return
	_gm.call(&"attach", self)
	_gm.connect(&"countdown_changed", _on_countdown_changed)
	_gm.connect(&"paused_changed", _on_paused_changed)
	pause_menu.resume_pressed.connect(func() -> void: _gm.call(&"resume"))
	pause_menu.restart_pressed.connect(func() -> void: _gm.call(&"restart"))
	var origin := get_node_or_null(^"../XROrigin3D")
	if left_hand == null and origin != null:
		left_hand = origin.get_node_or_null(^"LeftHand") as XRController3D
	if right_hand == null and origin != null:
		right_hand = origin.get_node_or_null(^"RightHand") as XRController3D
	for hand in [left_hand, right_hand]:
		if hand != null:
			hand.button_pressed.connect(_on_button_pressed)
	countdown_label.visible = false


func _exit_tree() -> void:
	if _gm != null and is_instance_valid(_gm):
		_gm.call(&"detach", self)


## GameManager calls this just before round_started.
func on_round_starting(_config: RoundConfig) -> void:
	rack.return_all()
	var rig := player_rig()
	if rig != null:
		rig.place_at(rig.spawn_position, rig.spawn_facing)
		rig.set_movement_enabled(true)


## GameManager calls this just before round_ended.
func on_round_ended() -> void:
	rack.return_all()
	countdown_label.visible = false
	var rig := player_rig()
	if rig != null:
		rig.set_movement_enabled(false)


func player_rig() -> PlayerRig:
	return get_tree().get_first_node_in_group(&"player_rig") as PlayerRig


func _on_button_pressed(action: String) -> void:
	if action == "by_button":
		_gm.call(&"toggle_pause")


func _on_paused_changed(paused: bool) -> void:
	if paused:
		var rig := player_rig()
		if rig != null:
			pause_menu.open_facing(rig.head_position(), rig.head_forward_flat())
		else:
			pause_menu.open_facing(Vector3(0, 1.6, 0), Vector3(0, 0, -1))
	else:
		pause_menu.close()


func _on_countdown_changed(seconds: int) -> void:
	countdown_label.visible = true
	countdown_label.text = str(seconds) if seconds > 0 else "GO!"
	if seconds == 0:
		get_tree().create_timer(0.8).timeout.connect(func() -> void:
			if countdown_label.text == "GO!":
				countdown_label.visible = false)
