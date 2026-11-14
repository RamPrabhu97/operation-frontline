# Phase 2 Handoff — Weapon System and Shooting Mechanics

Date: 2026-11-14 · Status: **implemented; automated and run checks green; feel/visual items await manual testing**

## 1. Project location
`C:\Users\Bhuvanesh\OperationFrontline` (git repo, branch `main`, no remote).

## 2. Godot version
**4.7.2-stable** (official, standard build, `ed1daf0bf`), unchanged since Phase 1.
- Editor: `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe`
- Console/CLI: `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`

## 3. Rendering and runtime configuration
Unchanged from Phase 1, as the planner decided: Compatibility renderer (through ANGLE on this Intel driver), 1280×720, `max_fps = 30`, vsync on, physics 30 Hz Jolt with interpolation, one directional light without shadows, no post-processing. The camera config is unchanged (`aim_shoulder_offset` still 0.75).

New in Phase 2: `fire` (LMB), `reload` (R), `weapon_primary` (1), `weapon_secondary` (2) in the InputMap. Note that LMB is bound to both `fire` and `capture_mouse`; see §6 for why the recapture click never fires.

## 4. Final folder structure
Full tree in `docs/PROJECT_ARCHITECTURE.md` §1. New in Phase 2:
- `scripts/weapons/`: definition, inventory, controller, events, spread, shot request/validator/resolver/result
- `scripts/effects/`: `ShotEffects` and `ShotEffectsConfig`
- `scripts/player/components/player_weapons.gd`, `scripts/player/weapon_visual.gd`, `scripts/ui/ammo_hud.gd`, `scripts/utilities/shooting_target.gd`
- `resources/weapons/{rifle,pistol}.tres`, `resources/configuration/shot_effects_config.tres`
- `scenes/environment/shooting_target.tscn`

Deviation: the roadmap named `scripts/combat/`, but it was not created. Everything in this phase is weapon logic, and health/damage (the "combat" part) is Phase 3.

## 5. Architecture summary
Full design: `docs/PROJECT_ARCHITECTURE.md` §11.
- **Same pipeline as movement.** `LocalInputSource` adds `wants_fire` (held), `wants_reload` (edge), `requested_weapon_slot` (edge) and the crosshair ray (`aim_origin`/`aim_direction` from the camera) to the `PlayerIntent`. `Player.simulate()` runs movement, then locomotion state, then `PlayerWeapons.step()`.
- **Rules are node-free.** `WeaponController.step(intent, delta)` mutates only `WeaponInventory` and returns `WeaponEvent`s. Timing advances by the simulation `delta` only: no `Timer` nodes, no wall clock.
- **Server-authoritative shape.** The intent only says "wants to fire". The controller decides whether a shot happens, and `ShotResolver` decides what it hit. `Player.resolve_shot(request)` is the single entry point a server will call.
- **Shot resolution:** validate the request, apply deterministic spread (seeded from `peer_id` and `shot_index`), cast the crosshair ray to get the aim point, then check the muzzle path from the body transform. Resolution runs inside the physics step.
- **Damage is data only.** `ShotResult.damage` is carried and never applied. `GameManager._dispatch_hit()` is the one place Phase 3 will apply it.
- **Presentation listens only.** `ShotEffects`, `WeaponVisual` and `AmmoHud` react to `shot_resolved`/`weapon_event` and never decide anything.

## 6. Implemented features
- **Weapons (data-driven):**
  - Rifle: AUTO, 600 RPM, 30/90 ammo, reload 2.0 s, switch 0.5 s, range 100 m, spread hip 1.5° / aim 0.25° / moving +1.0°.
  - Pistol: SEMI, 300 RPM, 12/48 ammo, reload 1.4 s, switch 0.4 s, range 60 m, spread hip 1.0° / aim 0.3° / moving +0.75°.
  - All of these values are in `.tres` files.
- **Rules:**
  - Fire rate uses an accumulated cooldown (exact average, at most one shot per step, 1800 RPM cap).
  - SEMI fires on a fresh press; AUTO fires while held.
  - `DRY_FIRE` once per press on an empty magazine. There is no auto-reload; you must press R.
  - Reload moves ammo when it completes. It is rejected when the magazine is full or the reserve is 0, and a switch cancels it.
  - Switch time is enforced; ammo is kept per weapon.
  - Firing and reloading are allowed in every locomotion state, with or without aiming.
