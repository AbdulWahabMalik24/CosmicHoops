extends Node3D
## Space court: dark sky, starfield, a ringed planet, light and the court floor.
## Everything is flat colour with no shadows to stay inside the Quest 2 budget
## (the starfield is one MultiMesh, so one draw call).

@export var add_world_environment := true  ## turn off if root.tscn already has a WorldEnvironment
@export var court_size := Vector2(12.0, 16.0)
@export var star_count := 350
@export var star_distance := 150.0
@export var star_seed := 7


func _ready() -> void:
	if add_world_environment:
		_add_environment()
	_add_light()
	_add_floor()
	_add_stars()
	_add_planet()


func _add_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.45, 0.65)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = false
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)


func _add_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "CourtFloor"
	body.collision_layer = WorldUtil.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var plane := PlaneMesh.new()
	plane.size = court_size
	WorldUtil.add_mesh(body, plane, WorldUtil.flat(Color(0.16, 0.12, 0.3)))
	WorldUtil.add_box_collider(body, Vector3(court_size.x, 0.2, court_size.y), Vector3(0, -0.1, 0))
	# Glowing edge and a free-throw line
	var line_mat := WorldUtil.flat(Color(0.4, 0.8, 1.0), true)
	var line := BoxMesh.new()
	line.size = Vector3(3.6, 0.01, 0.05)
	WorldUtil.add_mesh(body, line, line_mat, Vector3(0, 0.005, -0.6))
	for side in [-1, 1]:
		var edge := BoxMesh.new()
		edge.size = Vector3(0.05, 0.01, court_size.y)
		WorldUtil.add_mesh(body, edge, line_mat, Vector3(side * court_size.x * 0.5, 0.005, 0))
		var end := BoxMesh.new()
		end.size = Vector3(court_size.x, 0.01, 0.05)
		WorldUtil.add_mesh(body, end, line_mat, Vector3(0, 0.005, side * court_size.y * 0.5))


func _add_stars() -> void:
	var star := SphereMesh.new()
	star.radius = 0.35
	star.height = 0.7
	star.radial_segments = 4
	star.rings = 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star
	mm.instance_count = star_count
	var rng := RandomNumberGenerator.new()
	rng.seed = star_seed
	for i in star_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1), rng.randf_range(-1, 1)).normalized()
		var s := rng.randf_range(0.4, 1.4)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), dir * star_distance))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = WorldUtil.flat(Color(0.9, 0.92, 1.0), true)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_planet() -> void:
	var planet := SphereMesh.new()
	planet.radius = 25.0
	planet.height = 50.0
	planet.radial_segments = 32
	planet.rings = 16
	var pos := Vector3(-70, 25, -120)
	WorldUtil.add_mesh(self, planet, WorldUtil.flat(Color(0.85, 0.45, 0.3)), pos)
	var ring := TorusMesh.new()
	ring.inner_radius = 33.0
	ring.outer_radius = 42.0
	ring.rings = 48
	ring.ring_segments = 3
	var ring_mi := WorldUtil.add_mesh(self, ring, WorldUtil.flat(Color(0.95, 0.8, 0.55), true), pos)
	ring_mi.scale = Vector3(1, 0.05, 1)
	ring_mi.rotation_degrees = Vector3(20, 0, 15)
