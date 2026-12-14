extends Node3D
## The arena: a floating court deck in deep space, with a nebula sky and sun, soft stars, a ringed
## gas giant with a glowing atmosphere, a small moon and a slowly turning asteroid belt.
## Built to the Quest 2 budget: no real-time shadows, no post-processing, about 15 draw calls,
## all detail in small shaders (sky, floor, planet) rather than textures.

const SKY_SHADER := preload("res://world/environment/space_sky.gdshader")
const FLOOR_SHADER := preload("res://world/environment/court_floor.gdshader")
const PLANET_SHADER := preload("res://world/environment/planet.gdshader")
const ATMOSPHERE_SHADER := preload("res://world/environment/atmosphere.gdshader")
const RING_SHADER := preload("res://world/environment/planet_ring.gdshader")
const ROCK_SHADER := preload("res://world/environment/rock.gdshader")

@export var add_world_environment := true  ## turn off if the main scene already has a WorldEnvironment
@export var court_size := Vector2(12.0, 16.0)
@export var star_count := 600
@export var star_distance := 400.0  ## beyond the planet, so stars never draw over it
@export var asteroid_count := 48
@export var asteroid_spin := 0.006  ## radians per second the belt turns
@export var random_seed := 7

## Direction toward the sun: behind the player and to the right, so the hoop and the planet are lit.
const SUN_DIRECTION := Vector3(0.45, 0.6, 0.66)

var _belt: MultiMeshInstance3D


func _ready() -> void:
	if add_world_environment:
		_add_environment()
	_add_sun()
	_add_court()
	_add_stars()
	_add_planet()
	_add_moon()
	_add_asteroids()


func _process(delta: float) -> void:
	if _belt:
		_belt.rotate_y(asteroid_spin * delta)


func _add_environment() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# A fixed cool ambient (the sky itself is too dark to light things) plus sky reflections on metal.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.32, 0.5)
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = false
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.94, 0.86)
	sun.basis = Basis.looking_at(-SUN_DIRECTION.normalized(), Vector3.UP)
	add_child(sun)


func _add_court() -> void:
	var body := StaticBody3D.new()
	body.name = "CourtFloor"
	body.collision_layer = WorldUtil.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	WorldUtil.add_box_collider(body, Vector3(court_size.x, 0.2, court_size.y), Vector3(0, -0.1, 0))

	var plane := PlaneMesh.new()
	plane.size = court_size
	var floor_material := ShaderMaterial.new()
	floor_material.shader = FLOOR_SHADER
	floor_material.set_shader_parameter(&"floor_size", court_size)
	WorldUtil.add_mesh(body, plane, floor_material)

	# The deck underneath: two stepped tiers with light strips, so the court reads as a floating arena.
	var hull := WorldUtil.metal(Color(0.09, 0.1, 0.15), 0.6, 0.45)
	var hull_dark := WorldUtil.metal(Color(0.05, 0.055, 0.085), 0.5, 0.6)
	WorldUtil.add_box(body, Vector3(court_size.x, 0.34, court_size.y), hull, Vector3(0, -0.18, 0))
	WorldUtil.add_box(body, Vector3(court_size.x - 1.4, 0.5, court_size.y - 1.4), hull_dark, Vector3(0, -0.6, 0))
	WorldUtil.add_box(body, Vector3(court_size.x - 3.6, 0.6, court_size.y - 3.6), hull_dark, Vector3(0, -1.1, 0))

	var trim := WorldUtil.glow(WorldUtil.COLOR_CYAN, 1.3)
	var under_trim := WorldUtil.glow(Color(0.55, 0.35, 1.0), 1.0)
	var hx := court_size.x * 0.5
	var hz := court_size.y * 0.5
	for side in [-1.0, 1.0]:
		WorldUtil.add_box(body, Vector3(court_size.x + 0.04, 0.03, 0.03), trim, Vector3(0, -0.02, side * (hz + 0.01)))
		WorldUtil.add_box(body, Vector3(0.03, 0.03, court_size.y + 0.04), trim, Vector3(side * (hx + 0.01), -0.02, 0))
		WorldUtil.add_box(body, Vector3(court_size.x - 1.36, 0.025, 0.025), under_trim, Vector3(0, -0.36, side * (hz - 0.69)))
		WorldUtil.add_box(body, Vector3(0.025, 0.025, court_size.y - 1.36), under_trim, Vector3(side * (hx - 0.69), -0.36, 0))


