extends SceneTree
## Headless test for the hoop scoring rule.
## Run: godot --headless --path . -s tests/test_basket_detector.gd

const Detector := preload("res://world/hoop/basket_detector.gd")

var _failures := 0


func _init() -> void:
	var d := Detector.new()
	d.on_top_entered(1, 0.0, -3.0, false)
	_check("clean shot scores", d.on_bottom_entered(1, 0.2, -3.0, false), true)
	_check("same ball does not score twice", d.on_bottom_entered(1, 0.3, -3.0, false), false)

	d = Detector.new()
	_check("bottom sensor alone does not score", d.on_bottom_entered(1, 0.0, -3.0, false), false)

	d = Detector.new()
	d.on_top_entered(1, 0.0, -3.0, true)
	_check("held ball (dunk by hand) does not score", d.on_bottom_entered(1, 0.2, -3.0, true), false)

	d = Detector.new()
	d.on_top_entered(1, 0.0, -3.0, false)
	_check("ball moving up at the bottom does not score", d.on_bottom_entered(1, 0.2, 2.0, false), false)

	d = Detector.new()
	d.on_top_entered(1, 0.0, 2.0, false)
	_check("ball entering the top going up does not count", d.on_bottom_entered(1, 0.2, -3.0, false), false)

	d = Detector.new()
	d.on_top_entered(1, 0.0, -3.0, false)
	_check("too slow between sensors does not score", d.on_bottom_entered(1, 1.5, -3.0, false), false)

	d = Detector.new()
	d.on_top_entered(1, 0.0, -3.0, false)
	d.on_top_entered(2, 0.05, -3.0, false)
	_check("two balls tracked separately (1)", d.on_bottom_entered(2, 0.2, -3.0, false), true)
	_check("two balls tracked separately (2)", d.on_bottom_entered(1, 0.25, -3.0, false), true)

	d = Detector.new()
	d.on_top_entered(1, 0.0, -3.0, false)
	d.reset()
	_check("reset clears pending balls", d.on_bottom_entered(1, 0.2, -3.0, false), false)

	print("basket_detector: %s" % ("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(label: String, actual: bool, expected: bool) -> void:
	if actual == expected:
		print("  ok    ", label)
	else:
		_failures += 1
		print("  FAIL  ", label, " (got ", actual, ")")