- **Shot resolution:** two-step crosshair-ray plus muzzle check; shooter excluded; validator rejects an unknown weapon, a non-finite or non-normalised direction, or an aim origin too far from the eye (tolerance formula in architecture §11).
- **Input:**
  - Fire, reload, 1/2 slot keys.
  - The aim ray is the real camera forward (`CameraRig.get_aim_origin/get_aim_direction`).
  - Fire is ignored while the mouse is released. A press that started then (including the recapture click) stays blocked until the button is released: `LocalInputSource.resolve_fire()`.
- **Presentation:**
  - Pooled tracers: 16 thin boxes, unshaded, 0.05 s.
  - Impact markers: 16 dark squares on the surface normal, 1.5 s.
  - Placeholder weapon box on the player, hidden while switching.
  - Ammo HUD (bottom-right): weapon name, `mag / reserve`, `RELOADING`.
  - No particles, no camera recoil, no sound. The crosshair is unchanged (no dynamic spread indicator, which was optional).
- **Test level:** a shooting lane with targets at about 11/25/50 m, a small target, and a cover target behind a low wall. `ShootingTarget` counts hits and flashes; it has no health.

## 7. Acceptance results
Labels: **AUTOMATED** = headless script, **RUN** = launched windowed and observed/measured, **MANUAL (user)** = needs a human, **NOT TESTED** = with a reason.
Automated suite: `tests/run_all.gd`, **11/11 files, 223 checks passing** (Phase 1: 113 checks; Phase 2 added test_weapon_rules 33, test_spread 11, test_shots 29, test_presentation 33, plus 4 checks in existing files). Mutation checks: removing the muzzle check, the shooter exclusion or the recapture blocking each makes the suite fail. A rate-accumulator bug in 2A was caught by the rate tests.

| # | Criterion | Label | Evidence / how to check manually |
|---|---|---|---|
| 1 | Project opens, earlier tests pass | AUTOMATED | `--import` clean; run_all 11/11, 223 checks. Opening the editor UI: MANUAL (user). |
| 2 | Auto holds fire, semi needs a fresh press | AUTOMATED + MANUAL (feel) | test_weapon_rules edge cases; test_presentation in the real scene: pistol held for 10 ticks fires 1 shot, 4 presses fire 4. |
| 3 | Fire rate matches over time | AUTOMATED | 300 ticks: rifle 100 shots, pistol 50; 700 RPM gives about 117 in 10 s; 1800 RPM cap. |
| 4 | Ammo decrements, dry fire, HUD matches | AUTOMATED | One DRY_FIRE per press; HUD text equals the inventory after every step (start, firing, empty, reload, pistol, switch back). |
| 5 | Reload timing, partial reload, cancel by switch | AUTOMATED | 60 ticks for the rifle; ammo moves at completion; partial from a low reserve; switching cancels without changing ammo; HUD shows RELOADING then 30 / 60. |
| 6 | Switching with persistent ammo | AUTOMATED | 12/15-tick switches; fire and reload blocked; rifle back at 30 / 60 after pistol use; visual hidden while switching. |
| 7 | Shots hit what the crosshair shows at 10/25/50 m (incl. aiming) | AUTOMATED (geometry) + MANUAL (visual) | test_shots hits each lane target and the small target from a camera-like origin. test_presentation confirms the real aim ray equals the camera forward (screen centre). Visual match of impacts and crosshair: MANUAL. |
| 8 | No shots through nearby walls | AUTOMATED | Muzzle-blocked shot hits the thin wall; low wall takes low shots at the cover target. |
| 9 | Spread tighter aiming, wider moving, deterministic | AUTOMATED | test_spread: same seed gives the same direction, output stays inside the cone, seeds differ; aim < hip, moving > still. |
| 10 | Invalid requests rejected | AUTOMATED | Unknown weapon, NaN direction, non-normalised direction, origin 40 m away. |
| 11 | Fire in all locomotion states, movement/aim unaffected | AUTOMATED (standing, crouched, airborne, running, aiming) + RUN (walking) | test_shots fires in each. Walking: the perf probe fires through walk phases with 0 errors, but it does not assert acceptance per shot. Movement tests unchanged and green. |
| 12 | Recapture click does not fire | AUTOMATED (logic) + MANUAL (user) | `resolve_fire` sequences: click while released, then held after capture, never fires; Escape while holding stops fire. The real `LocalInputSource` with the mouse released and fire held gives no fire. A real click: MANUAL. |
| 13 | No allocation growth; pools reuse | AUTOMATED + RUN | Pools stay at 16 + 16 after 30 shots; OBJECT_COUNT does not grow over 60 firing ticks. Run: 1899 → 1905 in the first ~50 s, then flat through about 450 more shots. |
| 14 | Performance under auto-fire | RUN | §10: 30.0 FPS in every sample, ≤ 63 draw calls, 188 MB working set; uncapped avg 4.39 ms per frame. |
| 15 | No recurring errors over 2 min with firing | RUN | Three windowed 130 s `--fire` runs (about 650 shots each): 0 errors, 0 warnings. |
| 16 | Docs complete; no damage/health logic | AUTOMATED + this doc | test_shots scans `scripts/` for health or damage-application code: none. Architecture §11, this handoff, CLAUDE.md and the roadmap are updated. |

