# Cosmic Hoops

A short, arcade-style **VR basketball game set in space** for the Meta Quest. You get 45 seconds per round to score as many baskets as you can, and every round changes the challenge (low gravity, a drifting hoop, an asteroid field) so you have to adjust each shot.

> **Status: MVP complete (Dec 16, 2026).** Every must-have and should-have in the checklist is built and covered by headless tests. The last open item is the on-device check: 72 FPS on Quest 2 and three clean sessions. The full plan is in the Product Requirements Document (PRD).

| | |
|---|---|
| **Platform** | Meta Quest 2 (also installs on Quest 3 / 3S / Pro) |
| **Engine** | Godot 4.7, OpenXR, Mobile renderer |
| **Language** | GDScript |
| **Team** | Abdul Malik, Alex Dueppen, Will Peters |

## Contents

- [The game](#the-game)
- [MVP checklist](#mvp-checklist)
- [Controls](#controls)
- [Getting started](#getting-started)
- [Building for Quest](#building-for-quest)
- [Project structure](#project-structure)
- [Architecture](#architecture)
- [Testing](#testing)
- [Team and workflow](#team-and-workflow)
- [Roadmap](#roadmap)
- [Known risks and open decisions](#known-risks-and-open-decisions)
- [Credits and third-party assets](#credits-and-third-party-assets)

## The game

**Goal:** Score as many baskets as possible before the timer runs out, then beat your best score.

A session is four rounds of 45 seconds, about 4 minutes in total:

`Start screen` > `Countdown` > `Round 1` > `Round summary` > `Round 2` > `Round 3` > `Round 4` > `Final screen` (score, best score, Play Again)

| Round | Name | Ball gravity | Hoop | Priority |
|---|---|---|---|---|
| 1 | Home Court | 1.0 | Fixed | Must have |
| 2 | Moon Shot | 0.3 | Fixed | Must have |
| 3 | Drifting Hoop | 0.7 | Slides side to side (about 1.5 m, 0.5 m/s) | Should have |
| 4 | Asteroid Field | 0.85 | Fixed; 8 asteroids fly across the court in front of it (in from space, out the other side) and balls bounce off them | Added Dec 16 |
| Stretch | Cosmic Wind | 1.0 | Fixed, a sideways force pushes the ball in flight | If time allows |

**Rules**

- 1 point per basket. A basket counts only when the ball passes down through the hoop and is not being held.
- A rack holds 6 balls. Thrown balls return to the rack on their own, so you never run out.
- A scripted "alien score to beat" is shown on the HUD each round (6, 8, 7 and 5), and the round summary says whether you beat it. There is no AI opponent.

## MVP checklist

Updated as we go. Full requirement IDs and acceptance criteria are in the PRD.

**Game loop and state (Alex)** (built and tested headless; on-device check pending, see `core/README.md`)

- [x] State machine: Menu, Countdown, Playing, RoundSummary, Final
- [x] 45 s round timer and score counter
- [x] Rounds driven by `RoundConfig` data
- [x] Restart from the final screen and the pause menu
- [x] Best score, saved between sessions (*should have*)

**Balls and interaction (Alex)**

- [x] Ball rack with 6 balls
- [x] Grab with a Go-Go hand, release to throw
- [x] Ball return and respawn (no soft locks)
- [x] Haptic pulses on grab and on a basket (*should have*)

**Hoop, scoring and challenges (Will)**

- [x] Hoop with rim, backboard and two scoring sensors
- [x] Per-round gravity modifier
- [x] Moving hoop (*should have*)
- [x] Asteroid Field round: rocks fly between you and the hoop, and balls bounce off them (added Dec 16)

**Player and locomotion (Abdul)** (built and tested headless; on-device check pending, see `player/README.md`)

- [x] Main scene inheriting `root.tscn`
- [x] Teleport with direction and a rapid glide (default movement)
- [x] Snap turn, court bounds, reset to the shooting spot
- [x] Smooth lean movement with speed-based vignette as an option (*should have*)
- [x] Comfort panel: movement mode, turn angle, vignette, saved between sessions (*should have*)

**UI, environment and audio (Will)**

- [x] Start screen, in-world HUD (timer, score, round), summary and final screens, controls panel
- [x] Laser pointer for menus
- [x] Space environment, sound effects, ambient loop (*should have*)

**Build and quality (Abdul)**

- [x] One "Cosmic Hoops" export preset and APK (built and sideloaded with SideQuest)
- [x] Frame-time capture (`[PERF]` lines in `adb logcat`, see `player/README.md`)
- [x] Headless tests for state, scoring, rounds, ball rules, shots and controls (4 suites, see [Testing](#testing))
- [ ] 72 FPS on Quest 2 and three clean on-device sessions

## Controls

One input map for the whole game. The **trigger** grabs and throws (and clicks menu buttons); the **grip** aims shots and teleports. The button names are settings (`grab_action` / `aim_action` on `GoGoHand`, `teleport_action` on `PlayerRig`).

| Input | Action |
|---|---|
| Trigger | Grab and hold a ball with that hand. Release to throw (aim assist helps throws toward the hoop) |
| Grip while holding a ball | Aim the shot: a dotted arc turns green when it locks onto the hoop. Release to shoot |
| Grip (hold), empty hands | Aim the teleport arc. Release to teleport |
| Trigger with a menu open | Press the button the laser points at |
| Thumbstick while aiming | Choose the direction you will face on arrival |
| Thumbstick left / right | Snap turn 45 degrees |
| A / X | Smooth mode: re-centre. Teleport mode: back to the shooting spot |
| B / Y | Pause menu (resume, restart). Only during a round |
| Left Menu button | Comfort panel (movement mode, turn angle, vignette) |
| Lean from your centre | Move (smooth mode only; pauses while you hold a ball) |

## Getting started

**You need**

- Godot **4.7.x** (the standard build, not .NET)
- The **Godot OpenXR Vendors** plugin (see [Credits](#credits-and-third-party-assets))
- Android export templates and the Android build template (Project > Install Android Build Template)
- A Quest headset with Developer Mode on, for on-device testing

**Setup**

1. Clone the repo and open `project.godot` in Godot.
2. Install the **Godot OpenXR Vendors** plugin from the Asset Library (the `addons/` and `android/` folders are not committed). Enable it under Project Settings > Plugins if asked.
3. Let Godot import the project and commit any new `.uid` files it creates.
4. Open `res://main.tscn` and press **F6** with a headset connected over Quest Link. Without a headset it closes straight away (`utils/xr_origin_3d.gd` quits when OpenXR doesn't start), so on the desktop use `res://world/dev/world_sandbox.tscn` or the headless tests.

## Building for Quest

One preset, **"Cosmic Hoops"**: app name "Cosmic Hoops", package id `edu.uwm.ceas.cs657.cosmichoops`, output `builds/cosmic_hoops.apk` (git-ignored).

1. Project > Export > select the Cosmic Hoops Android preset.
2. Resources tab: Export Mode **"Export all resources in the project"**, with `tests/*` and `world/dev/*` excluded. (All resources, so nothing loaded by a path string is silently left out.)
3. Make sure **Use Gradle Build** is on, XR Mode is **OpenXR**, the **Meta plugin** is enabled, and only **arm64-v8a** is ticked.
4. Click **Export Project...** (not Export PCK/ZIP). The path is preset to `builds/cosmic_hoops.apk`, which git ignores.
5. Install it: `adb install -r cosmic_hoops.apk`, then launch it from *Unknown Sources* in the Quest library.

**Export tips**

- Reference every resource from a scene or a `preload`ed script. A resource that is only loaded by a string path can be left out of the APK silently.
- Never commit personal export paths, keystores or passwords. Commit all `.uid` files.

## Project structure

Each person owns a folder, which keeps merges small. The layout below is the plan.

| Path | Owner | Contents |
|---|---|---|
| `main.tscn` | Team | Main scene (inherits `root.tscn`) |
| `core/` | Alex | GameManager, `RoundConfig` and round files, scoring, timer, ball, rack, grab and throw, pause menu |
| `player/` | Abdul | Rig, teleport, smooth movement, vignette, comfort settings |
| `world/` | Will | Hoop, challenges, court and space scenery, UI, audio, effects |
| `tests/` | All | Headless tests |
| `root.tscn`, `xr_origin_3d.gd` | Course starter | Do not edit |

## Architecture

- **Main scene** inherits `root.tscn` and *instances* one scene per area (player, court, hoop, rack, UI). Each person edits their own scene.
- **GameManager** (an autoload, owned by Alex) holds the state machine and emits signals that everything else listens to.
- **Rounds are data.** A `RoundConfig` resource describes a round, so a new challenge is a new data file, not new code.

| Contract | Definition |
|---|---|
| GameManager signals | `state_changed(state)`, `round_started(config)`, `round_ended(round_score)`, `session_ended(total, best)`, `time_changed(seconds_left)`, `score_changed(score)`, `countdown_changed(n)`, `paused_changed(paused)` |
| GameManager calls | `start_session()`, `next_round()`, `restart()`, `toggle_pause()` |
| Hoop signal | `basket_scored()` |
| `RoundConfig` | `name`, `duration`, `gravity_scale`, `hoop_motion` (none / slide), `wind` (vector), `alien_score`, `asteroids` (count) |
| Ball API | `grab(hand)`, `release(velocity)`, `respawn()`, `is_held()`; group `balls`, layer 2 |
| Player API | `place_at(position, facing)`, `set_movement_enabled(bool)` |

Change a contract only by agreement of all three of us.

**Physics layers:** world, balls, hoop sensors.

**Performance budget (Quest 2):** 72 FPS (13.9 ms per frame), at most about 150 draw calls and 100k triangles, no real-time shadows, and no more than 6 active balls.

## Testing

- **Headless tests** drive the game logic without a headset (state transitions, timing, scoring rules, ball respawn, `RoundConfig` loading):

  ```bash
  godot --headless --path . -s tests/<test_file>.gd
  ```

  Current suites: `tests/test_basket_detector.gd` (Will), `tests/test_player_rig.gd` (Abdul), `tests/test_game_loop.gd` and `tests/test_aim_assist.gd` (Alex). Run them before every merge. Use a timeout in scripts so a script error cannot hang the run.

- **On-device checklist** at each milestone: start, a full session, restart, pause, movement in each mode, and a 10-minute soak.
- **Playtests:** Dec 11 (internal) and Dec 15 (5 outside players). Watch without helping, and record time to first basket, confusion points, discomfort and replay choice.
- **Bug triage:** *Blocker* (crash, soft lock, cannot restart), *Major* (wrong score, discomfort), *Minor* (cosmetic). Blockers and majors close before the release candidate.

## Team and workflow

| Person | Role | Owns |
|---|---|---|
| **Abdul** | Player, locomotion, build and performance lead | `player/`, build and export, performance |
| **Alex** | Core gameplay lead | `core/` |
| **Will** | World, challenges and UX lead | `world/` |

This split is a proposal. Swap freely, but keep each area with one owner.

**Git rules**

- One branch per feature, one pull request into `main`, one reviewer.
- `main` must always start and play.
- `project.godot`, `export_presets.cfg` and `main.tscn` change only by pull request, announced in chat first. Alex registers autoloads. Abdul owns export presets.
- The per-person main-scene overrides from the assignments are retired. The base **Main Scene** is `res://main.tscn` for everyone.

## Roadmap

10 working days, Thu Dec 3 to Wed Dec 16, with weekends as buffer. Adjust the dates if the real deadline differs.

| Milestone | Date | Gate |
|---|---|---|
| **M0** | Dec 4 | Contracts agreed, main scene loads on device, everyone can build and run |
| **M1** | Dec 8 | Grab, throw, score and a timer work in one scene on device |
| **M2** | Dec 10 | Start screen, 3 rounds, final screen and Play Again work without restarting the app |
| **M3** | Dec 11 | Rounds 2 and 3 feel different, first playtest done, frame rate measured |
| **M4** | Dec 14 | Feature freeze: only fixes after this point |
| **Done** | Dec 16 | All must-haves pass, three clean on-device sessions, APK and docs submitted |

**If we slip, cut in this order:** alien mascot, cosmic wind, saved best score, alien target scores, moving hoop (round 3), environment polish, audio. Never cut: the game loop, grab and throw, scoring, low-gravity round 2, one comfortable movement mode, and restart.

## Known risks and open decisions

| Risk | Plan |
|---|---|
| Lean-to-move conflicts with the shooting posture | Teleport is the default. Smooth movement is optional and disabled while holding a ball |
| Grab and teleport both used the trigger in earlier work | Grab is on the trigger, teleport and shot aiming on the grip. Teleport is off while a ball is held |
| Low-gravity or moving-hoop physics feels wrong or tunnels | Keep continuous collision detection on and tune from `RoundConfig` |
| Not enough headset time | Book headset slots per person per day, and keep game logic testable headless |
| Frame rate below 72 FPS | Stay within the budget above and profile at M2 and M3 |

**Decisions to settle in the first two days:** default movement mode, grab input, number of rounds, whether the alien opponent is only a target score, final package id and app name, the real due date, and the final owners.

## Credits and third-party assets

- **Godot OpenXR Vendors plugin** (`addons/godotopenxrvendors`): https://github.com/GodotVR/godot_openxr_vendors (licenses are inside the addon folder).
- **Course starter project:** `root.tscn`, `xr_origin_3d.gd`, `openxr_action_map.tres` and the render-model utility script, unmodified.
- **Our earlier coursework:** grab/throw, hoop scoring, teleport and smooth-movement code is reused from our Assignment 3 and Assignment 4 work.
- All models are Godot primitives with flat colours or our own shaders. Sound effects are generated in code (`world/audio/synth.gd`), so there are no audio files to credit. Text uses the system font (Segoe UI on Windows, Roboto on Quest), falling back to Godot's default font.
