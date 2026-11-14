# Phase 1 Handoff — Project Foundation and Player Controller

Date: 2026-11-14 · Status: **implemented, automated checks green; feel/visual items await manual testing**

## 1. Project location
`C:\Users\Bhuvanesh\OperationFrontline` (git repo, branch `main`, no remote).

## 2. Godot version
**4.7.2-stable** (official, standard build, `ed1daf0bf`), installed portable by Claude Code. Editor zip and export templates were verified against the release's `SHA512-SUMS.txt`.
- Editor: `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe`
- Console/CLI: `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`
- Export templates: `%APPDATA%\Godot\export_templates\4.7.2.stable\` (only the Windows x86_64 templates were extracted, to save about 1 GB).

## 3. Rendering and runtime configuration
| Setting | Value |
|---|---|
| Renderer | Compatibility (`gl_compatibility`, desktop and mobile) |
| Window | 1280×720, resizable |
| FPS cap | `max_fps = 30`, vsync at the Godot default (on) |
| Physics | 30 Hz, Jolt Physics, `max_physics_steps_per_frame = 4` |
| Interpolation | Physics interpolation on (jitter fix 0). The camera rig follows the interpolated player transform. |
| Lighting | 1 directional light (shadows off), colour background and ambient, linear tonemap, no post-processing |

## 4. Final folder structure
See `docs/PROJECT_ARCHITECTURE.md` §1 (with deviations and reasons). Summary:
`assets/materials`, `scenes/{main,player,environment,ui}`, `scripts/{core,input,player,player/components,game,ui,utilities}`, `resources/configuration`, `tests`, `docs`.

## 5. Architecture summary
- **Input → Intent → Simulation.** `LocalInputSource` (InputMap) and `LookInput` (mouse) fill a `PlayerIntent`. `Player.simulate(intent, delta)` runs `PlayerMovement` (with `PlayerCrouch`) and then `LocomotionStateMachine`. Movement code never reads `Input`. Tests drive the same path with a scripted `IntentSource`, and the network will do the same later.
- **Node-free logic.** Movement, crouch and state machine are RefCounted components. The rules are pure static functions (`MovementMath`, `LocomotionState.resolve`, `LookMath`) and are unit-tested without a scene tree.
- **Two-layer state.** Locomotion enum (`IDLE/WALKING/RUNNING/CROUCHING/JUMPING/FALLING`) plus an independent `is_aiming` flag. Landing is a transient that emits `landed(impact_speed)`.
- **Client-only presentation.** `CameraRig`, `LookInput` and the input source live under `LocalControl` and are freed when `is_local` is false. Camera and UI only read player state.
- **One spawn path** (`PlayerSpawner.spawn_player(peer_id, is_local, transform)`) and `peer_id` on the Player.
- **Config resources** hold every tunable (`player_movement_config.tres`, `camera_config.tres`). Action names come from `InputActions`, and bindings live in project.godot.
- No autoloads and no addons.

## 6. Implemented features
- Test level: ground, perimeter, thin wall (0.1 m), 1.1 m corridor, corner, obstacles of 0.3/0.5/1.0/1.5/2.5 m, crawl gap with 1.2 m clearance, 20° ramp with platform, 5-step staircase (ramp collider), box room with 1.2 m door and roof, 0.3 m step under a 2.0 m ceiling (step-up headroom fixture, east), `PlayerSpawn` marker.
- Movement: idle/walk/run/crouch/jump/fall/land; acceleration and deceleration; 30% air control; gravity with fall cap; floor snapping; camera-relative WASD; no diagonal speed-up; smooth facing (toward movement, or toward camera yaw while aiming); 0.1 s coyote time; no airborne re-jump; no jump while crouched.
- Crouch: hold Ctrl or C; capsule 1.8 → 1.1 m with feet planted; refuses to stand under a low ceiling and stands automatically once clear; crouch overrides run.
- Camera: over-the-shoulder rig with two collision-checked spring arms (sphere probe 0.2 m); mouse look with configurable sensitivity; pitch clamp −70°/+60°; no drift or roll; smooth follow; crouch pivot drop.
- Aim (hold RMB): closer distance (3.5 → 1.6 m), wider shoulder offset, FOV 70° → 50°, sensitivity ×0.5, movement ×0.75, character faces camera yaw. Works standing, moving, crouched and airborne.
- Mouse: captured at start; Escape releases; click recaptures (the click is consumed); released on alt-tab.
- Crosshair (two ColorRects, ignores mouse).
- Debug overlay (F3): FPS, state, aiming, speed. Off by default, no processing while hidden.
- Headless test suite (5 files) and a windowed performance probe.

## 7. Acceptance results
Labels: **AUTOMATED** = headless script, **RUN** = launched and observed, **MANUAL (user)** = needs a human, **NOT TESTED** = with a reason.
Automated suite: `tests/run_all.gd`, with 5/5 files and 97 checks passing. A mutation check confirmed it fails on a broken assertion and on an injected engine error.

| # | Criterion | Label | Evidence / how to check manually |
|---|---|---|---|
| 1 | Project opens without errors | AUTOMATED | `--headless --import` has no errors. Opening the editor UI: MANUAL (user). |
| 2 | Main scene launches correctly | AUTOMATED + RUN | The smoke test instantiates `main.tscn`. A 130 s windowed run and the exported exe (600 frames) both had 0 errors. |
| 3 | Player spawns at the marker | AUTOMATED | Smoke test: horizontal offset to `PlayerSpawn` < 0.01 m, rests on ground, no sinking. |
| 4 | WASD movement, camera-relative | AUTOMATED (logic) + MANUAL (user) | Math test: forward is rotated by look yaw; diagonal length is 1. Manual: turn the camera, press W, and the player moves where the camera looks. |
| 5 | Walk and run independent | AUTOMATED + MANUAL (user) | Speeds 1.8 < 3.5 < 6.5; smoke test reaches RUNNING. Manual: W walks, Shift+W runs (F3 shows the state). |
| 6 | Crouch changes collision; cannot stand under low ceiling | AUTOMATED | Smoke test: capsule 1.8 → 1.1 m; stays crouched under the crawl roof after release; stands automatically after walking out; cannot jump while crouched. |
| 7 | Jump and gravity; no airborne re-jump | AUTOMATED | Smoke test: one jump, apex 0.6–1.0 m, a mid-air re-press is ignored, exactly one landing. Math test: jump rules. |
| 8 | Airborne movement | AUTOMATED (logic) + MANUAL (user) | 30% air control and fall cap are tested in math. Manual: jump while running and steer; the arc should bend only slightly. |
| 9 | Collision, no tunnelling, no sinking, stairs/ramp | AUTOMATED (wall, ground) + MANUAL (user) (stairs, ramp, edges) | Smoke test: running at 6.5 m/s stops at z = −10.88 against a face at −11.25 (radius 0.35). Manual: walk up the ramp (blue, west) and the staircase (far west), walk off ledges, rub along walls in the corridor. |
| 10 | Mouse camera; sensitivity applies | AUTOMATED (math) + MANUAL (user) | Look math tests direction, wrap and no drift. Manual: move the mouse; change `mouse_sensitivity` in `camera_config.tres` and feel the difference. |
| 11 | Pitch limits hold | AUTOMATED + MANUAL (user) | Clamped to exactly −70°/+60°. Manual: look fully up and down. |
| 12 | Camera does not clip walls (incl. thin wall) | MANUAL (user) | Back the camera into the thin pale wall (north-west of spawn), the corridor walls and the room interior. Watch for brief clipping during fast turns (see known issues). |
| 13 | Aim changes camera position/FOV smoothly | AUTOMATED (blend endpoints) + MANUAL (user) | Manual: hold RMB; the camera eases closer and the FOV narrows, then releases smoothly. |
| 14 | Aim while moving and stationary | AUTOMATED (state layer) + MANUAL (user) | Aiming is valid in all 6 locomotion states (test). Manual: hold RMB standing, walking, running, crouched and mid-jump; the character faces the camera direction. |
| 15 | Escape releases mouse, click recaptures | MANUAL (user) | Press Escape and the cursor appears with look ignored; click in the window and it is captured again. Alt-tab should also release it. |
| 16 | State transitions correct | AUTOMATED + MANUAL (user) | Resolver and state machine tests, plus the smoke test saw RUNNING/JUMPING/FALLING/CROUCHING/IDLE. Manual: watch F3 while playing. |
| 17 | No recurring errors/warnings over ≥ 2 min | RUN | 130 s windowed run with scripted run/walk/crouch/aim/jump: 0 errors, 0 warnings from game code. The only output is Godot's one-time startup notice that it switched this Intel driver to ANGLE (engine-level, see §10). |
| 18 | Performance budget | RUN (measured) + MANUAL (user) for feel | See §10: 30 FPS sustained, ≤ 36 draw calls, about 221 MB process RAM. |

## 8. Files and commits
All files are new (empty workspace). Godot also generated a `.uid` file next to each script; these are committed, as Godot 4.4+ recommends.
- Root: `project.godot`, `export_presets.cfg`, `CLAUDE.md`, `.gitignore`, `.gitattributes`
- Scenes: `scenes/main/main.tscn`, `scenes/player/player.tscn`, `scenes/environment/test_level.tscn`, `scenes/ui/hud.tscn`, `scenes/ui/debug_overlay.tscn`
- Scripts: `scripts/core/debug_log.gd`; `scripts/input/{input_actions,intent_source,local_input_source,look_input,mouse_capture_controller}.gd`; `scripts/player/{player,player_intent,player_movement_config,camera_config,camera_rig,movement_math,locomotion_state}.gd`; `scripts/player/components/{player_movement,player_crouch,locomotion_state_machine}.gd`; `scripts/game/{game_manager,player_spawner}.gd`; `scripts/ui/debug_overlay.gd`; `scripts/utilities/{level_block,look_math}.gd`
- Resources: `resources/configuration/{player_movement_config,camera_config}.tres`; `assets/materials/*.tres` (9 shared materials)
- Tests: `tests/{run_all,test_case,scripted_intent_source,test_configs,test_state_resolver,test_movement_math,test_look_and_camera,test_smoke,perf_probe}.gd`
- Docs: `docs/{PROJECT_ARCHITECTURE,DEVELOPMENT_ROADMAP,PHASE_1_HANDOFF}.md`

Largest scripts: `tests/test_smoke.gd` (109 lines) and `scripts/player/player.gd` (101). All scripts are well under the ~200-line target; 1441 lines in total.

Commits:
```
e11229d Initial commit: Godot .gitignore and line-ending attributes
09d47d5 Phase 1 (1A-1C): foundation, movement, camera and aiming
909866d Phase 1 (1D): headless test suite and performance probe
(next)  Phase 1: handoff document
```
**Deviation from the checkpoint workflow:** 1A–1C were written in one pass and then verified together, rather than verified and committed one by one. Midway through Section 0, the permission classifier blocked running the downloaded Godot binary, so I wrote the code while blocked. Godot became runnable later in the session, and every check was then run against the complete code. The commit messages state what was verified.

## 9. Known issues and limitations
- ~~No generic step-up~~: resolved in Phase 1.1 (see the closeout section).
- **Spring arms update in the physics step** (an engine detail of `SpringArm3D`), while the rig moves every rendered frame. Because the render cap equals the physics rate (30), the arm collision result can trail the pivot by up to one tick. If the camera briefly clips a wall corner during fast turns, report it and the arm check can be replaced by a manual shape cast in `_process`.
- **Spring arm length recovers instantly** when an obstruction clears (no ease-out). Follow and aim transitions are smoothed.
- ~~Crouch is hold-only~~: toggle option added in Phase 1.1 (`crouch_is_toggle`, default off).
- The staircase steps are visual-only, so the feet appear to float up to 0.2 m above a tread's back edge.
- No animations or character model (capsule plus a dark facing marker), as specified.
- `tests/perf_probe.gd` stays in `tests/` (excluded from export) as a reusable tool. It is not part of `run_all`.

## 10. Performance observations
Measured on the dev machine (Celeron N4500, Intel UHD) with `tests/perf_probe.gd`, a 130 s windowed run at 1280×720 with scripted run/walk/crouch/aim/jump and a sweeping camera:

| Item | Target | Observed |
|---|---|---|
| Frame rate | stable 30 | **30.0 FPS in every 5 s sample from t = 15 s to 130 s** |
| Draw calls | < ~150 | **5–36** (max 36) |
| Process RAM | < ~600 MB | **≈ 221 MB working set / 190 MB private** (Task Manager equivalent); Godot static memory 69 MB |
| Object count | (stable) | 1754 → 1759, then flat (no leak) |

Notes:
- **Startup stall:** the first sample arrived at t = 10.4 s, reading 1 FPS, so the first frames take several seconds. This is most likely first-run shader compilation on ANGLE. After that, frame rate was flat. Worth re-checking on a second launch (shader cache warm) during manual testing.
- **ANGLE:** Godot detects this Intel driver's OpenGL as low quality and runs the Compatibility renderer through ANGLE (Direct3D 11). This is automatic and engine-level. If it ever causes problems, `rendering/gl_compatibility/driver.windows` can force a backend.
- The editor, Claude Code and the game running together were not measured as one load. FPS while the editor is also open: MANUAL (user).

## 11. How to launch
From Git Bash in the project root (`G=/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe`):
- **Editor:** double-click `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe`, choose Import, pick `C:\Users\Bhuvanesh\OperationFrontline\project.godot`, then press F5. Or run `$G --path . -e`.
- **Play from the command line:** `$G --path .`
- **Tests:** `$G --headless --path . --script res://tests/run_all.gd` (exit code 0 means everything passed). Run `$G --headless --path . --import` first after adding new `class_name` scripts.
- **Performance probe:** `$G --path . --script res://tests/perf_probe.gd -- --seconds=130`
- **Export:** `$G --headless --path . --export-release "Windows Desktop" build/OperationFrontline.exe`. This was achieved and verified: the exported exe ran 600 frames with exit 0 and no errors. Keep `OperationFrontline.pck` next to the exe (the PCK is not embedded, for faster iteration). `build/` is git-ignored.

**Controls:** WASD move · Shift run · Ctrl or C crouch (hold) · Space jump · RMB aim (hold) · mouse look · Esc release mouse · click recapture · F3 debug overlay.

**Manual test route (about 5 minutes):** press F3 first so you can watch the state.
1. Spawn: you face north. The camera is behind your right shoulder and the cursor is hidden.
2. Walk and run around. Diagonals should not feel faster. Release keys and you should slide briefly to a stop rather than snap.
3. Obstacle row (north): jump onto the 0.3 m and 0.5 m blocks; the 1.0 m and higher blocks should stop you. Press Space repeatedly mid-air: no double jump.
4. Thin pale wall (north-west) and corridor (north-east, between grey walls): swing the camera into the walls. It should pull in and not show through.
5. Red crawl gap (east, slightly south of spawn): hold Ctrl or C to go under it. Release Ctrl while inside and you should stay crouched; walk out and you should stand up.
6. Blue ramp and staircase (west): walk up and down both; there should be no bouncing at the top or bottom edges.
7. Room (north-east, door facing south): enter it; the camera should stay inside the room.
8. Hold RMB standing, walking, running, crouched and mid-jump: the camera eases in, the character faces the crosshair, and look is slower.
9. Press Escape: the cursor appears and mouse look stops. Click: captured again. Alt-tab away and back.
10. Watch the F3 FPS during all of this. It should hold around 30.

## 12. Readiness for Phase 2
**Architecturally ready for Phase 2**, pending the user's manual pass. All automated and run checks pass and the Windows export works. The items still open are the MANUAL (user) checks in §7: feel, camera clipping, aim visuals, mouse capture and FPS with the editor open. If any of them fails, it should be fixed in Phase 1 before Phase 2 is authorised.

Planner decisions requested:
1. Whether to add generic step-up for small ledges (currently ramp colliders for stairs, and jumping for 0.3 m).
2. Whether to replace the spring-arm collision with a per-frame shape cast, if manual testing shows clipping during fast turns.
3. Whether to add a crouch toggle option.

Suggested next phase: **Phase 2: weapon system and shooting** (see `docs/DEVELOPMENT_ROADMAP.md`). Phase 2 is not started.

---

## Phase 1.1 closeout

Planner-authorised fix-and-measure pass. One commit per task. `tests/run_all.gd` was green after every task: 7 files, 113 checks.

### Task 1: Generic step-up (done)
- `PlayerMovement._try_step_up()` plus `PlayerMovementConfig.max_step_height` (0.35 m). No other tuning values were needed. See architecture §3.
- Only grounded and not rising. The trigger is a wall-like contact (steeper than the 46° floor angle). Headroom is checked for the *current* capsule. The top must be walkable. Uses only intent and body state.
- Test fixture added to the level: a 0.3 m step under a 2.0 m ceiling (east of the corridor).
- AUTOMATED (`tests/test_step_up.gd`, 9 checks):
  - The 0.3 m step is walked onto without jumping.
  - The 0.5 m block still blocks.
  - No step-up while airborne, and the player steps up once grounded again.
  - Standing is blocked by headroom; crouched steps up where the crouched capsule fits.
  - The ramp still reaches its 2.73 m platform and the staircase its 1.2 m landing.
  - The existing smoke test still passes.
- Mutation checks: disabling step-up, or removing the grounded condition, makes the test fail.
- The lift settles over about 3 ticks (the capsule rides the ledge edge), smoothed by interpolation. Visual smoothness: MANUAL (user).

### Task 2: Crouch toggle (done)
- `PlayerMovementConfig.crouch_is_toggle` (default `false`). `LocalInputSource.resolve_crouch()` turns presses into `wants_crouch`; movement code is unchanged and unaware of the mode. The headroom rule still applies.
- AUTOMATED (`tests/test_crouch_input.gd`, 6 checks): default is hold; the hold sequence follows the key; toggle press/hold/release/press flips correctly. Playing with toggle on: MANUAL (user), set the flag in `player_movement_config.tres`.

### Task 3: Startup stall (measured; no code change)
Measured with `tests/startup_measure.sh` (Godot's `--print-fps`, timestamped from launch, 30 s per run). Cold means `%APPDATA%\Godot\app_userdata\Operation Frontline\shader_cache` was deleted first.

| Run | Cache | Launch → first FPS report | After that |
|---|---|---|---|
| Editor binary (`--path .`) | cold | 23.4 s | 30 FPS in every report |
| Editor binary | warm | 4.4 s | 30 FPS, regular |
| Exported exe | cold | 23.3 s | 30 FPS in every report |
| Exported exe | warm | 5.9 s | 30 FPS, regular |

- **Cause:** one-time shader compilation, of Godot's built-in GLES3 shaders and ANGLE's translation of them to Direct3D 11 (cached in `shader_cache/` subfolders and `shader_cache/EGL`). The roughly 19 s happens **before the first frame**, so it lands during load, not play. After the cache is written, startup is about 4–6 s.
- **No warm-up added.** All 9 shared materials differ only in albedo colour, so they compile to a single scene shader, and it is already compiled before the first frame. A per-material warm-up in `GameManager` would add code without removing any cost. Per the planner's rule, this is documented and no workaround was added.
- Caveat: in the cold runs the FPS lines arrived at irregular intervals for about 25 s, though every line reported 30 FPS. The most likely cause is the timestamping shell pipe being delayed while the shader cache was written to disk (the warm runs are regular). This was not proven.
- Exported players get the same cold cost on their first launch only. This is a candidate for a "compiling shaders" loading screen in Phase 11 (UI), not a Phase 1 item.

### Task 4: Performance headroom (measurement only)
`perf_probe.gd --seconds=60 --uncapped`: max_fps 0 and vsync off **at runtime only**. `project.godot` was never modified and still has `max_fps=30`, which `git diff` confirms. Same scripted run/walk/crouch/aim/jump route.

| Metric (after a 5 s warm-up) | Value |
|---|---|
| Average FPS | **261.8** (5 s samples: 229–279) |
| Average frame time | **3.82 ms** (budget at 30 FPS: 33.3 ms, about 8.7× headroom) |
| Worst frame time | **60 ms** (isolated spike; a 12 s check run saw one 84 ms frame) |
| Physics step time (`TIME_PHYSICS_PROCESS`) | **avg 1.10 ms, max 3.19 ms** |
| Draw calls | ≤ 38 |
| Errors / warnings | 0 / 0 |

- Physics step time **is** reportable via Godot's monitors in a windowed run (shown above). The `TIME_PROCESS` monitor was dropped from the probe because it read higher than the whole frame time, so it is not a reliable per-frame figure.
- The isolated 60–85 ms spikes were not investigated. They are most likely OS scheduling on the 2-core CPU. At the 30 FPS cap, the capped 130 s run held 30 FPS in every 5 s sample. Worth watching in the Phase 4–6 20-player tests.
- Frame times use millisecond-resolution timestamps.

### Task 5: Camera wall check (conditional)
**Skipped: the user reported no clipping.** After the 1.1 tasks, the user played the exported build: the thin wall, the corridor and the room interior, including fast turns. They saw no camera clipping. Per the planner's condition, the spring-arm implementation stays. The one-tick (about 33 ms) trailing remains documented as a known limitation in §9, to be revisited if it shows up in later maps.

### Phase 1.1 commits
```
37a5245 Phase 1.1 task 1: generic step-up for small ledges
fdf0a18 Phase 1.1 task 2: crouch toggle option (crouch_is_toggle, default off)
08a6544 Phase 1.1 task 3: startup stall measurement (no code change)
38aace9 Phase 1.1 task 4: headroom measurement (perf_probe --uncapped)
(next)  Phase 1.1: closeout section in handoff
```

### Still MANUAL (user)
Acceptance labels from §7 are unchanged. Still needing a human: movement feel, camera clipping (item 12), aim visuals, mouse capture/release, ramp/stairs feel, FPS with the editor open. New in 1.1: step-up smoothness on the 0.3 m step and the ceiling fixture, and playing with `crouch_is_toggle = true`.

### User playtest (exported build, after Phase 1.1)
The user played the full route in §11 and reported **every check passing**. That covered movement, run, jump, the step-up on the 0.3 m block (0.5 m blocks), crouch and crawl-gap headroom, ramp and stairs, the room, aiming, mouse release/recapture, and FPS (the F3 overlay showed 30). They saw **no camera clipping**.
Per the planner's rule, the §7 acceptance labels are unchanged. This note records that the MANUAL (user) items were checked by the user and passed.

**Observation for the planner (not a defect): the aim point shifts slightly when aiming in.** Aiming does not change the look angles. The camera moves 1.9 m closer along the view axis, which does not shift what is under the crosshair, and 0.15 m further right (`normal_shoulder_offset` 0.6 → `aim_shoulder_offset` 0.75), which does. Nearby surfaces therefore move a few pixels relative to the crosshair (about 8 px on a wall corner a few metres away); far targets barely move. Options:
1. Keep it. This is standard over-the-shoulder behaviour, and in Phase 2 shots should use a camera ray through the crosshair so they hit what the crosshair shows.
2. Set `aim_shoulder_offset = 0.6` in `camera_config.tres` (a config change only). Aim-in then becomes a pure zoom with no shift, but the character covers slightly more of the screen.
No change was made; this is a feel decision for the planner.
