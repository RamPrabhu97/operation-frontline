# Phase 3 Handoff — Health, Damage and Elimination

Date: 2026-11-17 (Phase 3.1 closeout the same day) · Status: **complete; automated and run checks green; user playtest passed (2026-11-17, exported build, USB mouse, no issues); awaiting planner approval**

Includes the Phase 3 addendum (development standards, basic kill feed, new handoff format) and the Phase 2.2 housekeeping commit (tracers from the weapon tip).

**About test fixtures.** The training dummies, the damage volume and the shooting targets are **test fixtures, not simulated players**. They go through the same damage pipeline a remote player will (`DamageSystem`, `Damageable`), so local testing exercises the real code path. No fake players or networking stubs exist. Real multiplayer testing begins in Phase 4+.

---

## Status summary

**Implemented and tested**
- **Health, damage and hit zones:** `HealthState` clamping, overkill clamp, once-per-life elimination; head 2.0 / body 1.0 / legs 0.75 with boundaries as fractions of the current capsule (crouch-aware); rifle 25, pistol 35 (4 rifle or 3 pistol body shots eliminate; rifle headshot 50). AUTOMATED (`test_health`, `test_damage`, using real shots in the level).
- **Damage pipeline:** a single `DamageSystem`, called only from `GameManager._dispatch_hit()` for shots and the `DamageVolume` fixture for hazards. Health changes only in `scripts/combat/`, and no networking code exists. AUTOMATED (`test_damage`, plus the scan in `test_shots`).
- **Dead-player rules:**
  - no movement, fire, reload, switch or aim;
  - grounded, IDLE, and the stance at death is kept;
  - not hittable, and a dead shooter's requests are rejected;
  - damage to the dead is ignored and flagged.

  AUTOMATED (`test_damage`).
- **Respawn after 3.0 s** (exactly 90 ticks) at the spawn marker. Everything is reset: health, both weapons' ammo, rifle equipped, READY, standing, still, IDLE, not aiming, hittable. AUTOMATED (`test_respawn`) and RUN (`--combat`, 4 respawns).
- **Training dummies (fixtures):** they take damage, flash, go down, respawn after 3 s and can be damaged again. AUTOMATED and RUN.
- **Damage volume (fixture):** 20 damage every 0.5 s as "Environment"; it eliminates the player exactly once. AUTOMATED and RUN.
- **Combat HUD:** health number and bar, damage flash, hit marker (hit, head and elimination colours), ELIMINATED with a respawn countdown, TARGET DOWN. AUTOMATED (`test_respawn`) and RUN (screenshots).
- **Held inputs across death and respawn (Phase 3.1):** after respawn, fire, jump, reload, weapon switch and crouch do nothing until released and pressed again; the local crouch toggle is reset; movement and run keep applying. AUTOMATED (`test_respawn_input`, 41 checks, written first and failing on the old code).
- **Basic kill feed:** `You [rifle] Dummy 2`, a headshot marker, `Environment eliminated You` (format changed in Phase 3.1); at most 5 lines, 5 s each. AUTOMATED (`test_kill_feed`) and RUN (screenshot).
- **Tracers from the weapon tip** (Phase 2.2): AUTOMATED (`test_weapon_visual`) and RUN (screenshot).
- **No object growth:** checked over 20 eliminate-respawn cycles and 30 feed events (AUTOMATED), and over a 130 s combat run (RUN).
- **Everything from Phases 1–2:** the full regression suite passes, and the user's Phase 2.1 playtest passed (mouse, no issues).

- **User playtest (MANUAL (user), 2026-11-17, exported build, USB mouse): all fine.** It covered the manual route (§11): how damage, time-to-kill and headshots feel; hit marker, damage flash and kill-feed readability at 30 FPS; dying in the damage volume and respawning; dummies going down and coming back; the held-input check after respawn; Environment eliminated You; and every Playable scenario below.

**Implemented but not manually tested** (automated and run checks pass; a human still needs to check them)
- FPS with the editor open (the playtest used the exported build).

