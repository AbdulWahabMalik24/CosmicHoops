class_name ChallengeController
extends Node
## Applies a round's physics rules from its RoundConfig:
## ball gravity, hoop motion, (stretch goal) cosmic wind and the asteroid field: `asteroids` rocks
## that fly across the court between the shooting spot and the hoop, entering from one side and
## leaving by the other, then coming back on a new path. Balls bounce off them. The field appears when
## its round starts and is cleared when the round ends.
## Listens to GameManager.round_started(config) once that autoload exists.
## You can also call apply_round() directly with a RoundConfig or a Dictionary.

@export var hoop_path: NodePath
@export var ball_group: StringName = &"balls"

@export_group("Asteroid field")
## The lanes rocks fly through (world space): between the shooting spot (z = 0) and the hoop (z = -5),
## above head height and clear of the rim. x is how far out they start and finish (past the court
## edge at 6 m, so they fly in from space and back out).
@export var field_min := Vector3(-9.0, 2.0, -3.9)
@export var field_max := Vector3(9.0, 4.3, -1.5)
@export var rock_speed_range := Vector2(0.7, 1.5)  ## metres per second across the court
@export var field_seed := 42

const ROCK_SHADER := preload("res://world/environment/rock.gdshader")
const GLOW_SHADER := preload("res://world/environment/atmosphere.gdshader")

var gravity_scale: float = 1.0   ## Alex's ball can read this on respawn
var wind: Vector3 = Vector3.ZERO ## sideways acceleration on balls in flight (m/s^2)

var _hoop: Hoop
var _field: Node3D
var _rocks: Array[Dictionary] = []  # {body, visual, dir, speed, x, y, z, phase, spin}
var _field_time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_hoop = get_node_or_null(hoop_path) as Hoop
	var gm := WorldUtil.game_manager(self)
	WorldUtil.try_connect(gm, &"round_started", apply_round)
	WorldUtil.try_connect(gm, &"session_ended", func(_total, _best): clear())
	WorldUtil.try_connect(gm, &"round_ended", func(_score): clear_asteroids())


func apply_round(config: Variant) -> void:
	gravity_scale = float(WorldUtil.config_field(config, "gravity_scale", 1.0))
	var w: Variant = WorldUtil.config_field(config, "wind", Vector3.ZERO)
	wind = w if w is Vector3 else Vector3.ZERO
	if _hoop:
		_hoop.set_motion(_parse_motion(WorldUtil.config_field(config, "hoop_motion", "none")))
		_hoop.reset_scoring()
	spawn_asteroids(int(WorldUtil.config_field(config, "asteroids", 0)))


func clear() -> void:
	gravity_scale = 1.0
	wind = Vector3.ZERO
	if _hoop:
		_hoop.set_motion(Hoop.Motion.NONE)
	clear_asteroids()


func asteroid_count() -> int:
	return _rocks.size()


## Builds `count` drifting rocks (replacing any from an earlier round). 0 just clears them.
func spawn_asteroids(count: int) -> void:
	clear_asteroids()
	if count <= 0:
		return
	_field = Node3D.new()
	_field.name = "AsteroidField"
	add_child(_field)  # under a plain Node, so positions are world positions
	_field_time = 0.0
	_rng.seed = field_seed
	for i in count:
		var radius := _rng.randf_range(0.26, 0.42)
		var body := _make_rock(radius, _rng)
		var rock := {"body": body, "visual": body.get_child(1), "spin": Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))}
		_new_path(rock, -1.0 if i % 2 == 0 else 1.0)
		# Spread the first wave across the court so the field is full from the start.
		var t := (i + _rng.randf_range(0.2, 0.8)) / count
		rock.x = lerpf(field_min.x, field_max.x, t)
		body.position.x = rock.x
		_field.add_child(body)
		_rocks.append(rock)


## A fresh lane and speed for a rock about to enter from the side opposite `dir`.
func _new_path(rock: Dictionary, dir: float) -> void:
	rock.dir = dir
	rock.speed = _rng.randf_range(rock_speed_range.x, rock_speed_range.y)
	rock.y = _rng.randf_range(field_min.y, field_max.y)
	rock.phase = _rng.randf() * TAU
	rock.x = field_min.x if dir > 0.0 else field_max.x
	rock.z = _rng.randf_range(field_min.z, field_max.z)
	var body: AnimatableBody3D = rock.body
	body.position = Vector3(rock.x, rock.y, rock.z)


