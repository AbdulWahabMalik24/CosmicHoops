extends Node3D
## Desktop test bench for world/. No headset, GameManager or ball code needed.
## Open world/dev/world_sandbox.tscn and press F6.
##   Click a menu button    start / next round / play again (fakes the game loop)
##   Space                  drop a ball straight through the hoop
##   T                      throw a ball from the shooting spot at the rim
##   1 / 2 / 3 / 4          jump to round 1 / 2 / 3 / 4 rules (4 = asteroid field)
## Remove nothing here when the real GameManager lands; this scene never runs in the game.

const ROUNDS := [
	{"name": "Home Court", "duration": 45.0, "gravity_scale": 1.0, "hoop_motion": "none", "alien_score": 6},
	{"name": "Moon Shot", "duration": 45.0, "gravity_scale": 0.3, "hoop_motion": "none", "alien_score": 8},
	{"name": "Drifting Hoop", "duration": 45.0, "gravity_scale": 0.7, "hoop_motion": "slide", "alien_score": 7},
	{"name": "Asteroid Field", "duration": 45.0, "gravity_scale": 0.85, "hoop_motion": "none", "alien_score": 5, "asteroids": 8},
]

@onready var _hoop: Hoop = $World/Hoop
@onready var _challenges: ChallengeController = $World/ChallengeController
@onready var _hud = $World/HUD
@onready var _menus = $World/Menus
@onready var _audio = $World/Audio
@onready var _camera: Camera3D = $Camera3D

var _round := -1
var _time_left := 0.0
var _total := 0
var _best := 0


func _ready() -> void:
	_camera.look_at(Vector3(0, 2.4, -5))
	_menus.start_pressed.connect(_new_session)
	_menus.next_pressed.connect(func(): _start_round(_round + 1))
	_menus.play_again_pressed.connect(_new_session)


func _new_session() -> void:
	_total = 0
	_start_round(0)


func _process(delta: float) -> void:
	if _round < 0 or _time_left <= 0.0:
		return
	_time_left -= delta
	_hud.set_time(_time_left)
	_audio.on_time_changed(_time_left)
	if _time_left <= 0.0:
		_end_round()


func _start_round(index: int) -> void:
	_round = index
	var config: Dictionary = ROUNDS[index]
	_challenges.apply_round(config)
	_hud.on_round_started(config)
	_menus.on_round_started(config)
	_time_left = config["duration"]


func _end_round() -> void:
	_audio.play(_audio.buzzer)
	_total += _hud.score
	_challenges.clear_asteroids()
	if _round < ROUNDS.size() - 1:
		_menus.show_summary(_hud.score)
	else:
		_best = maxi(_best, _total)
		_challenges.clear()
		_menus.show_final(_total, _best)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		match key.keycode:
			KEY_SPACE:
				_spawn_ball(_hoop.rim_global_position() + Vector3(0, 1.0, 0), Vector3.ZERO)
			KEY_T:
				_throw_at_rim()
			KEY_1, KEY_2, KEY_3, KEY_4:
				_start_round(key.keycode - KEY_1)
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_click_ui(click.position)


func _throw_at_rim() -> void:
	var start := Vector3(0, 1.5, -0.3)
	var target := _hoop.rim_global_position() + Vector3(0, 0.05, 0)
	var flight_time := 1.1
	var g := Vector3(0, -ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * _challenges.gravity_scale, 0)
	# Solve target = start + v*t + 0.5*g*t^2 for v.
	var v := (target - start - 0.5 * g * flight_time * flight_time) / flight_time
	_spawn_ball(start, v)


func _spawn_ball(pos: Vector3, velocity: Vector3) -> void:
	var ball := RigidBody3D.new()
	ball.add_to_group(&"balls")
	ball.collision_layer = WorldUtil.LAYER_BALLS
	ball.collision_mask = WorldUtil.LAYER_WORLD | WorldUtil.LAYER_BALLS
	ball.continuous_cd = true
	ball.mass = 0.6
	ball.gravity_scale = _challenges.gravity_scale
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.55
	ball.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	cs.shape = shape
	ball.add_child(cs)
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	WorldUtil.add_mesh(ball, sphere, WorldUtil.flat(Color(1.0, 0.5, 0.15)))
	add_child(ball)
	ball.global_position = pos
	ball.linear_velocity = velocity
	get_tree().create_timer(6.0).timeout.connect(ball.queue_free)


func _click_ui(screen_pos: Vector2) -> void:
	var from := _camera.project_ray_origin(screen_pos)
	var to := from + _camera.project_ray_normal(screen_pos) * 30.0
	var query := PhysicsRayQueryParameters3D.create(from, to, WorldUtil.LAYER_UI)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider is WorldButton:
		(hit.collider as WorldButton).press()