## 8. Files and commits
New scripts (all under 200 lines; the largest are `tests/test_weapon_rules.gd` 199, `tests/test_shots.gd` 194, `tests/test_presentation.gd` 195, `scripts/player/player.gd` 143):
- `scripts/weapons/{weapon_definition,weapon_inventory,weapon_controller,weapon_event,spread_math,shot_request,shot_validator,shot_resolver,shot_result}.gd`
- `scripts/player/components/player_weapons.gd`, `scripts/player/weapon_visual.gd`, `scripts/effects/{shot_effects,shot_effects_config}.gd`, `scripts/ui/ammo_hud.gd`, `scripts/utilities/shooting_target.gd`
- `resources/weapons/{rifle,pistol}.tres`, `resources/configuration/shot_effects_config.tres`
- `assets/materials/{target,target_flash,tracer,impact,weapon}.tres` (14 shared materials in total)
- `scenes/environment/shooting_target.tscn`
- Tests: `tests/{test_weapon_rules,test_spread,test_shots,test_presentation}.gd`; `perf_probe.gd` gained `--fire`

Changed: `player.gd`, `player_intent.gd`, `local_input_source.gd`, `input_actions.gd`, `camera_rig.gd`, `camera_config.gd` (+`max_aim_origin_distance()`), `game_manager.gd`, `level_block.gd`, `player.tscn`, `main.tscn`, `hud.tscn`, `test_level.tscn`, `project.godot` (input map), `scripted_intent_source.gd`, `run_all.gd`.

Per-checkpoint commits:
```
19c1f6d Phase 2 checkpoint 2A: weapon data and simulation
737dddd Phase 2 checkpoint 2B: shot request, validation, resolution, targets
4183629 Phase 2 checkpoint 2C: input, presentation and HUD
(next)  Phase 2 checkpoint 2D: performance, test hardening, docs, handoff
```

## 9. Known issues and limitations
- ~~**The placeholder weapon is mostly hidden from the default camera.**~~ Resolved in Phase 2.1 task 4 (visual-only offset). Original note: The muzzle offset (x 0.25 m) is inside the capsule radius (0.35 m) on purpose, so the muzzle stays inside the body silhouette for the wall checks. The box therefore pokes forward out of the capsule's front and is hard to see from behind the shoulder. It is visible from the side. If it should read better, a purely visual offset could be added (the visual is never a ray origin). Planner decision 3.
- ~~**One intermittent test failure, cause not confirmed.**~~ Resolved in Phase 2.1 task 1: the real cause was found and fixed (see the closeout). Original note: Early in 2D, `test_presentation` failed once in about 18 runs, and its failure lines were not captured. The likely cause was three checks that counted physics ticks while effect lifetimes run on `_process` time; a physics catch-up burst on this 2-core CPU breaks that assumption. Those checks now wait on rendered-frame time. Before the change, the unmodified test then passed 14 runs in a row. After the change it passed 6 sequential runs and 6 more with three suites running in parallel (CPU contention). Because the original failure never reproduced, the fix is unconfirmed; please report any recurrence.
- ~~**Tracer duration of 0.05 s is 1–2 frames at 30 FPS.**~~ Now 0.10 s (Phase 2.1 task 2). Original note: It may read as a flicker; whether that is readable is a MANUAL item (the value is config).
- **Aim ray is the camera as last rendered** (read at the physics tick). At 30 FPS = 30 Hz this is at most one frame old.
- **Small object-count rise at start** (+6 over the first ~50 s, then flat under continuous fire). It does not scale with shots, so it is engine warm-up, not a leak.
- ~~No auto-reload on dry fire~~ (added in Phase 2.1 task 3). No input buffering for a SEMI press during cooldown (the press is dropped).
- **Hip fire at 50 m with the rifle** has a cone radius of about 1.3 m, so it can miss the 50 m target even with the crosshair on it. That is the configured spread, not a bug; aimed (0.25°) it is about 0.2 m.
- `perf_probe --fire` refills the reserve when it runs dry (probe only, so the 2-minute run keeps firing). Game code never does this.