func clear_asteroids() -> void:
	_rocks.clear()
	if _field and is_instance_valid(_field):
		_field.queue_free()
	_field = null


func _make_rock(radius: float, rng: RandomNumberGenerator) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	# Moved directly every frame. With sync_to_physics on, Godot hands each move to the physics engine
	# and only moves the node when the engine reports back, which Jolt didn't do here, so rocks froze.
	body.sync_to_physics = false
	body.collision_layer = WorldUtil.LAYER_WORLD
	body.collision_mask = 0
	var shape := SphereShape3D.new()
	shape.radius = radius
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)

	var visual := Node3D.new()  # child 1 (after the collider); scaled as the rock enters and leaves
	body.add_child(visual)
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 9
	mesh.rings = 5
	var rock := ShaderMaterial.new()
	rock.shader = ROCK_SHADER
	var shade := rng.randf_range(0.85, 1.15)
	rock.set_shader_parameter(&"color", Color(0.44 * shade, 0.41 * shade, 0.46 * shade))
	var rock_mi := WorldUtil.add_mesh(visual, mesh, rock)
	rock_mi.scale = Vector3(1.0, rng.randf_range(0.82, 0.95), rng.randf_range(0.88, 1.0))  # less perfectly round
	# A faint orange rim so rocks read against dark space and look like hazards.
	var shell := SphereMesh.new()
	shell.radius = radius * 1.12
	shell.height = radius * 2.24
	shell.radial_segments = 16
	shell.rings = 8
	var glow := ShaderMaterial.new()
	glow.shader = GLOW_SHADER
	glow.set_shader_parameter(&"color", Color(1.0, 0.45, 0.15))
	glow.set_shader_parameter(&"strength", 0.6)
	WorldUtil.add_mesh(visual, shell, glow)

	visual.scale = Vector3.ONE * 0.01  # grows in as it enters (see _physics_process)
	return body


func _physics_process(delta: float) -> void:
	if not _rocks.is_empty():
		_field_time += delta
		var span := maxf(absf(field_min.x), absf(field_max.x))
		for r in _rocks:
			var body: AnimatableBody3D = r.body
			# Position lives in the dictionary, never read back from the body.
			var x: float = float(r.x) + float(r.dir) * float(r.speed) * delta
			if (r.dir > 0.0 and x > field_max.x) or (r.dir < 0.0 and x < field_min.x):
				_new_path(r, -float(r.dir))  # out the far side: come back the other way on a new lane
				x = r.x
			r.x = x
			var bob := sin(_field_time * 0.8 + float(r.phase)) * 0.15
			body.position = Vector3(x, float(r.y) + bob, float(r.z))
			body.rotation += r.spin * delta
			# Grow in over the first 1.5 m and shrink over the last, so rocks never pop in or out.
			var grow := clampf((span - absf(x)) / 1.5, 0.0, 1.0) * clampf(_field_time / 0.6, 0.0, 1.0)  # whole field fades in at round start
			(r.visual as Node3D).scale = Vector3.ONE * maxf(grow, 0.01)
	for node in get_tree().get_nodes_in_group(ball_group):
		var ball := node as RigidBody3D
		if ball == null or ball.freeze:
			continue
		if not is_equal_approx(ball.gravity_scale, gravity_scale):
			ball.gravity_scale = gravity_scale
		if wind != Vector3.ZERO and not ball.sleeping and not WorldUtil.is_held(ball):
			ball.apply_central_force(wind * ball.mass)


## hoop_motion may be a String ("none" / "slide") or an enum int (0 / 1),
## depending on how RoundConfig ends up being written.
static func _parse_motion(value: Variant) -> Hoop.Motion:
	if value is int:
		return Hoop.Motion.SLIDE if value == 1 else Hoop.Motion.NONE
	if value is String or value is StringName:
		return Hoop.Motion.SLIDE if String(value).to_lower() == "slide" else Hoop.Motion.NONE
	return Hoop.Motion.NONE