**Not implemented**
- Nothing in Phase 3 scope is missing.

**Deferred to a future phase**
- Teams and friendly fire (Phase 5).
- Score and kill counts (Phase 10).
- Spawn-point selection logic (Phase 5/7; `GameManager.select_spawn_point()` is the hook).
- Server-side hit validation, lag compensation and replicated health (Phases 4–6).
- Kill feed polish, sound and layout; dynamic crosshair (Phase 11).
- Spectating, ragdolls, death animations, health pickups, armour, regeneration, damage falloff, killcam (not scheduled; out of scope).
- Fall damage: the `landed` signal stays unused (not scheduled).

## Playable scenarios (main game, `test_level`, USB mouse)

| System | Where | Do | Expect |
|---|---|---|---|
| Movement | Spawn, then the obstacle row (north) and the ramp/stairs (west) | WASD, Shift, Ctrl/C, Space | As in Phase 1: walk, run, crouch, jump, step onto the 0.3 m block |
| Shooting | Shooting lane (south-west, `LaneStart` at the lane's west end, facing east) | LMB at the orange targets and grey dummies; RMB to aim | Tracers from the weapon tip, impacts under the crosshair, targets flash yellow |
| Reload / switch | Anywhere | Empty the rifle (auto-reload), R on a part-empty magazine, 1/2 | HUD `30 / 90` → RELOADING → `30 / 60`; switching hides the weapon briefly and shows `Pistol 12 / 48` |
| Damage | Shooting lane: Dummy 1 (~11 m), Dummy 2 (~25 m), Dummy 3 (behind the low wall at the east end) | Shoot body, head and legs | The dummy flashes; a white X at the crosshair (red for a head hit); 25 body / 50 head / 18.75 legs |
| Elimination | Same dummies | 4 rifle body shots (or 3 pistol, or 2 rifle headshots) | Yellow X, "TARGET DOWN", the dummy disappears, a feed line `You [rifle] Dummy 2` |
| Respawn (dummy) | Same | Wait 3 s | The dummy reappears at full health and can be hit again |
| Damage to the player | Red square on the ground south-west of spawn (about 6 m west, 12 m south) | Stand on it | Red flash every 0.5 s, health `80 / 100` … `0 / 100`, the bar shrinks |
| Elimination (player) | Same | Stay on it (~2.5 s) | "ELIMINATED / Respawn in 3 … 1"; you can't move, shoot, reload or switch; the camera stays; feed line `Environment eliminated You` |
| Respawn (player) | — | Wait | Back at the spawn point, `100 / 100`, `Rifle 30 / 90`, standing, able to act |
| Held inputs after respawn | Red square | Hold LMB (and Ctrl) while you die and through the respawn | No shot and no crouch after respawn until you release and press again; WASD held keeps walking |
| Kill feed | Top-right | Eliminate several dummies quickly | Up to 5 lines, newest at the bottom, each gone after 5 s; a headshot kill shows `(HS)` |

---

## 1. Project location
`C:\Users\Bhuvanesh\OperationFrontline` (git repo, branch `main`, no remote).

## 2. Godot version
**4.7.2-stable** (official, `ed1daf0bf`), unchanged. CLI: `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`.

## 3. Configuration
Unchanged render and physics settings: Compatibility (via ANGLE on this Intel driver), 1280×720, `max_fps = 30`, 30 Hz physics with interpolation, no shadows or post-processing.

New resources:
- `resources/configuration/health_config.tres`: max health 100, respawn 3.0 s, zone boundaries 0.35 / 0.8, multipliers 2.0 / 1.0 / 0.75, hazard 20 every 0.5 s.
- `resources/configuration/combat_hud_config.tres`: flash 0.3 s, hit marker 0.15 s, colours, TARGET DOWN 1.5 s, feed 5 entries × 5 s.
- Pistol `damage_per_shot` 20 → 35.

## 4. Final folder structure
See `docs/PROJECT_ARCHITECTURE.md` §1. New in Phase 3:
- `scripts/combat/`: HealthConfig, HitZone, HitZoneMath, HealthState, DamageEvent, Damageable, DamageSystem, RespawnController.
- `scripts/ui/`: Hud, HealthHud, DamageFlash, HitMarker, CombatMessage, KillFeed, CombatHudConfig.
- `scripts/player/components/player_life.gd`.
- `scripts/utilities/{training_dummy,damage_volume}.gd`.
- `scenes/environment/training_dummy.tscn`.
- `docs/DEVELOPMENT_STANDARDS.md`.

## 5. Architecture summary
Full text: `docs/PROJECT_ARCHITECTURE.md` §12.
- **One authority.** `GameManager` owns one `DamageSystem` and one `RespawnController`. Shots reach the `DamageSystem` only from `_dispatch_hit()`, which applies the zone from the hit height × multiplier. Hazards reach it through `apply_flat()`. A source scan enforces that health changes only inside `scripts/combat/`.
- **Damageable component.** Each damageable entity has a `Damageable` holding `entity_id`, `display_name` and a `HealthState`. The collider maps back to it through one metadata reference set at setup, and a height provider gives crouch-aware zones. Ids: players use their `peer_id`, dummies −101…−103, Environment −1.
- **Simulation time only.** Respawn delays, hazard intervals and HUD/feed lifetimes use `step(delta)`/`advance(delta)`, with no `Timer` nodes. Respawn is exactly 90 ticks.
- **Death.** `Player.simulate()` ignores intents while dead (gravity only, stance kept). The collision layer is cleared, so shots and hazards pass through, and `resolve_shot` rejects a dead shooter.
- **Respawn.** `PlayerSpawner.respawn_player()` reuses the entity and calls `Player.reset_for_respawn()`. `select_spawn_point()` is the single replaceable rule.
- **Presentation.** All pieces are signal-driven `Hud` components; nothing in UI or effects decides anything.
- **Server shape.** A future server calls `DamageSystem.apply_shot` for each validated hit and replicates health and the alive flag; clients only display.

## 6. Implemented features
Covered in the Status summary and the Playable scenarios above. In addition:
- The damage volume is a red 2.5 × 2.5 m pad at (−6, 0, 12).
- The three dummies are at (−14, 0, 23), (0, 0, 24) and (11.2, 0, 14.3), the last behind the low wall.
- `perf_probe --combat` provides the automated combat load.

## 7. Acceptance results
Labels: **AUTOMATED** (headless script), **RUN** (launched windowed and measured or observed), **MANUAL (user)**, **NOT TESTED**.

Suite: `tests/run_all.gd`, **17/17 files, 357 checks**. `tests/repeat_suite.sh 30`: **30/30 passed** (sequential, 40 min). Mutation checks (each made the suite fail as expected): no zone multiplier; dead body kept on its collision layer; dead player simulated normally; no standing reset; respawn timer one tick late; no inventory reset; kill-feed cap removed; the health/RPC scan; the old auto-reload behaviour.

| # | Criterion | Label | Evidence |
|---|---|---|---|
| 1 | Project opens; earlier tests pass | AUTOMATED | `--import` clean; run_all 17/17, 357 checks |
| 2 | Weapon damage and multipliers | AUTOMATED | Real shots: rifle 25 / 50 / 18.75 (body / head / legs), pistol 35; unit tests for every multiplier and the time-to-kill |
| 3 | Hit zones, including crouched | AUTOMATED | Boundaries just below and above each one, standing and crouched; the same absolute height is body standing and head crouched; the player provider uses the current capsule |
| 4 | Clamping and overkill | AUTOMATED | Never below 0 or above max; negative and NaN ignored; overkill applies only what remains, while `amount_requested` is kept |
| 5 | Elimination once; damage to the dead ignored | AUTOMATED | One event from 4 shots; a fifth shot passes through; a forced hit on a dead body is flagged `was_already_dead` and changes nothing |
| 6 | Dummies damage, go down, respawn | AUTOMATED + RUN | Hidden and non-hittable when down; respawn exactly 90 ticks later; hittable again; 29 dummy eliminations in the combat run |
| 7 | Volume damages and eliminates the player | AUTOMATED + RUN | 5 × 20 as Environment, zone NONE, no weapon; one elimination; 4 deaths in the combat run |
| 8 | Dead player can't act or be hit; dead shooter rejected | AUTOMATED | 30 ticks of move/run/jump/fire/aim/reload/switch input change nothing; `shooter_dead`; a ray passes through the body |
| 9 | Respawn restores everything; exact timing | AUTOMATED + RUN | Snapshot at the `respawned` signal: position and yaw, health, ammo [30, 90, 12, 48], rifle READY, standing although crouched at death, IDLE, not aiming, zero velocity, layer restored; exactly 90 ticks |
| 10 | HUD matches the authoritative state | AUTOMATED + RUN | 100 → 80 (0.8 bar) → 0 → 100; flash shown, then gone after 0.3 s; countdown 3 → 2; marker colours; TARGET DOWN; ammo `30 / 90` after respawn; screenshots |
| 11 | No damage code outside the allowed places; no networking | AUTOMATED | `test_shots` scan (mutation-checked) |
| 12 | Performance under combat load | RUN | §10: capped 30.0 FPS in every sample, worst frame 45 ms, ≤ 71 draw calls, 211 MB working set (flat), objects flat; uncapped 189 FPS avg (5.28 ms/frame) |
| 13 | Suite stable: 30 consecutive runs | RUN | **30/30 passed**, 0 failures (`tests/repeat_suite.sh 30`, sequential, 40 min) |
| 14 | 2-minute windowed combat run: 0 errors and warnings | RUN | 130 s `--combat`: 0 errors, 0 warnings (§10) |
| 15 | Docs complete | this file | Architecture §12, development standards, CLAUDE.md, roadmap |
| 16 | Basic kill feed shows eliminations and expires (addendum C) | AUTOMATED + RUN | Lines for the player, a dummy-respawn cycle (headshot) and the volume; cap 5; expiry via `advance()`; flat objects over 30 events; screenshot |

## 8. Files and commits
New and changed files: §4 above. Also changed: `player.gd` (life and respawn), `player_movement` (`step_dead`, `reset`), `player_crouch` (`force_stand`), `locomotion_state_machine` (`reset`), `weapon_inventory` (`reset`), `weapon_controller` (the regression fix), `player_weapons` (`create`), `shot_result` (`rejected`), `shot_validator` (`SHOOTER_DEAD`), `player_spawner` (`respawn_player`), `game_manager`, `hud.tscn`, `player.tscn`, `main.tscn`, `test_level.tscn`.

New tests: `test_health`, `test_damage`, `test_respawn`, `test_kill_feed`, and the shared base `scene_test_case.gd`. Changed: `test_shots` (scan), `test_auto_reload` (regression case), `test_weapon_visual` (tracer tip), `perf_probe` (`--combat`).

Per-checkpoint commits:
```
d3eb716 Phase 2.2: tracer from weapon tip
dbaf6fd docs: development standards (planner addendum A)
f67a4bd Phase 3 checkpoint 3A: health and damage core
8e9047c Phase 3 checkpoint 3B: damageable entities and damage pipeline
8b67ce4 Phase 3 checkpoint 3C: elimination, respawn and feedback
c5d9a73 Phase 3: basic kill feed (addendum C)
(this)  Phase 3 checkpoint 3D: performance, hardening, docs, handoff
```
Order note: the kill feed is committed after 3C, not before, because its required "dummy-respawn cycle" test needs respawn, which 3C introduced.

## 9. Known issues and limitations
- **A regression was found and fixed (addendum D).** It came from Phase 2.1's auto-reload. With the trigger held, the rifle auto-reloaded after the first empty magazine, but after the second it stayed empty until the trigger was released and pressed again. The once-per-press dry-fire flag survived the reload. A shot now ends the "empty spell". A new test reproduces it and fails on the old code (1 reload instead of 2). I found it through the combat probe, not by hand.
- **A respawned player appears in place with no protection.** There is no spawn protection or invulnerability window; that is out of scope.
- ~~The kill-feed weapon tag for hazards is `[hazard]`.~~ Resolved in Phase 3.1: environment kills read `Environment eliminated You`.
- ~~**Holding fire through death and respawn**~~ (resolved and tested in Phase 3.1, task 1). Original note: going by the code (not tested), the AUTO rifle fires on the first live tick, because the inventory reset clears the held-trigger tracking and the next tick counts as a fresh press. A reload pressed while dead does not carry over (tested). Switch and jump are the same kind of one-tick input but were not tested separately.
- **The dummy hit flash uses `_process` time.** It is presentation only and untested by design; tested timing goes through `advance()`.
- **Script sizes:** `player.gd` was 207 lines (158 after Phase 3.1 task 3). Among tests, `test_shots` 217, `test_presentation` 204, `test_weapon_rules` 202 and `perf_probe` 200, all slightly over the ~200 guideline. All new combat and UI scripts are under 110 lines.
- **Startup:** the one-time ANGLE notice and the cold shader-cache stall are unchanged from Phase 1.1.

## 10. Performance observations
Dev machine (Celeron N4500, Intel UHD via ANGLE), `tests/perf_probe.gd --combat`. From the lane start, the rifle fires continuously at the three dummies, which go down and respawn. From 22 to 25 s of every 30 s, the player stands in the damage volume, is eliminated, and respawns 3 s later.

| Item | Target | Capped (max_fps 30), 130 s `--combat` | Phase 2 reference (`--fire`) |
|---|---|---|---|
| Frame rate | stable 30 | **30.0 in every 5 s sample** (avg and min 30.0); worst frame 45 ms | 30.0; worst 35 ms |
| Draw calls | < ~150 | **≤ 71** (HUD, flash, marker and feed add a few) | ≤ 63 |
| Process RAM | < ~600 MB | **211 MB working set**, flat from t ≈ 30 s to the end (12 samples: 97 at load, 198 → 211, then 211 × 9); Godot static 73.3 MB | 188 MB; static 71.1 MB |
| Object count | stable | 1984–1987 for the whole run (±1 from pooled effects); no growth across 33 eliminations and 4 respawns | 1899 → 1905 |
| Combat load | | 679 shots, 33 dummy eliminations, 4 player eliminations and respawns | |
| Errors / warnings | 0 | 0 / 0 | 0 / 0 |

Uncapped headroom (`--combat --uncapped`, 130 s, max_fps 0 and vsync off at runtime only; project.godot untouched). Two runs:

| Metric (after 5 s warm-up) | Phase 3 combat (clean run) | Phase 2 with fire |
|---|---|---|
| Average FPS | **189.3** (5 s samples 159–249 across both runs) | 227.6 |
| Average frame time | **5.28 ms** (about 6.3× headroom against 33.3 ms) | 4.39 ms |
| Worst frame time | **108 ms** (one isolated spike) | 11 ms |
| Physics step | **avg 2.19 ms, max 23.9 ms** | avg 1.89, max 4.00 ms |
| Draw calls | ≤ 71 | ≤ 62 |

Notes:
- The first uncapped run had a **525 ms** worst frame. In that run I sampled RAM by starting a PowerShell process every 10 s on a CPU already at 100%; the sampler itself got only one sample (238 MB). Re-running without the sampler gave 108 ms. The 525 ms is attributed to the sampler, not the game, and the 108 ms figure is the one reported. Capped (the real setting) worst frame was 45 ms with the sampler running.
- Combat costs about 0.9 ms per frame more than Phase 2's fire-only load: the damage pipeline, dummy respawns, HUD updates and feed. The physics max of ~24 ms in both uncapped runs is a single step and did not show up as a dropped frame in the capped run (all 3750 frames averaged 33.33 ms).

FPS with the editor open: NOT TESTED (the user's playtest used the exported build, about 30 FPS reported as fine).

## 11. How to launch and manual test route
From Git Bash in the project root (`G=/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe`):
- **Play:** `$G --path .`, or run the exported `build/OperationFrontline.exe` (keep the `.pck` next to it).
- **Tests:** `$G --headless --path . --script res://tests/run_all.gd`; repeated: `tests/repeat_suite.sh 30`.
- **Performance:** `$G --path . --script res://tests/perf_probe.gd -- --seconds=130 --combat` (add `--uncapped` for headroom).
- **Export:** `$G --headless --path . --export-release "Windows Desktop" build/OperationFrontline.exe`

**Controls:** WASD · Shift run · Ctrl/C crouch · Space jump · RMB aim · LMB fire · R reload · 1 rifle · 2 pistol · Esc release mouse · click to recapture · F3 debug overlay.

**Use a USB mouse.** On a laptop touchpad, Windows ignores pointer movement while a key is held, so you cannot turn while moving.

**Manual route (about 6 minutes).** Follow the Playable scenarios table in order:
1. Move around for 30 s (regression check).
2. Walk to the shooting lane and shoot each dummy in the body, head and legs. Watch the hit marker colours.
3. Eliminate Dummy 2 with 4 body shots. Check for TARGET DOWN and the feed line, then wait 3 s for it to return.
4. Use headshots on Dummy 1: it should go down in 2 shots, with `(HS)` in the feed.
5. Switch to the pistol: 3 body shots eliminate a dummy. Reload, and switch back.
6. Walk onto the red square: watch the health and flash, then ELIMINATED and the countdown. Try to move, shoot, reload and switch while dead: nothing should happen.
7. After respawn, check the spawn point, `100 / 100`, `Rifle 30 / 90`, standing.
8. Hold LMB and Ctrl while standing on the red square until you respawn: after respawn nothing fires and you stay standing until you release and press again.
9. Watch F3 FPS throughout (about 30). Also check FPS once with the editor open.

## 12. Readiness for Phase 4
**Phase 3 is complete and ready for review**, pending the user's playtest of the items under "Implemented but not manually tested". The damage path already has the server shape:
- A future `NetworkIntentSource` feeds `Player.simulate`.
- The server calls `Player.resolve_shot` with received requests, and `DamageSystem.apply_shot` with the results.
- Health and alive state are what will be replicated.

Planner decisions (answered in the Phase 3.1 closeout):
1. **Spawn protection:** deferred; revisit in Phase 6.
2. **Environment kills in the kill feed:** no weapon brackets, `Environment eliminated You`.

Phase 4 is **not started**.

---

## Phase 3.1 closeout

Planner-authorised closeout of three items: one commit per task, with `run_all` green after each. Phase 4 is **not started**.

**Planner decisions recorded**
- **Spawn protection:** deferred; revisit in Phase 6 (multiplayer combat). There is still no invulnerability window after respawn.
- **Environment kills in the kill feed:** `Environment eliminated You`, with no weapon brackets and no `[hazard]` tag. Weapon kills keep `You [rifle] Dummy 2` and `(HS)`.

### Task 1: inputs held across death and respawn
- **Before (confirmed by the new test):** a trigger held through death fired the AUTO rifle on the first live tick. A held crouch key, or a crouch toggled before death, crouched again at once. A source that re-sends held actions every tick also jumped, reloaded and switched right after respawn.
- **Rule now:** after respawn, fire, jump, reload, weapon switch and crouch do nothing until the intent shows each one released, and then a new press works. Movement, run, aim and look pass through; aim is still off at respawn.
- **Where:** `RespawnInputGate` (`scripts/player/components/`) filters the intent inside the authoritative tick, so a future server applies the same rule whatever a client sends. `Player.reset_for_respawn` arms it. `IntentSource.reset_held_state()` (a no-op base) lets the local source clear its crouch toggle and block fire until the button is released.
- **Tests (AUTOMATED):** new `test_respawn_input` (41 checks) runs in the real scene with a 0.2 s respawn. Actions are held in three groups that cannot mask each other, because a switch blocks fire and reload and crouch blocks jump: {fire, jump}, {reload, crouch}, {switch}. Each group is held through a death in two styles: pressed once while dead (like the keyboard's edges) and re-sent every tick. The test checks that nothing acts after respawn, that held movement and run still move the player, and that a fresh press acts. A unit check covers the local toggle reset.
  - It was written first and failed on the old code (8 failures).
  - Mutations: removing the gate gave 7 failures, and removing the local toggle reset gave 1.
- **Honest note:** in the pressed-while-dead style, jump, reload and switch already behaved correctly, because the keyboard edge is used up while dead. The rule matters for fire, for crouch, and for any source that keeps sending a held action.
- **Choice:** hold-to-crouch is gated as well, not only the toggle state. A player who respawns while still holding Ctrl stands until Ctrl is pressed again.
- **Test tooling:** `ScriptedIntentSource.keep_edges`, and `run_all.gd -- --only=<substring>` to run a subset.

### Task 2: kill feed format for environment kills
`KillFeed.format_line` returns `<attacker> eliminated <victim>` when the event has no weapon. `test_kill_feed` checks the real damage-volume line `Environment eliminated You` (AUTOMATED). Architecture §12 is updated.

### Task 3: `player.gd` under the size guideline
- **Result:** `player.gd` went from 207 lines (212 after task 1) to **158**, with no behaviour change.
- **New `PlayerSimulation`** (73 lines) owns crouch, movement, locomotion, weapons and the input gate, and handles:
  - the alive and dead tick order (`step`);
  - the simulation half of the respawn reset (`reset`);
  - dead-shooter rejection (`resolve_shot`);
  - the movement-config checks (`create`).
- **Smaller moves:**
  - `PlayerLife.create()` (the missing-config error);
  - `WeaponVisual.tracer_start()` and `follow()`;
  - `PlayerIntent.reset_to_look()`;
  - `LookInput.face()`.
- **API:** the API visible to other scripts and tests is unchanged. Only the helper methods above were added.
- **Checks:** the full suite passed unchanged (AUTOMATED). A 70 s windowed `perf_probe --combat` ran at 30.0 FPS with 18 dummy and 2 player eliminations and 0 errors or warnings (RUN). It had one isolated 109 ms frame, against a worst of 45 ms in the 130 s run in §10. The average stayed at 33.37 ms per frame. That frame is not investigated further.
- The test files were not split in this pass, as instructed.

### Results
| Item | Label | Result |
|---|---|---|
| Suite | AUTOMATED | **18/18 files, 398 checks** (was 17 / 357): `test_respawn_input` adds 41 |
| Held inputs after respawn | AUTOMATED | See task 1; written first and mutation-checked |
| Environment kill line | AUTOMATED | `Environment eliminated You` from a real volume elimination |
| `player.gd` size | AUTOMATED (suite unchanged) + RUN | 158 lines; windowed combat run clean |
| Windows build | RUN | Re-exported; `build/OperationFrontline.exe --quit-after 300` exits 0, with only the known ANGLE notice |
| Held inputs and the new feed line, by hand | MANUAL (user) | Passed: the user's playtest of the exported build (2026-11-17), all fine |

### Commits
```
2e09bb8 Phase 3.1 task 1: held inputs must be released after respawn
b60515c Phase 3.1 task 2: environment kills read "Environment eliminated You"
6ba7455 Phase 3.1 task 3: player.gd under the size guideline (212 -> 158 lines)
(this)  Phase 3.1 closeout: handoff, build
```

Waiting for the planner. Phase 4 is **not started**.