## 10. Performance observations
Dev machine (Celeron N4500, Intel UHD via ANGLE), `tests/perf_probe.gd --fire`: scripted run/walk/crouch/aim/jump with a sweeping camera, rifle held continuously (reloading when empty), and 5 s of pistol taps in every 20 s.

| Item | Target | Capped (max_fps 30), 130 s | Phase 1 reference |
|---|---|---|---|
| Frame rate | stable 30 | **30.0 in every 5 s sample** (avg and min 30.0); worst frame 35 ms | 30.0 |
| Draw calls | < ~150 | **≤ 63** (tracers and impacts add a handful) | ≤ 36 |
| Process RAM | < ~600 MB | **188 MB working set / 162 MB private**, flat at t = 25/50/70 s; Godot static 71.1 MB | 221 MB / 69 MB |
| Object count | stable | 1899 → 1905, then flat | 1754 → 1759 |
| Shots fired | | 647–651 per run | |
| Errors / warnings | 0 | 0 / 0 | 0 / 0 |

Uncapped headroom (`--fire --uncapped`, 130 s, max_fps 0 and vsync off at runtime only; project.godot untouched):

| Metric (after 5 s warm-up) | Phase 2 with fire | Phase 1.1 without fire |
|---|---|---|
| Average FPS | **227.6** (5 s samples 181–263) | 261.8 |
| Average frame time | **4.39 ms** (about 7.6× headroom against 33.3 ms) | 3.82 ms |
| Worst frame time | **11 ms** | 60 ms (isolated spike) |
| Physics step | **avg 1.89 ms, max 4.00 ms** | avg 1.10, max 3.19 ms |
| Draw calls | ≤ 62 | ≤ 38 |

Continuous fire costs about 0.6 ms per frame, mostly in the physics step (up to three ray casts per shot). The RAM figure is lower than Phase 1's 221 MB; that is probably run-to-run variance in OS working-set accounting, not a real improvement.
FPS with the editor open: MANUAL (user).

## 11. How to launch
From Git Bash in the project root (`G=/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe`):
- Play: `$G --path .` · Editor: `$G --path . -e`
- Tests: `$G --headless --path . --script res://tests/run_all.gd` (exit 0 = pass)
- Perf (capped, firing): `$G --path . --script res://tests/perf_probe.gd -- --seconds=130 --fire` · headroom: add `--uncapped`
- Export: `$G --headless --path . --export-release "Windows Desktop" build/OperationFrontline.exe`. Re-exported at the end of 2D: the exe ran 300 frames (`--quit-after 300`), exit 0, no errors (RUN). Keep the `.pck` next to the exe.

**Controls:** WASD move · Shift run · Ctrl/C crouch · Space jump · RMB aim · **LMB fire · R reload · 1 rifle · 2 pistol** · Esc release mouse · click recapture · F3 debug overlay.

**Manual test route (about 5 minutes).** Use a USB mouse: on a laptop touchpad, Windows ignores pointer movement while a key is held, so you cannot turn while moving.
1. Spawn and press F3. Bottom-right should read **Rifle, 30 / 90**.
2. Shooting lane: find the orange targets and the low grey wall. Hold LMB at the ~11 m target: rapid fire; the target flashes yellow on each hit; dark impact squares stay for about 1.5 s; thin tracers flick from the weapon. Check that the impacts land under the crosshair.
3. Repeat at the ~25 m and ~50 m targets and the small target: once from the hip and once holding RMB. Aimed shots should group tightly; hip shots spread more, and more again while moving.
4. Cover target: aim at its top over the low wall (hits the target), then at the part behind the wall (impacts on the wall).
5. Empty the magazine. On the next press with 0 rounds, RELOADING appears by itself (auto-reload) for 2 s, then 30 / 60. R also reloads a part-empty magazine.
6. Press 2: the weapon box disappears briefly and the HUD shows Pistol 12 / 48. Holding LMB fires once; each click fires once. Press 1 mid-reload: the reload is cancelled and the rifle ammo is as you left it.
7. Stand close to the thin pale wall with its edge just beside you, and aim past the edge at something far. Shots should hit the wall, not pass through it.
8. Fire while walking, running, crouched, jumping and aiming. Movement should feel exactly as before.
9. Press Escape and click LMB to recapture: **no shot**. Keep holding after the capture: still no shot until you release and press again.
10. Throughout, F3 FPS should hold around 30. Also judge: tracer readability (0.10 s), impact visibility, reload/switch timing feel, and whether the HUD is readable.

