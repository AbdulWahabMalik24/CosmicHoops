class_name GoGoSettings
extends Resource
## Tuning for the Go-Go grab (Poupyrev et al., UIST 1996), ported from our Assignment 3 technique.
##   r_virt = r_real                          if r_real <= D
##   r_virt = r_real + k * (r_real - D)^2     if r_real >  D       (never more than max_reach)
## D is a fraction of the arm length; k is chosen so a fully extended arm reaches max_reach.
## One instance is shared by both hands.

## Chest-to-hand distance (m) of a fully extended arm. Starts here and grows as the player reaches
## farther (learn_arm_length), up to max_arm_length, so it fits children and adults without a button.
@export_range(0.4, 1.0, 0.01) var arm_length := 0.55
@export var learn_arm_length := true
@export_range(0.5, 1.0, 0.01) var max_arm_length := 0.8
## Inside this fraction of the arm length the virtual hand follows the real hand 1:1.
@export_range(0.3, 0.9, 0.01) var d_ratio := 0.6667
## How far (m) a fully extended arm reaches. Missed balls return by themselves, so this only needs
## to cover the rack and balls near the player.
@export_range(1.5, 6.0, 0.1) var max_reach := 3.0
## The chest is estimated this far below (and behind) the head.
@export var chest_drop := 0.25
@export var chest_back := 0.08


func threshold() -> float:
	return d_ratio * arm_length


func gain_k() -> float:
	var span := arm_length - threshold()
	return (max_reach - arm_length) / maxf(span * span, 0.0001)


## Real chest-to-hand distance -> virtual distance. Capped at max_reach.
func map_distance(real_distance: float) -> float:
	var d := threshold()
	if real_distance <= d:
		return real_distance
	return minf(real_distance + gain_k() * (real_distance - d) * (real_distance - d), max_reach)


## Called with each new reading: grows the arm length when the player reaches farther than before.
func observe_reach(real_distance: float) -> void:
	if learn_arm_length and real_distance > arm_length:
		arm_length = minf(real_distance, max_arm_length)


@export_group("Aim assist")
## 0 = off. 1 = a grip throw within half the cone goes in. In between, that share of the miss is taken
## away (0.7 = the ball lands 70% closer to the rim than you threw it).
@export_range(0.0, 1.0, 0.05) var aim_assist := 1.0
## A throw (or a trigger aim) within this many degrees of the hoop, seen from above, gets help.
@export_range(5.0, 60.0, 1.0) var assist_cone_degrees := 35.0
## Throws slower than this (m/s) are drops or hand-offs and are left alone.
@export var assist_min_speed := 1.2
## Trigger-aimed shots lock onto the hoop when pointed within the cone.
@export var trigger_aim_lock := true
## How steeply an assisted shot comes down into the rim (degrees below horizontal).
@export_range(35.0, 70.0, 1.0) var entry_degrees := 52.0
