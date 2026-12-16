# player/ (Abdul)

The player rig: teleport (default) and smooth lean movement, snap turn, court bounds, comfort settings, the Player API the game loop uses, and frame-time capture. Built from our Assignment 4 locomotion work.

## Try it

- **Tests (no headset):** `godot --headless --path . -s tests/test_player_rig.gd` runs `main.tscn` itself and checks 78 things (Player API, teleport, snap turn, smooth movement, bounds, comfort panel, settings, perf monitor).
- **On a headset:** export the **Cosmic Hoops** preset (see the main README) or run `main.tscn` over Quest Link. Without a headset `main.tscn` closes straight away, because `utils/xr_origin_3d.gd` quits when OpenXR doesn't start. For desktop checks of the court, use Will's `world/dev/world_sandbox.tscn`.
- **Until Alex's GameManager exists**, START on the menu just closes the menu (a fallback in `main.gd` that turns itself off once `/root/GameManager` exists). Every kind of movement pauses while a menu is open, so press START first.

## Controls

| Input | Teleport mode (default) | Smooth mode |
|---|---|---|
| Grip (hold, either hand) | Aim the arc; release to glide there. Not while holding a ball (then it aims the shot) | (unused) |
| Thumbstick while aiming | Direction you face on arrival (up = way you travel, right = turn right, …) | |
| Lean from your centre | | Move; farther = faster (8 cm dead zone, full speed at 35 cm, 2.5 m/s) |
| Thumbstick left / right | Snap turn (45° by default) | Snap turn |
| A / X | Back to the shooting spot | Re-centre: stand upright, then press |
| Left Menu button | Comfort panel | Comfort panel |
| Trigger | Not read here (it's the ball's grab, and clicks menu buttons) | |

- **Cyan arc:** you can land there. **Red arc:** you can't (off the court or more than 10 m away). Releasing on red does nothing.
- **Pauses:** movement pauses while any menu is open (Will's laser pointer uses the trigger then) and when the game loop calls `set_movement_enabled(false)`. **In smooth mode it also pauses while you hold a ball**, so leaning into a shot never moves you. **Teleport is also off while you hold a ball**: the grip then aims the shot (`core/grab/go_go_hand.gd`), and picking up a ball cancels a teleport aim in progress.
- **Comfort panel:** movement mode, snap-turn angle (30 / 45 / 90°) and vignette on/off. Choices are saved to `user://comfort.cfg` and survive restarts.

## Player API (for Alex's game loop)

Find the rig from anywhere with `get_tree().get_first_node_in_group(&"player_rig") as PlayerRig` (it is the `PlayerRig` node in `main.tscn`).

| Call | What it does |
|---|---|
| `place_at(position: Vector3, facing := Vector3.ZERO)` | Puts the player's **head** at `position` (feet on `position.y`), facing `facing`. Zero facing keeps the current direction. Cancels any aim, glide or smooth movement. Works however far the player is standing from the centre of their play space |
| `set_movement_enabled(enabled: bool)` | Freezes or unfreezes all movement. Snap turn still works |
| `reset_to_spawn()` | Back to the shooting spot (origin, facing the hoop) |
| `is_movement_enabled()`, `can_move()` | `can_move()` is also false while a menu is open or mid-glide |
| Signals `placed(head_position)`, `teleported(head_position)`, `movement_mode_changed(mode)` | |

Suggested use: on `round_started`, call `place_at(<shooting spot>, Vector3(0, 0, -1))`; on round end, `set_movement_enabled(false)`.

## Files

| File | What it is |
|---|---|
| `player_rig.tscn` / `player_rig.gd` | The rig and the Player API. Finds `../XROrigin3D` and its camera and hands by itself |
| `comfort_settings.gd` | `ComfortSettings` resource (movement mode, turn angle, vignette), saved to `user://` |
| `teleport/teleport_aim.gd` | Arc and landing marker for one hand. The rig adds an `aim`-pose controller per hand, so the arc follows where you point, not the grip |
| `smooth/lean_locomotion.gd` | Human-joystick lean movement with limited acceleration |
| `smooth/fov_vignette.gd` + `.gdshader` | Speed-based vignette (also narrows a little during the teleport glide). Hidden entirely at rest |
| `smooth/lean_guide.gd` | Floor markings in smooth mode: dead zone, full-lean ring, dot under your head |
| `ui/comfort_panel.tscn` | The comfort panel, built with Will's `WorldButton` |
| `debug/perf_monitor.gd` | Frame-time capture (below) |
| `../main.tscn`, `../main.gd` | Main scene (inherits `root.tscn`) and the temporary no-GameManager menu fallback |
| `../tests/test_player_rig.gd` | Headless tests. `tests/helpers/fake_ball.gd` stands in for Alex's ball |

## Tuning

Everything is in the inspector: open `main.tscn` and select **PlayerRig** (play area, teleport, snap turn, comfort) or **PlayerRig/Lean** (dead zone, full-lean distance, top speed, acceleration, vignette speeds). Court bounds default to Will's 12 × 16 m floor with a 0.3 m margin. If he resizes the floor, change `court_half_extents` too.

## Performance capture (PRD F4)

In debug builds **PerfMonitor** prints one line every 5 seconds:

```
[PERF] fps 72.0 | frame avg 13.9 ms, worst 15.1 ms | over budget 1% | draws 84 | prims 41k | objects 63
```

Read it on the PC while you play:

```
adb logcat -s godot:* | findstr PERF        (Windows)
adb logcat -s godot:* | grep PERF           (macOS / Linux)
```

Click the **left thumbstick** to show the same numbers above your left hand. The budget is 72 FPS (13.9 ms), at most about 150 draw calls and 100k triangles.

## On-device checklist (not yet done; needs a headset)

- [ ] The arc starts at your fingertip and follows where you point (it uses the `aim` pose).
- [ ] Teleport lands where the marker is, facing the arrow; the glide feels comfortable.
- [ ] Snap turn on either stick; no double turns.
- [ ] Smooth mode: lean to move, the vignette closes as you speed up, and you stop while holding a ball (needs Alex's ball).
- [ ] Left Menu opens the comfort panel; the laser clicks its buttons; settings persist after restarting the app.
- [ ] You cannot leave the court in either mode.
- [ ] PERF lines appear in `adb logcat`; note the numbers at the start, at a menu, and mid-round.

## Open questions for the team

1. **A/X in teleport mode** returns you to the shooting spot. Useful, but easy to press by accident. Keep it, or leave A/X unused in teleport mode?
2. **B/Y** is left for Alex's pause menu. The comfort panel uses the left Menu button instead.
3. **Physics layer names** are now set in `project.godot` (world, balls, hoop_sensors, ui), as Will suggested.
4. **Ball contract:** smooth movement stops while any node in group `"balls"` reports `is_held()` (method) or `is_held` / `held` (property), the same check Will's hoop uses.