## 12. Readiness for Phase 3
**Phase 2 is complete and ready for review.** The open items are the MANUAL (user) checks in §7 and §11: feel, visual crosshair/impact match, tracer readability, the real recapture click, and FPS with the editor open.

Planner decisions (recorded in Phase 2.1):
1. **Tracer duration:** 0.10 s (done, task 2).
2. **Auto-reload on dry fire:** added, `auto_reload_on_dry_fire` default on (done, task 3).
3. **Weapon placeholder visibility:** visual-only offset added (done, task 4).
4. **Dynamic crosshair:** deferred to Phase 11 (UI).
5. **Fire while sprinting:** stays allowed in every state; revisit in Phases 6 and 10.

Phase 3 (health, damage, elimination) is **not started**. The intended hook is `GameManager._dispatch_hit()` with `ShotResult.damage` on the authority.

---

## Phase 2.1 closeout

Planner-authorised closeout, one commit per task. `tests/run_all.gd` was green after every task. Final suite: **13/13 files, 249 checks**.

### Task 1: Flaky test investigation (cause found and fixed)
- **Runs before the fix:** 30 sequential runs of the full suite, each with its full output captured in `tests/logs/` (git-ignored): **28 passed, 2 failed** (runs 08 and 21). Both failures were the same check in `test_presentation`: "tracer of the latest (4th) shot visible". The 10 contention runs were done after the fix, since the cause was already found.
- **Real cause:** `SceneTree.physics_frame` fires *before* nodes run their physics. So when the test resumed after its 10th tick, the 4th shot (fired one tick earlier) had already been aged by at least one `_process` frame, using **real** elapsed time. Any frame longer than the tracer's 50 ms lifetime expired it before the check. That happens with a hitch, or other load on the 2-core CPU; the game exe was also running during some of these runs. The 2D theory ("physics catch-up burst") was wrong, and the 2D change did not fix it.
- **Fix:** the aging logic moved into `ShotEffects.advance(delta)`, which `_process` calls. `test_presentation` disables the pool's own processing and calls `advance(1/30)` once per physics tick. Every effect-timing check now depends only on tick counts, never on wall-clock time or CPU speed. The real-time wait helper from 2D was removed.
- **Cause confirmed:** with a forced 200 ms stall inserted before the check, the old real-time setup fails with the same message every time, and the fixed one passes.
- **Runs after the fix:** **30/30 sequential, and 10/10 with a second suite running in parallel** (the 10 load suites also passed): 50/50 green.
- **Re-run tool:** `tests/repeat_suite.sh N [parallel]` runs the suite N times, saves every log to `tests/logs/`, and prints a tally.

### Task 2: Tracer duration (done)
- `shot_effects_config.tres`: `tracer_duration` 0.05 → **0.10 s** (about 3 frames at 30 FPS). Config only.
- **Pool size kept at 16.** `test_presentation` samples the most tracers visible at once during sustained rifle fire (600 RPM): **at most 2 of 16**. The pool reuses the oldest tracer and all tracers share one lifetime, so a still-visible tracer is never reused and no enlargement is needed.

### Task 3: Auto-reload on dry fire (done)
- `WeaponDefinition.auto_reload_on_dry_fire` (default `true`; both weapons use the default). This sits with the other per-weapon rules data.
- On the once-per-press `DRY_FIRE`, `WeaponController` also calls the normal reload request. Reserve 0 is therefore a no-op, and a switch cancels the reload like any other.
- AUTOMATED (`tests/test_auto_reload.gd`, 16 checks):
  - Flag on: `DRY_FIRE` and `RELOAD_STARTED` in the same tick; one reload per press; it completes after 60 ticks with 30 rounds moved.
  - Flag off: dry fire only, and R still reloads.
  - Reserve 0: no reload.
  - Semi pistol: a dry press reloads 12.
  - A switch cancels the auto-started reload with no ammo change.
  - Mutation (the call removed) fails 7 checks.