func _add_stars() -> void:
	# Soft round dots on quads that face the court (at this distance that is as good as billboarding).
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = gradient
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = dot
	mat.vertex_color_use_as_albedo = true
	mat.disable_fog = true

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = star_count
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var tints := [Color(1, 1, 1), Color(0.75, 0.85, 1.0), Color(1.0, 0.85, 0.7), Color(0.85, 0.8, 1.0)]
	for i in star_count:
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var size := rng.randf_range(0.9, 2.5) * (2.2 if rng.randf() < 0.04 else 1.0)  # a few bright ones
		# QuadMesh faces +Z; point -Z away from the centre so the face looks back at the court.
		var facing := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).scaled(Vector3.ONE * size)
		mm.set_instance_transform(i, Transform3D(facing, dir * star_distance))
		var tint: Color = tints[rng.randi() % tints.size()]
		mm.set_instance_color(i, Color(tint.r, tint.g, tint.b, rng.randf_range(0.35, 1.0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _add_planet() -> void:
	var pos := Vector3(-95, 32, -175)
	var radius := 32.0
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var surface := ShaderMaterial.new()
	surface.shader = PLANET_SHADER
	var planet := WorldUtil.add_mesh(self, sphere, surface, pos)
	planet.rotation_degrees = Vector3(0, 0, 14)  # tilt the bands to match the ring

	var shell := SphereMesh.new()
	shell.radius = radius * 1.07
	shell.height = radius * 2.14
	shell.radial_segments = 48
	shell.rings = 24
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = ATMOSPHERE_SHADER
	WorldUtil.add_mesh(self, shell, atmosphere, pos)

	var ring := QuadMesh.new()
	ring.size = Vector2.ONE * radius * 4.6
	var ring_material := ShaderMaterial.new()
	ring_material.shader = RING_SHADER
	var ring_mi := WorldUtil.add_mesh(self, ring, ring_material, pos)
	ring_mi.rotation_degrees = Vector3(-74, 0, 14)


func _add_moon() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 6.0
	sphere.height = 12.0
	sphere.radial_segments = 40
	sphere.rings = 20
	var mat := ShaderMaterial.new()
	mat.shader = ROCK_SHADER
	mat.set_shader_parameter(&"color", Color(0.55, 0.55, 0.6))
	WorldUtil.add_mesh(self, sphere, mat, Vector3(75, 44, -135))


func _add_asteroids() -> void:
	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 2.0
	rock.radial_segments = 7
	rock.rings = 4
	var mat := ShaderMaterial.new()
	mat.shader = ROCK_SHADER
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = rock
	mm.instance_count = asteroid_count
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 1
	for i in asteroid_count:
		var angle := rng.randf() * TAU
		var dist := rng.randf_range(45.0, 85.0)
		var pos := Vector3(cos(angle) * dist, rng.randf_range(-22.0, -6.0), sin(angle) * dist)
		var shape := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		shape = shape.scaled(Vector3(rng.randf_range(0.8, 1.6), rng.randf_range(0.6, 1.1), rng.randf_range(0.8, 1.4)) * rng.randf_range(0.8, 3.2))
		mm.set_instance_transform(i, Transform3D(shape, pos))
		var shade := rng.randf_range(0.75, 1.25)
		mm.set_instance_color(i, Color(shade, shade * 0.97, shade * 1.03))
	_belt = MultiMeshInstance3D.new()
	_belt.multimesh = mm
	_belt.material_override = mat
	_belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_belt)
