class_name BallRack
extends Node3D
## A two-shelf rack holding the balls (PRD B1). Each ball returns to its own slot, so the player can
## never run out. Built in code from primitives, like Will's world/.
## Place it next to the shooting spot; its front (+Z) faces the player.

@export var ball_count := 6
@export var columns := 3
@export var slot_spacing := 0.3
@export var shelf_heights: Array[float] = [0.95, 0.6]

var balls: Array[Basketball] = []


func _ready() -> void:
	_build_frame()
	for i in ball_count:
		var ball := Basketball.new()
		ball.name = "Ball%d" % (i + 1)
		add_child(ball)
		ball.home = global_transform * Transform3D(Basis.IDENTITY, slot_position(i))
		ball.respawn()
		balls.append(ball)


## Local position of slot `index`: columns left to right, top shelf first.
func slot_position(index: int) -> Vector3:
	var column := index % columns
	var shelf := mini(index / columns, shelf_heights.size() - 1)
	var x := (column - (columns - 1) * 0.5) * slot_spacing
	return Vector3(x, shelf_heights[shelf] + 0.12, 0.0)


## Every ball back in its slot, including any being held (used at the start and end of each round).
func return_all() -> void:
	for ball in balls:
		ball.respawn()


func balls_in_rack() -> int:
	var count := 0
	for ball in balls:
		if ball.is_resting():
			count += 1
	return count


func _build_frame() -> void:
	var body := StaticBody3D.new()
	body.name = "Frame"
	body.collision_layer = WorldUtil.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	var metal := WorldUtil.flat(Color(0.3, 0.32, 0.45))
	var width := columns * slot_spacing + 0.1
	for height in shelf_heights:
		# A shallow tray with a lip at the front and back so balls stay put.
		var tray := BoxMesh.new()
		tray.size = Vector3(width, 0.03, 0.28)
		WorldUtil.add_mesh(body, tray, metal, Vector3(0, height, 0))
		WorldUtil.add_box_collider(body, tray.size, Vector3(0, height, 0))
		for z in [-0.13, 0.13]:
			var lip := BoxMesh.new()
			lip.size = Vector3(width, 0.06, 0.02)
			WorldUtil.add_mesh(body, lip, metal, Vector3(0, height + 0.04, z))
			WorldUtil.add_box_collider(body, lip.size, Vector3(0, height + 0.04, z))
	var top := shelf_heights.max() as float
	for x in [-width * 0.5, width * 0.5]:
		var leg := BoxMesh.new()
		leg.size = Vector3(0.04, top, 0.04)
		for z in [-0.13, 0.13]:
			WorldUtil.add_mesh(body, leg, metal, Vector3(x, top * 0.5, z))
	var label := WorldUtil.make_label("BALLS", 40, Color(1.0, 0.6, 0.2))
	label.position = Vector3(0, top + 0.35, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(label)
