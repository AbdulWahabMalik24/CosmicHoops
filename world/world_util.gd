class_name WorldUtil
extends RefCounted
## Small helpers shared by everything in world/ (and used by core/ and player/ too).
## They let world/ run on its own (no GameManager) and connect to Alex's GameManager automatically
## once that autoload exists. Also the one place that defines the game's look: colours, fonts,
## glass panels and materials, so every menu matches.

## Physics layers (named in Project Settings > Layer Names).
const LAYER_WORLD := 1          # layer 1
const LAYER_BALLS := 2          # layer 2
const LAYER_HOOP_SENSORS := 4   # layer 3 (unused since scoring moved to BasketDetector)
const LAYER_UI := 8             # layer 4, laser-pointer buttons

## Palette
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_TEXT_DIM := Color(0.6, 0.67, 0.82)
const COLOR_CYAN := Color(0.4, 0.82, 1.0)
const COLOR_ORANGE := Color(1.0, 0.56, 0.2)
const COLOR_GREEN := Color(0.45, 1.0, 0.62)
const COLOR_RED := Color(1.0, 0.4, 0.36)
const COLOR_NAVY := Color(0.03, 0.04, 0.09)

const PANEL_SHADER := preload("res://world/ui/ui_panel.gdshader")

## System fonts tried in order. Windows has Segoe UI, the Quest (Android) has Roboto via sans-serif.
## If none is found Godot falls back to its default font, so this never breaks.
const FONT_NAMES := ["Montserrat", "Segoe UI", "Roboto", "Helvetica Neue", "Arial", "sans-serif"]

static var _fonts: Dictionary = {}


static func game_manager(from: Node) -> Node:
	return from.get_node_or_null(^"/root/GameManager")


static func try_connect(source: Object, signal_name: StringName, callable: Callable) -> bool:
	if source != null and source.has_signal(signal_name):
		source.connect(signal_name, callable)
		return true
	return false


static func try_call(target: Object, method: StringName, args: Array = []) -> bool:
	if target != null and target.has_method(method):
		target.callv(method, args)
		return true
	push_warning("GameManager has no %s() yet (proposed contract, see world/README.md)" % method)
	return false


## True if a ball is currently in someone's hand. Works with an is_held() method or an
## is_held / held property.
static func is_held(ball: Object) -> bool:
	if ball.has_method("is_held"):
		return bool(ball.call("is_held"))
	for prop in ["is_held", "held"]:
		if prop in ball:
			return bool(ball.get(prop))
	return false


## Reads a field from a RoundConfig resource or a plain Dictionary.
static func config_field(config: Variant, key: String, fallback: Variant) -> Variant:
	if config is Dictionary:
		return config.get(key, fallback)
	if config is Object and key in config:
		return config.get(key)
	return fallback


# --- Materials --------------------------------------------------------------------------------------

static func flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Lit metal or plastic that picks up reflections from the sky.
static func metal(color: Color, metallic := 0.7, roughness := 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


## Self-lit colour for light strips, trims and markers (no extra light cost).
static func glow(color: Color, energy := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


# --- Meshes and colliders ---------------------------------------------------------------------------

static func add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return add_mesh(parent, box, material, pos)


static func add_box_collider(parent: Node3D, size: Vector3, pos := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	parent.add_child(cs)
	return cs


# --- UI ---------------------------------------------------------------------------------------------

## A rounded glass panel (the background of every menu). Returns its material so callers can tweak
## the accent bar or colours.
static func add_panel(parent: Node3D, size: Vector2, pos := Vector3(0, 0, -0.02), accent_height := 0.0) -> ShaderMaterial:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := panel_material(size)
	mat.set_shader_parameter(&"accent_height", accent_height)
	add_mesh(parent, quad, mat, pos)
	return mat


static func panel_material(size: Vector2, radius := 0.05) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PANEL_SHADER
	mat.render_priority = -3  # behind buttons and text
	mat.set_shader_parameter(&"size", size)
	mat.set_shader_parameter(&"radius", radius)
	return mat


## A thin glowing divider line.
static func add_divider(parent: Node3D, width: float, pos: Vector3, color := COLOR_CYAN, vertical := false, thickness := 0.004) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(thickness, width) if vertical else Vector2(width, thickness)
	var mat := glow(Color(color.r, color.g, color.b, 0.45), 1.0)
	mat.render_priority = -2
	return add_mesh(parent, quad, mat, pos)


## UI font. weight 400 = regular, 600 = semibold, 700 = bold. `tracking` adds letter spacing (px),
## used for small capitals. Fonts are built once and shared.
static func font(weight := 500, tracking := 0) -> Font:
	var key := "%d_%d" % [weight, tracking]
	if _fonts.has(key):
		return _fonts[key]
	var base := SystemFont.new()
	base.font_names = PackedStringArray(FONT_NAMES)
	base.font_weight = weight
	base.multichannel_signed_distance_field = true  # sharp text at any distance in VR
	base.msdf_pixel_range = 14
	var result: Font = base
	if tracking != 0:
		var variation := FontVariation.new()
		variation.base_font = base
		variation.spacing_glyph = tracking
		result = variation
	_fonts[key] = result
	return result


## A world-space label. Big text (64+) is bold with a little letter spacing; smaller text is
## medium weight. Pass weight / tracking to override (e.g. small tracked capitals for captions).
static func make_label(text: String, font_size: int, color := COLOR_TEXT, weight := -1, tracking := -1) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	var w := weight if weight > 0 else (700 if font_size >= 64 else 500)
	var t := tracking if tracking >= 0 else (2 if font_size >= 64 else 0)
	l.font = font(w, t)
	l.outline_size = maxi(floori(font_size / 14.0), 2)
	l.outline_modulate = Color(COLOR_NAVY.r, COLOR_NAVY.g, COLOR_NAVY.b, 0.55)
	l.pixel_size = 0.004
	l.modulate = color
	l.shaded = false
	l.double_sided = true
	return l


## Small, spaced-out capitals for captions and section labels ("TIME", "ROUND 2 OF 3").
static func make_caption(text: String, font_size: int, color := COLOR_TEXT_DIM) -> Label3D:
	return make_label(text.to_upper(), font_size, color, 600, maxi(floori(font_size / 6.0), 3))
