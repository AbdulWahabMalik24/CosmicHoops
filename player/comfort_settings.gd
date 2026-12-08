class_name ComfortSettings
extends Resource
## The player's comfort choices (PRD D5): movement mode, snap-turn angle and vignette.
## Saved to user:// so a player's choice survives restarting the app.

enum Movement { TELEPORT, SMOOTH }

const SAVE_PATH := "user://comfort.cfg"
const TURN_STEPS: Array[float] = [30.0, 45.0, 90.0]

## Teleport is the default: it is the lowest-sickness option and keeps leaning free for shooting.
@export var movement: Movement = Movement.TELEPORT:
	set(value):
		movement = value
		emit_changed()
@export_range(15.0, 90.0, 15.0) var snap_turn_degrees: float = 45.0:
	set(value):
		snap_turn_degrees = value
		emit_changed()
## Darken the edges of the view while moving (smooth movement and the teleport glide).
@export var vignette: bool = true:
	set(value):
		vignette = value
		emit_changed()


## Cycles 30 -> 45 -> 90 -> 30 degrees. Returns the new value.
func next_turn_step() -> float:
	var index := TURN_STEPS.find(snap_turn_degrees)
	snap_turn_degrees = TURN_STEPS[(index + 1) % TURN_STEPS.size()]
	return snap_turn_degrees


func save_to(path: String = SAVE_PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value("comfort", "movement", int(movement))
	file.set_value("comfort", "snap_turn_degrees", snap_turn_degrees)
	file.set_value("comfort", "vignette", vignette)
	return file.save(path)


## Loads saved values if the file exists. Returns true if anything was loaded.
func load_from(path: String = SAVE_PATH) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return false
	movement = clampi(int(file.get_value("comfort", "movement", int(movement))), 0, Movement.size() - 1) as Movement
	snap_turn_degrees = float(file.get_value("comfort", "snap_turn_degrees", snap_turn_degrees))
	vignette = bool(file.get_value("comfort", "vignette", vignette))
	return true
