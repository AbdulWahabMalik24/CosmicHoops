# core/ — game loop, balls and grab (Alex)

Everything that makes Cosmic Hoops a game: the round loop, the score, the balls, the rack and the Go-Go hands.

Run the tests (about 25 s each):

```
godot --headless --path . -s tests/test_game_loop.gd
godot --headless --path . -s tests/test_aim_assist.gd
```

## Files

| Path | What it is |
|---|---|
| `game_manager.gd` / `.tscn` | The `GameManager` autoload (registered in `project.godot`). State machine, timer, score, pause, best score |
| `round_config.gd` | `RoundConfig` resource: `name`, `duration`, `gravity_scale`, `hoop_motion` (`"none"` / `"slide"`), `wind`, `alien_score` |
| `rounds/01_home_court.tres` … `04_asteroid_field.tres` | The four rounds. Listed in `game_manager.tscn` → `rounds` |
| `core.tscn` / `core.gd` | Instanced in `main.tscn`. Attaches to the GameManager and owns the rack, the countdown and the pause menu |
| `ball/basketball.gd` | `Basketball` (RigidBody3D). Grab, release, return rules |
| `ball/ball_rack.gd` | `BallRack`. Builds the shelf and 6 balls, each with a home slot |
| `grab/go_go_hand.gd` / `.tscn` | `GoGoHand`, one under each controller in `main.tscn` |
| `grab/go_go_settings.gd` / `.tres` | Shared Go-Go and aim assist tuning (both hands use the same `.tres`) |
| `grab/aim_assist.gd` | `AimAssist`: shot solver (flight time, launch velocity, landing point) |
| `ui/pause_menu.gd` | `PauseMenu` (RESUME, RESTART), opened in front of the player |

## The round loop

```
MENU --start_session()--> COUNTDOWN (3, 2, 1, GO) --> PLAYING (45 s) --> ROUND_SUMMARY --next_round()--> COUNTDOWN ...
                                                                    \--> FINAL (after round 4) --restart()--> COUNTDOWN (round 1)
```

- **Round start** (`on_round_starting`): all balls go back to the rack, the player is put on the shooting spot facing the hoop, movement is on.
- **Round end** (when the timer reaches 0): every ball returns to the rack, including one in your hand, and movement turns off until the next round. Baskets only count while `PLAYING` and not paused, and you can only grab while `PLAYING`, so nothing can score after the buzzer.
- **Summary** waits for Will's NEXT ROUND button. **Final** shows the total and best; PLAY AGAIN calls `restart()`.
- **Pause**: B or Y during the countdown or a round. The clock stops, grabbing and movement stop, and the menu offers RESUME and RESTART (back to round 1).
- **Best score** is saved to `user://scores.cfg` after each session (`persist_best` turns this off for tests).

### Signals (Will's HUD, menus, audio and challenges listen to these)

| Signal | When |
|---|---|
| `state_changed(state)` | Every state change (`GameManager.State`) |
| `round_started(config)` | Start of each round's countdown, with its `RoundConfig` |
| `countdown_changed(n)` | 3, 2, 1, then 0 for GO |
| `time_changed(seconds_left)` | At round start and each time the whole second changes |
| `score_changed(score)` | Each basket, and 0 at round start |
| `round_ended(round_score)` | Once, when the timer reaches 0 |
| `session_ended(total, best)` | After the last round |
| `paused_changed(paused)` | Pause opened or closed |

### Will's sandbox

The GameManager only runs sessions while `core.tscn` is in the scene (`attach`). In `world/dev/world_sandbox.tscn` there is no Core, so Will's fake loop runs alone: START does not start a second session, and the HUD still counts baskets through `score_changed`, resetting when a menu button is pressed.

## Balls

- 6 balls in a two-shelf rack just right of the shooting spot, facing you. Ball: radius 0.12 m, 0.6 kg, bounce 0.6.
- Group `balls`, physics layer 2 (mask: world and balls), continuous collision on, `is_held()` for Will's detector and Abdul's rig.
- **Return rules** (no soft locks): a ball that is not held goes back to its slot after lying still for 4 s, after 8 s loose, if it leaves the court (beyond 7 × 9 m from the centre) or if it falls below the floor. All tunable on `Basketball`.
- Each round's `gravity_scale` and `wind` are applied by Will's `ChallengeController`, not here.

## Grab and throw (Go-Go)

- **Trigger** grabs, letting go of the trigger throws with your swing.
- **Grip while holding a ball** aims the shot instead: a dotted arc shows where the ball will go and turns green (with a tick on the controller) when it locks onto the hoop. Release the grip to shoot. The grip is also teleport, which is off while a ball is in either hand, so the grip never moves you mid-shot.
- The buttons are settings on `GoGoHand` (`grab_action = "trigger"`, `aim_action = "grip"`) and `PlayerRig` (`teleport_action = "grip"`), so they can be swapped back without code changes.
- The virtual hand (blue sphere) follows your real hand 1:1 within two thirds of your arm length, then reaches further the more you extend, up to 3 m. Your arm length is learned as you reach (capped at 0.8 m), so there is no calibration step.
- The ball nearest the virtual hand (within 0.18 m) glows. Only one hand can hold a ball; the other cannot take it.
- **Throw speed** is your real hand's average velocity over the last 0.1 s, times 2, capped at 14 m/s. The ×2 makes up for the short arm swing you can do while standing still; change `throw_speed_scale` on `GoGoHand` after testing on the headset.
- **Haptics**: a short pulse on grab, a tick when the aim locks on, and a stronger pulse on the hand that threw a ball that scores.

## Aim assist (`grab/aim_assist.gd`, settings in `grab/go_go_settings.tres`)

- **Aimed shots** (grip) lock onto the hoop when you point within 35 degrees of it (seen from above). A locked shot always goes in: it flies a high arc that drops into the rim at 52 degrees, allowing for the round's gravity (Moon Shot), wind, and where the sliding hoop will be when the ball arrives (`Hoop.predicted_rim_position`). Pointing further away throws the same arc where you point, and misses.
- **Swing throws** (let go of the trigger) at least 1.2 m/s and within 35 degrees of the hoop are assisted. Within about 17 degrees they become a clean shot; between 17 and 35 degrees the help fades out, so a wild throw still misses. Drops and gentle hand-offs are left alone.
- Tune it in `go_go_settings.tres`: `aim_assist` (0 = off, 1 = full), `assist_cone_degrees`, `aim_lock`, `entry_degrees`.
- Frozen balls (in the rack or a hand) use the static freeze mode. With kinematic, Jolt swept a held ball back to the rack on the next step and smacked any ball in its path at about 40 m/s.
- Releases always start from the virtual hand. Jolt can report a frozen ball one physics step behind (just after a grab, still in the rack), and `Basketball.release()` places the ball before unfreezing it.

## Answers to Will's contract questions (`world/README.md`)

1. **Score for the HUD**: added `score_changed(score)`.
2. **Menu buttons**: `start_session()`, `next_round()`, `restart()` exist. The summary waits for the button.
3. **Balls**: done as proposed (group, layer 2, continuous collision, `is_held()`).
4. **`hoop_motion`**: a String, `"none"` or `"slide"` (an enum dropdown in the inspector).

## To check on the headset

- Rack position and height feel natural to reach (`BallRack` transform in `core.tscn`; `shelf_heights`).
- Throw strength: a comfortable shot should reach the hoop 5 m away (`throw_speed_scale`).
- Go-Go reach: rack balls about 1 m away should be easy to pick without leaning.
