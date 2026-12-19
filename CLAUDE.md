# Operation Frontline — context for Claude Code sessions

## Vision
Original third-person tactical military shooter. Two teams (3–10 players each, max 20)
defend their own HQ while infiltrating and destroying the enemy's. Win by destroying
the enemy HQ (primary) or on match score. Real human multiplayer, server-authoritative.
Built in phases; a planner reviews each handoff. **Never start the next phase without approval.**
Current phase: **4 (multiplayer networking foundation) complete, awaiting planner approval**. Read
docs/DEVELOPMENT_STANDARDS.md, then docs/PHASE_4_HANDOFF.md and docs/NETWORK_TEST_GUIDE.md (earlier: PHASE_3, 2, 1 handoffs).

## Development standards (summary; full text in docs/DEVELOPMENT_STANDARDS.md)
1. Gameplay over graphics: capsules and cubes are fine; every feature must actually work.
2. A feature is done only when it is playable in the real game, with a playable scenario in the main scene.
3. One playable game: extend it, never fork demos; run_all after every significant change; play the
   previous manual route (windowed, ≥ 1 min) before a checkpoint that touched shared code.
4. Visual feedback is required (health, damage, eliminations, respawn countdown, ammo, kill feed), polish is not.
5. Multiplayer is the goal: never fake networked players; dummies/hazards/targets are test fixtures.
6. Do not expand the current phase; leave integration points only.
7. Each phase ends with an exported build, a manual route and a handoff
   with a "Status summary" (4 groups) and "Playable scenarios".

## Toolchain
- Godot **4.7.2-stable** (standard, not .NET), portable:
  `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe` (editor),
  `C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe` (CLI/headless).
- Export templates: `%APPDATA%\Godot\export_templates\4.7.2.stable\` (Windows x86_64 only).
- Do not upgrade Godot mid-project. GDScript only, no addons/plugins.

## Hardware constraints (dev machine)
Celeron N4500 (2 cores), 8 GB RAM, integrated GPU. Compatibility renderer, 1280×720,
max_fps 30, physics 30 Hz with interpolation, no shadows/post-processing, primitive meshes
with shared flat materials, static box collision only. Budget: 30 FPS, <150 draw calls, <600 MB.

## Architecture rules (summary; full text in docs/PROJECT_ARCHITECTURE.md)
- Input -> PlayerIntent -> simulation. Movement and weapon code never read `Input` or camera nodes.
- Movement/state/weapon rules are node-free RefCounted components; camera/UI/effects only read state.
- Shots: WeaponController decides if a shot happens, ShotResolver what it hit (physics step only).
- Damage: one DamageSystem (owned by GameManager) is the only path; health changes only in
  scripts/combat/ (scan test). Respawn/HUD/feed timing is simulation-driven (step/advance), no Timers.
- Server authority (Phase 4, docs/PROJECT_ARCHITECTURE.md §13): `Player.simulate(intent, delta)` is the one tick
  entry point on server and predicting client; clients send quantised intents only (`NetIntentCodec`), the server
  sends binary snapshots; roles via `NetRole`, never `multiplayer.is_server()`; no RPCs, no Variant/Object decoding.
  `PlayerSpawner.spawn_player()` is the one spawn path; `peer_id`/`is_local` on Player. Combat is off in network
  sessions until Phase 6 (`Player.set_combat_enabled`).
- Windows throttles windowless processes at Normal priority: headless servers/bots must run High/AboveNormal
  (bat files, `tests/process_priority.gd`, `tools/load_test.ps1`; §13.5).
- Action names only via `InputActions` constants; bindings live in project.godot.
- All tunables in `resources/configuration/*.tres`. No magic numbers in unrelated scripts.
- Static typing everywhere, `class_name` on reusable scripts, scripts < ~200 lines,
  signals between systems, no god-scripts, no unnecessary autoloads (there are none).
- No `_process` on idle nodes, no per-frame allocations, no per-frame print (use DebugLog).

## Folder map
- `scenes/` main, player, environment (test level), ui (HUD, debug overlay)
- `scripts/core` DebugLog · `scripts/input` actions, intent sources, look, mouse capture
- `scripts/player` Player, intent, configs, math, camera rig, weapon visual · `scripts/player/components` simulation (tick order), movement, crouch, state machine, weapons, life, respawn input gate
- `scripts/weapons` weapon definition/inventory/controller, spread, shot request/validator/resolver/result · `scripts/effects` tracer/impact pools
- `scripts/combat` HealthConfig, HitZone(Math), HealthState, DamageEvent, Damageable, DamageSystem, RespawnController
- `scripts/networking` config, role, codecs, session/endpoints, server simulation, client, prediction, interpolation, clock, stats, simulator, perf sampler, launch options
- `tools/bot` bot routes and intent source (test tool) · `tools/load_test.ps1` load test · `build/*.bat` server/client/bot launchers (tracked; the rest of `build/` is ignored)
- `scripts/game` GameManager, PlayerSpawner · `scripts/ui` debug overlay, HUD root, ammo/health HUD, damage flash, hit marker, combat message, kill feed
- `scripts/utilities` LevelBlock, LookMath; test fixtures (not players): ShootingTarget, TrainingDummy, DamageVolume
- `resources/configuration` config .tres · `resources/weapons` rifle/pistol .tres · `assets/materials` shared materials
- `tests/` headless tests · `docs/` architecture, roadmap, handoffs

## Commands (from the project root, Git Bash)
```
G=/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
$G --headless --path . --import                              # first run / after adding class_name scripts
$G --headless --path . --script res://tests/run_all.gd       # all tests; exit code 0 = pass (add -- --only=<substring>)
tests/repeat_suite.sh 30 [parallel]                          # suite N times, logs in tests/logs/
$G --path .                                                  # play
$G --path . -e                                               # editor
$G --headless --path . -- --server                            # dedicated server (also --host, --connect=IP:PORT, --bot --script=ROUTE)
powershell -File tools/load_test.ps1 -Bots 10 [-Windowed]     # load test (server + N bots), results printed and in tests/logs/load/
$G --path . --script res://tests/perf_probe.gd -- --seconds=130 --combat # perf probe (or --fire; add --uncapped)
$G --headless --path . --export-release "Windows Desktop" build/OperationFrontline.exe
```

## Workflow
Commit at each checkpoint with what was verified. Label verification honestly:
AUTOMATED / RUN / MANUAL (user) / NOT TESTED. Stop after the phase and wait for approval.
