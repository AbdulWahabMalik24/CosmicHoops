class_name WorldUtil
extends RefCounted
## Small helpers shared by everything in world/.
## They let world/ run on its own (no GameManager yet) and connect to
## Alex's GameManager automatically once that autoload exists.

## Physics layers (README: world, balls, hoop sensors). UI is a proposed 4th layer.
const LAYER_WORLD := 1          # layer 1
const LAYER_BALLS := 2          # layer 2
const LAYER_HOOP_SENSORS := 4   # layer 3
const LAYER_UI := 8             # layer 4 (proposed, for the laser pointer)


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


## True if a ball is currently in someone's hand. Works with an is_held()
## method or an is_held / held property, whichever Alex's ball ends up using.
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


static func flat(color: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func add_mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_box_collider(parent: Node3D, size: Vector3, pos := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	parent.add_child(cs)
	return cs


static func make_label(text: String, font_size: int, color := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.outline_size = floori(font_size / 8.0)
	l.pixel_size = 0.004
	l.modulate = color
	l.shaded = false
	l.double_sided = true
	return l