- **Test adjustments:**
  - `test_weapon_rules`' held-empty dry-fire test now uses a manual-reload copy of the rifle.
  - `test_presentation`'s object-count window now ends before the magazine empties (ticks 30–75). The auto-reload now starts inside the old window, and its one-time objects (pending events, the HUD's RELOADING label) showed as +5. Reload cycles do not add objects over time: the 130 s fire runs were flat across about 20 reloads.

### Task 4: Visible weapon placeholder (done)
- `WeaponDefinition.visual_offset` and `visual_rotation_degrees` are presentation only, and only `WeaponVisual` applies them. Both weapons use offset **(0.3, −0.1, −0.1)**: the box sits at x 0.55 m (outside the 0.35 m capsule) and y 1.3 m. Rotation stays at zero. `muzzle_offset` is unchanged, and `PlayerWeapons` never reads the visual fields.
- AUTOMATED (`tests/test_weapon_visual.gd`, 9 checks):
  - The shot start equals body transform × `muzzle_offset`.
  - The drawn box front is more than 0.2 m from the muzzle.
  - Moving `visual_offset` to (2, 1, −1) does not move the shot muzzle.
  - Rifle and pistol boxes sit outside the capsule on the right.
  - The box front is on screen, hip and aimed.
  - Mutation (muzzle += visual_offset) fails it.
- RUN (screenshots from the real camera): aimed, the box is clearly visible lower-right of the body. At hip it is a small dark square right of the capsule: a 0.7 m box seen almost end-on from 3.5 m back is inherently small. Visual quality: MANUAL (user).
- **Known gap:** tracers start at the true muzzle (just inside the body's edge), not at the box tip. When aiming there is a visible gap between the box and where the tracer begins. Fixing it would mean either drawing tracers from the box tip (presentation only, while the shot itself stays at the muzzle) or moving the real muzzle. Both are planner calls, so neither was done.

### Re-export
The Windows build was re-exported after task 4. `OperationFrontline.exe --quit-after 300` exited 0 with no errors (RUN). A 60 s windowed `perf_probe --fire` run held **30.0 FPS** (min 30.0) with ≤ 63 draw calls, 316 shots, and 0 errors/warnings.

### Phase 2.1 commits
```
87f65c5 Phase 2.1 task 1: fix flaky test_presentation (drive effect time explicitly)
832280b Phase 2.1 task 2: tracer lifetime 0.10 s (config only)
37b8ed1 Phase 2.1 task 3: auto-reload on dry fire (WeaponDefinition flag)
80980e4 Phase 2.1 task 4: visible weapon placeholder (visual-only offset)
(next)  Phase 2.1: closeout section in handoff
```

### Suite totals
`run_all`: **13/13 files, 249 checks**:
- configs 28, state resolver 24, movement math 19, crouch input 6
- weapon rules 33, auto-reload 16, spread 11
- look and camera 12, smoke 19, step-up 9
- shots 29, presentation 34, weapon visual 9

Script sizes: `test_presentation.gd` (204 lines) and `test_weapon_rules.gd` (202) are slightly over the ~200 guideline. Every gameplay script is under it.

### Still MANUAL (user)
- Tracer readability at 0.10 s.
- Auto-reload feel.
- How the placeholder looks at hip and aimed, including the gap between box and tracer start.
- Everything still open from §7.

Use a USB mouse; see §11.

### Planner decision requested
1. **Tracer start point:** keep tracers at the true muzzle (accurate shot path, visible gap from the box when aiming), or draw them from the box tip (presentation only; the shot still starts at the muzzle)?

### User playtest (after Phase 2.1)
The user played with a USB mouse and reported **no issues**. This covered shooting, moving while shooting and turning, tracers, auto-reload and the weapon placeholder. An earlier report of being unable to turn while moving was the laptop touchpad: Windows ignores pointer movement while a key is held. It was not a game bug. Per the planner's rule, the §7 acceptance labels are unchanged; this note records that the MANUAL (user) items were checked and passed.
