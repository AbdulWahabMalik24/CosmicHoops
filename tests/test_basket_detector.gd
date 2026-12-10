extends SceneTree
## Headless test for the hoop scoring rule (world/hoop/basket_detector.gd).
## Run: godot --headless --path . -s tests/test_basket_detector.gd
## Positions are relative to the rim centre; the rim plane is y = 0 and the ring radius is 0.23 m.

const Detector := preload("res://world/hoop/basket_detector.gd")
const STEP := 1.0 / 72.0  # Quest 2 physics step

var _failures := 0


func _init() -> void:
	# Simulate a ball flying from `start` with `velocity` under `gravity`; count baskets.
	_check("slow drop straight down scores", _fly(Vector3(0, 0.8, 0), Vector3.ZERO, 9.8), 1)
	_check("fast steep shot (12 m/s) scores", _fly(Vector3(0, 1.5, 0.6), Vector3(0, -11.0, -4.4), 9.8), 1)
	_check("flat-ish long shot scores", _fly(Vector3(0, 0.5, 2.2), Vector3(0, 0, -7.0), 9.8), 1)
	_check("moon-gravity floater scores", _fly(Vector3(0, 0.4, 0), Vector3(0, 0.5, 0), 9.8 * 0.4), 1)
	_check("ball falling outside the rim does not score", _fly(Vector3(0.4, 0.8, 0), Vector3.ZERO, 9.8), 0)
	_check("ball coming up from below does not score", _fly(Vector3(0, -0.6, 0), Vector3(0, 2.0, 0), 0.0, 40), 0)

	var d := Detector.new()
	d.update(1, Vector3(0, 0.3, 0), true)
	_check("held ball pushed through (dunk by hand) does not score",
		1 if d.update(1, Vector3(0, -0.3, 0), true) else 0, 0)
	_check("first sighting never scores", 1 if d.update(2, Vector3(0, -0.1, 0), false) else 0, 0)

	d = Detector.new()
	d.update(1, Vector3(0, 0.2, 0), false)
	d.reset()
	_check("reset forgets the last position", 1 if d.update(1, Vector3(0, -0.2, 0), false) else 0, 0)

	d = Detector.new()
	d.update(1, Vector3(0, 0.1, 0), false)
	d.update(2, Vector3(0, 0.1, 0), false)
	var both := int(d.update(1, Vector3(0, -0.1, 0), false)) + int(d.update(2, Vector3(0.1, -0.1, 0), false))
	_check("two balls tracked separately", both, 2)

	# A rim rattle: dips to the rim, bounces up, then drops in. Counts once.
	d = Detector.new()
	var count := 0
	for y in [0.3, 0.05, 0.15, 0.08, -0.1, -0.4, -0.8]:
		count += int(d.update(1, Vector3(0.05, y, 0), false))
	_check("rim rattle that drops in counts once", count, 1)

	print("basket_detector: %s" % ("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _fly(start: Vector3, velocity: Vector3, gravity: float, steps := 200) -> int:
	var d := Detector.new()
	var pos := start
	var vel := velocity
	var baskets := 0
	for i in steps:
		baskets += int(d.update(7, pos, false))
		vel.y -= gravity * STEP
		pos += vel * STEP
	return baskets


func _check(label: String, actual: int, expected: int) -> void:
	if actual == expected:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label, " (got ", actual, ", expected ", expected, ")")
