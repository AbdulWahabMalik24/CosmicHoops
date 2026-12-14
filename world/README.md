# world/ (Will)

Hoop, scoring, round challenges, UI, space scenery and audio. Everything is built in code from Godot primitives plus a few small shaders (no textures or audio files), so it stays within the Quest 2 budget and you can tune it from the inspector.

## Try it now (no headset, no GameManager needed)

1. Open `res://world/dev/world_sandbox.tscn` and press **F6**.
2. Click **START** on the menu to run a fake 3-round session (60 s each, with summary and final screens).
3. **Space** drops a ball through the hoop and **T** throws one from the shooting spot. **1 / 2 / 3** jump to each round's rules (normal, low gravity, drifting hoop).
4. Run the scoring test: `godot --headless --path . -s tests/test_basket_detector.gd`

The sandbox stands in for Alex's GameManager and balls. Once those exist, the same scenes connect to the real signals automatically.

## What's here

| File | Covers | Checklist item |
|---|---|---|
| `hoop/hoop.tscn` | Glass backboard, metal rim, net (`net.gdshader`), pole, `basket_scored()`, slide motion, score effects (net swish, rim flash, "+1") | Hoop, moving hoop |
| `hoop/basket_detector.gd` | The scoring rule: a free ball's centre crosses the rim plane going down, inside the ring (checked every physics step, so fast, angled and slow shots all count) | Scoring |
| `challenges/challenge_controller.tscn` | Applies `gravity_scale`, `hoop_motion` and `wind` from `round_started(config)` | Per-round gravity, cosmic wind |
| `ui/hud.tscn` | Scoreboard above the hoop: round name, timer with a time-left bar, score and alien target | HUD |
| `ui/menu_screens.tscn` | Start (with CONTROLS), round summary (with a beat-the-alien badge) and final (big total, new best) screens on one panel | Menus |
| `ui/controls_panel.gd` | Controller layout with a BACK button; shown from the start screen's and the pause menu's CONTROLS buttons | Controls help |
| `ui/world_button.gd`, `ui/ui_panel.gdshader` | Glass buttons and panels used by every menu (also Alex's pause menu and Abdul's comfort panel) | |
| `ui/laser_pointer.tscn` | Laser for menus; put it under each `XRController3D`. Fading beam, hit dot, hover buzz | Laser pointer |
| `environment/space_environment.tscn` | Nebula sky and sun (`space_sky.gdshader`), floating court deck with markings (`court_floor.gdshader`), stars, ringed planet, moon, asteroid belt | Environment |
| `audio/audio_manager.tscn`, `audio/synth.gd` | Score swish and chime, end-of-round horn, 3-2-1-GO and last-seconds beeps, UI clicks, ambient hum, all generated in code | Audio |
| `world.tscn` | All of the above, positioned. **This is the one scene to instance in `main.tscn`** | |

## Look and feel

All colours, fonts and the glass panel live in `world_util.gd`, so every menu matches:

- **Palette:** dark navy glass, cyan for lines and borders, basketball orange for the main action and the score, green and red for win and lose.
- **Text:** the system's UI font (Segoe UI on Windows, Roboto on the Quest), rendered as MSDF so it stays sharp at any distance. Captions are small spaced capitals (`WorldUtil.make_caption`).
- **Panels and buttons:** `WorldUtil.add_panel()` and `WorldButton`. Use `primary = true` for the one main action on a screen.
- **Budget:** no real-time shadows, no post-processing, no textures. The environment is about 15 draw calls. The sky has no animation, so Godot bakes its reflections once.

Layout: the player's shooting spot is the origin, facing -Z. The hoop is 5 m away at (0, 0, -5), the menu panel at (0, 1.4, -1.8) and the HUD above the backboard.

## Wiring into the game

- The skeleton's main scene is `res://root.tscn` (there's no `main.tscn` yet). Instance `world/world.tscn` in whichever becomes the main scene (by PR, per the git rules).
- Add `world/ui/laser_pointer.tscn` as a child of `XROrigin3D/LeftHand` and `XROrigin3D/RightHand`. It only shows while a menu is open, so it never clashes with teleport on the trigger. `trigger_click` is in `openxr_action_map.tres`, so the default action name works.
- `root.tscn` has no `WorldEnvironment`, so leave **Add World Environment** ticked on SpaceEnvironment.
- Running `root.tscn` without a headset quits straight away (`utils/xr_origin_3d.gd` calls `quit()` when OpenXR fails). Use `world/dev/world_sandbox.tscn` for desktop testing; it has no XR origin, so it keeps running.
- The project uses **Jolt Physics** with the physics tick matched to the headset refresh rate (72-120 Hz). The hoop's moving trimesh rim and the scoring sensors are fine under Jolt, but check rim bounces on device.

## Contract questions to settle with the team

The README contracts don't cover these yet. The code handles both answers where it can.

1. **Score for the HUD.** There's no score signal. Proposal: GameManager adds `score_changed(score)`. Until then the HUD counts `basket_scored` itself.
2. **Menu buttons.** Proposal: GameManager has `start_session()`, `next_round()` and `restart()`. The buttons call these if they exist and log a warning if not. Does the summary screen wait for a button, or auto-advance?
3. **Balls (Alex).** Put balls in group `"balls"`, on physics layer 2 (mask: layers 1 and 2), with continuous CD on. Expose `is_held` as a property or method so held balls never score.
4. **`RoundConfig.hoop_motion`.** Should it be a String (`"none"` / `"slide"`) or an enum (0 / 1)? Either works here.
5. **Physics layers.** 1 = world, 2 = balls, 3 = hoop sensors (from the README), plus a proposed **4 = UI** for laser-pointer buttons.
6. **Layer names.** `project.godot` doesn't name its physics layers yet. Naming them (world, balls, hoop_sensors, ui) in Project Settings > Layer Names would make the inspector readable.
7. **Court size and bounds.** The floor is 12 × 16 m. Agree on this with Abdul's court bounds.

## Next steps

- [ ] Run the sandbox and tune the rim, sensors and slide speed until they feel right.
- [ ] Raise the contract questions above in team chat (M1 is Dec 8).
- [ ] Get on a headset: check HUD and menu readability, and look at the draw-call count in the profiler.
- [ ] Swap in real sounds (credit them in the main README) and polish the environment if time allows.
