class_name RoundConfig
extends Resource
## One round's rules (README contract). GameManager plays them in order and sends the config with
## round_started(config): Will's ChallengeController applies gravity, hoop motion and wind, his HUD shows
## the name and alien score. A new challenge is a new .tres file in core/rounds/, not new code.

@export var name: String = "Round"
@export var duration: float = 45.0
## Multiplies gravity on balls in flight (0.3 = moon-like).
@export_range(0.1, 2.0, 0.05) var gravity_scale: float = 1.0
## "none" or "slide" (Will's hoop parses either the String or 0 / 1).
@export_enum("none", "slide") var hoop_motion: String = "none"
## Sideways acceleration on balls in flight (m/s^2), for the stretch "cosmic wind" round.
@export var wind: Vector3 = Vector3.ZERO
## The scripted "alien score to beat". 0 hides it.
@export var alien_score: int = 0
## How many drifting asteroids float between the shooting spot and the hoop (balls bounce off them).
## 0 = none. Built by Will's ChallengeController.
@export_range(0, 16) var asteroids: int = 0
