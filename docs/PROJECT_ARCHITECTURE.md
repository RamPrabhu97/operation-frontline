# Operation Frontline — Project Architecture

Status: Phase 4 (multiplayer networking foundation) in progress; Phases 1–3.1 accepted. Godot 4.7.2, GDScript, Compatibility renderer.

## 1. Folder structure

```
res://
  assets/materials/            shared flat-colour StandardMaterial3D resources
  scenes/main/main.tscn        entry scene: GameManager + World + spawner + UI
  scenes/player/player.tscn    player (CharacterBody3D) incl. local-only control nodes
  scenes/environment/          test_level.tscn (blockout), fixtures: shooting_target.tscn, training_dummy.tscn
  scenes/ui/                   hud.tscn (crosshair, ammo, health, flash, hit marker, message, kill feed),
                               debug_overlay.tscn
  scripts/core/                DebugLog (gated debug output)
  scripts/input/               InputActions, IntentSource, LocalInputSource, LookInput, MouseCaptureController
  scripts/player/              Player, PlayerIntent, LocomotionState, MovementMath,
                               PlayerMovementConfig, CameraConfig, CameraRig, WeaponVisual
  scripts/player/components/   PlayerSimulation (tick order), PlayerMovement, PlayerCrouch, LocomotionStateMachine, PlayerWeapons, PlayerLife, RespawnInputGate
  scripts/weapons/             WeaponDefinition, WeaponInventory, WeaponController, WeaponEvent, SpreadMath,
                               ShotRequest, ShotValidator, ShotResolver, ShotResult
  scripts/effects/             ShotEffects (tracer/impact pools), ShotEffectsConfig
  scripts/combat/              HealthConfig, HitZone, HitZoneMath, HealthState, DamageEvent, Damageable,
                               DamageSystem, RespawnController
  scripts/game/                GameManager, PlayerSpawner
  scripts/ui/                  DebugOverlay, Hud (root), AmmoHud, HealthHud, DamageFlash, HitMarker,
                               CombatMessage, KillFeed, CombatHudConfig
  scripts/utilities/           LevelBlock (@tool blockout box), LookMath; test fixtures (not players):
                               ShootingTarget, TrainingDummy, DamageVolume
  resources/configuration/     player_movement_config, camera_config, shot_effects_config, health_config,
                               combat_hud_config (.tres)
  resources/weapons/           rifle.tres, pistol.tres (WeaponDefinition)
  tests/                       headless test runner and tests (no addons)
  docs/                        this file, roadmap, phase handoffs
```

Deviations from the planned layout, with reasons:
- `scripts/ui/` added: the debug overlay needs a script and does not belong in player or game code.
- `resources/player/` not created: nothing goes there yet (rule: no empty folders).
- `scripts/combat/` was named in the roadmap for Phase 2 but created in Phase 3: Phase 2 logic was all weapon logic (`scripts/weapons/`), and combat proper (health, damage) arrived in Phase 3. `scripts/effects/` holds client-only shot presentation.
- Future folders (`audio/`, ...) are created by the phase that needs them; see the roadmap. `scripts/networking/` and `tools/bot/` arrived in Phase 4 (§13).
- `.gitignore` does not ignore `*.import`: Godot 4 recommends committing `.import` (and `.uid`) files. There are no imported assets yet.

## 2. Component responsibilities

| Component | Kind | Responsibility |
|---|---|---|
| `InputActions` | constants | The only place action names are spelled. Bindings live in project.godot. |
| `PlayerIntent` | RefCounted data | What the player wants this tick: move, run, crouch, jump (edge), aim, look yaw/pitch. |
| `IntentSource` | Node base | Anything that fills a `PlayerIntent` per tick (local input, tests, later network/touch). |
| `LocalInputSource` | IntentSource | Reads the InputMap for the local player. Only gameplay reader of action input. |
| `LookInput` | Node | Turns mouse motion into yaw/pitch (sensitivity, aim multiplier, pitch clamp). Client-only. |
| `MouseCaptureController` | Node | Capture on start, Escape releases, click recaptures (click consumed), release on focus loss. |
| `Player` | CharacterBody3D | Orchestrates one tick in a fixed order; owns gameplay state; exposes read-only getters and signals. |
| `PlayerMovement` | RefCounted | Movement step: acceleration, air control, gravity, jump + coyote time, facing, `move_and_slide`. |
| `PlayerCrouch` | RefCounted | Crouch stance: capsule resize (feet planted) and headroom test before standing. |
| `MovementMath` | static, pure | Target speed, wish direction, accel/decel, gravity, jump rule, facing math. |
| `LocomotionState` | enum + pure fn | State enum and `resolve()` from grounded/velocity/crouch/run. |
| `LocomotionStateMachine` | RefCounted | Current state + aiming flag; emits `state_changed`, `landed(impact_speed)`, `aiming_changed`. |
| `CameraRig` | Node3D | Over-the-shoulder camera with two spring arms; reads state, never writes it. |
| `PlayerSpawner` | Node | The single spawn path: `spawn_player(peer_id, is_local, transform)`. |
| `GameManager` | Node | Loads the level, spawns the local player at `PlayerSpawn`, wires UI. |
| `DebugOverlay` | CanvasLayer | F3 overlay (FPS, state, aiming, speed). Off by default, no work while hidden. |
| `LevelBlock` | @tool StaticBody3D | Box mesh + box collider from one `size`, for blockout levels. |
| `DebugLog` | static | Debug prints gated behind `--verbose` (user arg) or `DebugLog.enabled`. |

No autoloads/singletons exist. Dependencies point one way: input → intent → player simulation → (read by) camera/UI.

## 3. Player controller: the intent pipeline

```
 LocalInputSource ─┐                       (future) NetworkIntentSource, TouchInputSource
 LookInput (yaw/pitch)┘
          │ fill_intent(intent)                once per physics tick
          ▼
   PlayerIntent ──► Player.simulate(intent, delta)
                      ├─ PlayerMovement.step()   crouch → speed → accel → gravity → jump → move_and_slide → facing
                      └─ LocomotionStateMachine.update()   state + aiming flag + landed
          ▲ read-only
   CameraRig, DebugOverlay (client presentation)
```

- `Player._physics_process` asks its `IntentSource` for an intent, then calls `simulate()`. `simulate()` is the single authoritative tick entry point. A server will call it with intents received from clients.
- Intent values are treated as untrusted: `move` is clamped to length 1, run is ignored while crouched, and jump is only honoured when the rules allow it.
- Movement is camera-relative: the wish direction is rotated by `intent.look_yaw`, which is the only way camera orientation reaches the simulation.
- Facing: while aiming, the body turns to `look_yaw`; otherwise it turns smoothly toward the movement direction. Facing is simulation state (it will matter for hit direction and weapons), so it lives in movement, not in the camera.
- `peer_id` (default 1) and `is_local` are on the Player. When `is_local` is false, the `LocalControl` subtree (input, look, camera) is freed and the intent source must be set externally via `set_intent_source()`.

### Movement details
- Ground acceleration 30 m/s², deceleration 40 m/s² (speed-up/turning uses acceleration; slowing uses deceleration). Air control is 30% of both.
- Walk 3.5, run 6.5, crouch 1.8 m/s; aiming multiplies by 0.75. Crouch overrides run, so pressing crouch while running drops to crouch speed.
- Jump 5 m/s at 15 m/s² gravity, giving an apex of about 0.83 m (clears the 0.5 m block but not the 1.0 m one). Fall speed is capped at 30 m/s.
- Jumps need ground support and an unused jump, and the player must not be crouched. Coyote time (0.1 s, configurable, 0 disables) allows a jump shortly after walking off a ledge. The "jump used" flag prevents any airborne re-jump.
- Floor: snap length 0.3 m, max floor angle 46°, constant speed on slopes, floor blocks wall climbing.
- Crouch: the capsule shrinks from 1.8 m to 1.1 m. Its centre moves to half height so the feet stay planted, and the visual is scaled from a feet-level pivot. Standing up sweeps the crouched capsule upward by the height difference (`test_move`); any hit means there is no headroom, so the player stays crouched. This does the job of a shape cast without an extra node.
- **Step-up (Phase 1.1):** small ledges up to `max_step_height` (0.35 m) are walked onto. In `PlayerMovement._try_step_up()`, before `move_and_slide`, and only when grounded and not rising: if this tick's horizontal motion hits a wall-like surface (normal steeper than the max floor angle), the current capsule (standing or crouched) is swept up by `max_step_height` (headroom), then forward by radius + motion (still blocked means too tall), then down to find a walkable top (normal within the max floor angle). If the top is 0.02–0.35 m above the feet, the body is lifted onto it and `move_and_slide` does the horizontal move. The lift completes over about 3 ticks as the capsule settles on the edge, and physics interpolation and camera follow smooth it visually. It uses only intent and body state, so a server can run it. Never airborne, never onto slopes or over taller walls. The staircase still uses its ramp collider (smoother than stepping every tread).

## 4. Input architecture
- All bindings are in the project.godot `[input]` section (one place, editable in the editor's Input Map, rebindable without code). There is no runtime registration script.
- Actions: `move_forward/back/left/right` (WASD), `run` (Shift), `crouch` (Ctrl and C), `jump` (Space), `aim` (RMB), `release_mouse` (Escape), `capture_mouse` (LMB, only acts while released), `toggle_debug_overlay` (F3).
- Keys use physical keycodes, so the layout follows key position on non-QWERTY keyboards.
- Crouch is hold-to-crouch by default. `PlayerMovementConfig.crouch_is_toggle` (Phase 1.1, default off) switches to press-to-toggle. Only `LocalInputSource` reads it (via the pure `resolve_crouch()`, reusable by a future touch button), so the simulation only ever sees `wants_crouch`. The headroom rule still applies: toggling off under a low ceiling keeps the player crouched until clear.
- Look: `LookInput` uses `InputEventMouseMotion.screen_relative` (independent of window stretch). Touch or stick look can later call `add_look_delta()`.

## 5. State management (two layers)
1. **Locomotion** (mutually exclusive): `IDLE, WALKING, RUNNING, CROUCHING, JUMPING, FALLING`, computed each tick by the pure `LocomotionState.resolve()`:
   - airborne → `JUMPING` while rising, else `FALLING`
   - grounded and crouched → `CROUCHING` (so never `RUNNING` while crouched)
   - grounded, speed ≤ 0.1 m/s → `IDLE`; run held → `RUNNING`; else `WALKING`
2. **Aiming flag** (`is_aiming`): independent of locomotion and valid in every state. It drives the camera mode, facing and speed multiplier.

**Landing** is a transient, not a stored state. On the airborne → grounded transition, `landed(impact_speed)` is emitted (the downward speed on the last airborne tick, intended for fall damage or audio later), and the state resolves to the correct ground state in the same tick.

The required list (Idle, Walking, Running, Crouching, Jumping, Falling, Aiming) is covered by the locomotion state plus the aiming flag. The debug overlay shows both. There are no per-state node classes, since nothing needs them yet.

## 6. Camera architecture
- `CameraRig` is `top_level`, has physics interpolation off, and is updated in `_process` from `Player.get_global_transform_interpolated()`, so it is smooth even though the simulation runs at 30 Hz.
- Its basis is rebuilt every frame from (pitch, yaw, 0). Nothing accumulates, so there is no drift and no roll. Pitch is clamped to −70°…+60° (configurable).
- Two `SpringArm3D`s with a 0.2 m sphere probe: a **shoulder arm** pointing right (shoulder offset) and a **back arm** pointing backwards (distance). Neither the shoulder offset nor the distance can push the camera through a wall, thin walls included. Both arms exclude the player; players are on physics layer 2 and the arms only test layer 1 (environment).
- Normal vs aim: distance, shoulder offset, pivot height and FOV each come in a normal/aim pair in `CameraConfig`. The rig blends them with an exponentially smoothed aim weight. Aim sensitivity is scaled by `aim_sensitivity_multiplier` in `LookInput`.
- The pivot follows the player with exponential smoothing and drops 0.5 m while crouched.
- The camera holds no gameplay state. Its only influence on the simulation is the look yaw/pitch carried in the intent.

## 7. Multiplayer readiness and the server-authority plan
Phase 1 implements no networking. The design leaves these seams:
- **Intents, not inputs**: the server will receive `PlayerIntent`s (serialised as a compact struct) and run the same `Player.simulate()`. The client keeps predicting locally with the same code.
- **Deterministic tick order** in `Player.simulate()`, which delegates to `PlayerSimulation.step()` (Phase 3.1): respawn input gate → crouch → speed → acceleration → gravity → jump → move → facing → state → weapons. While dead: gravity only, no weapons.
- **Validation hooks**: clamping and rules already live in the simulation (move length, run-vs-crouch, jump rules). Speed and position sanity checks can be added server-side in `PlayerMovement`.
- **Identity**: `peer_id`/`is_local` decide whether local control exists. Remote players are simulated or interpolated from server state without input or camera nodes.
- **Spawning**: `PlayerSpawner.spawn_player()` will become server-driven (for example a `MultiplayerSpawner` on the spawn parent) without changing callers.
- **Signals** (`landed`, `jumped`, `locomotion_state_changed`, `aiming_changed`) let later systems (audio, fall damage, animation) attach without touching movement.

## 8. Future integration points
| System (phase) | Where it plugs in |
|---|---|
| Weapons/shooting (2) | Done: see §11. |
| Health/damage (3) | Done: see §12. `landed(impact_speed)` can feed fall damage. Damage is applied only by authority. |
| Networking (4) | `NetworkIntentSource` (an IntentSource), the server calling `simulate()`, state snapshots to clients, and spawning through `PlayerSpawner`. The tick rate is decided here (see §9). |
| Teams/matchmaking (5) | `team_id` beside `peer_id`. GameManager grows into match/session management. |
| Environment (7) | New level scenes with a `PlayerSpawn` (or team spawn sets), plus a per-zone draw-call budget. |

## 9. Physics tick and performance decisions
- **Physics 30 Hz = render cap 30 FPS.** On a 2-core CPU this avoids running several physics steps per rendered frame. Physics interpolation (`physics/common/physics_interpolation=true`, jitter fix 0) keeps the player and camera smooth. `max_physics_steps_per_frame=4` limits catch-up spirals on hitches. The networking phase must choose its tick rate knowing the simulation step is 30 Hz (a 30 Hz net tick or an integer divisor is simplest).
- **Physics engine: Jolt** (built into Godot since 4.4), which is faster and more robust than GodotPhysics for character collision.
- **Renderer: Compatibility (OpenGL).** No shadows (the single directional light has shadows off), no SSAO/SSR/glow/fog/volumetrics/GI, linear tonemap, clear-colour background with colour ambient (cheaper than a sky pass).
- **VSync:** left at the Godot default (enabled) for windowed mode. Combined with `max_fps=30` this avoids tearing without extra CPU cost. If input latency is noticeable, try disabling vsync (the 30 FPS cap still applies).
- **Geometry:** primitives only. Materials are shared `.tres` resources (9 for the whole level). Collision is static boxes only. The level has 34 blocks, so expect about 40 draw calls.
- **Processing:** only `Player` (`_physics_process`), `CameraRig` (`_process`) and the debug overlay while visible run per frame. Everything else disables processing and reacts to input events. The overlay refreshes text 4× per second, and only while shown. There are no per-frame allocations in the hot paths.
- **Logging:** no per-frame `print()`; `DebugLog.info()` is gated.

## 10. Testing
Headless and addon-free: `tests/run_all.gd` runs all test files, prints PASS/FAIL, and fails on any engine error or warning (captured with a `Logger`). Tests cover configs and project settings, resolver rules, the state machine, movement math, look/camera math, and a smoke test of the real main scene driven by `ScriptedIntentSource`. See CLAUDE.md for the commands.

## 11. Weapons and shooting (Phase 2)

### Principles
1. **Same pipeline as movement.** Weapon actions arrive as `PlayerIntent` fields (`wants_fire` held, `wants_reload` edge, `requested_weapon_slot` edge or −1, and the camera aim ray `aim_origin`/`aim_direction`). A node-free component consumes them inside `Player.simulate()` and produces events. Weapon logic never reads `Input`, camera nodes or the scene tree for decisions.
2. **Server-authoritative shape.** The intent only says "wants to fire". `WeaponController` decides *whether* a shot happens (ammo, cooldown, reload, switch). `ShotResolver` decides *what it hit*. Presentation (tracers, impacts, HUD, weapon mesh) only listens to signals.
3. **Deterministic.** All timing advances by the simulation `delta`: no `Timer` nodes, no wall clock. Spread is a pure function of (direction, spread angle, seed), and the seed is a 32-bit hash of (`peer_id`, `shot_index`), so a server reproduces the same pellet direction.
4. **No fake server.** In Phase 2 the local `Player` calls `ShotResolver.resolve()` in its own physics step, which is the same call a server will make. There are no peers, latency or RPC stubs.

### Components
| Component | Kind | Responsibility |
|---|---|---|
| `WeaponDefinition` | Resource (`resources/weapons/*.tres`) | Static weapon data: id, name, fire mode, RPM, magazine, reserve, reload/switch time, range, spread (hip/aim/moving bonus and moving threshold), `damage_per_shot` (data only), muzzle offset, `auto_reload_on_dry_fire`, placeholder visual size and visual-only offset/rotation. |
| `WeaponInventory` | RefCounted data | Two slots, per-slot magazine/reserve ammo, current slot, `state` (`READY, COOLDOWN, RELOADING, SWITCHING`), state timer, cooldown accumulator, pending slot, `shot_index`. No rules. |
| `WeaponController` | RefCounted rules | `step(intent, delta) -> Array[WeaponEvent]`. Implements the rules below and mutates only the inventory. |
| `WeaponEvent` | RefCounted data | `type` (`FIRED, DRY_FIRE, RELOAD_STARTED, RELOAD_FINISHED, SWITCH_STARTED, SWITCH_FINISHED`), `slot`, `shot_index`. |
| `SpreadMath` | static, pure | `spread_for(def, is_aiming, is_moving)`, `make_seed(peer_id, shot_index)`, `apply_spread(dir, degrees, seed)`. |
| `ShotRequest` | RefCounted data | `shooter_peer_id, weapon_id, shot_index, aim_origin, aim_direction, is_aiming, is_moving`. This is what a client will send. |
| `ShotValidator` | static, pure | Rejects an unknown weapon, a non-finite or non-normalised direction, or an `aim_origin` too far from the shooter's eye. Returns an empty reason or a rejection reason. |
| `ShotResolver` | RefCounted | Validate → spread → crosshair ray (aim point) → muzzle path check. Returns `ShotResult`. Reuses its ray-query objects. |
| `ShotResult` | RefCounted data | Accepted/reject reason, hit flag, start (muzzle), end/hit position, normal, collider, distance, `damage` (carried, **not applied**), `shot_index`, `weapon_id`. |
| `PlayerWeapons` | RefCounted (player component) | Owns inventory, controller and resolver. Turns `FIRED` events into `ShotRequest`s, computes the muzzle from the body transform, resolves, and emits `weapon_event`/`shot_resolved`. |
| `ShotEffects`, `WeaponVisual`, `AmmoHud` | presentation nodes | Pooled tracers and impacts, placeholder weapon mesh, ammo text. They react to signals and never decide anything. |

### Simulation order inside `Player.simulate(intent, delta)`
movement → locomotion state → weapons (`PlayerWeapons.step`). Weapons run last so the shot uses this tick's body position, facing and crouch height. Shot resolution therefore always happens **inside the physics step**, where `PhysicsDirectSpaceState3D` is valid, and never from `_process`.

### Weapon rules (`WeaponController.step`, in this order each tick)
1. **Timers.** A reload or switch timer counts down and completes when it reaches 0 (with a 1e-4 s epsilon for float error). A completed reload moves `min(magazine_size − in_mag, reserve)` from reserve into the magazine **at completion**. A completed switch makes the pending slot current and clears the cooldown.
2. **Switch request** (`requested_weapon_slot ≥ 0`). Ignored if the slot is empty, already current (and not switching), or already pending. Otherwise it cancels a running reload (no ammo change) and starts `SWITCHING` for `switch_time`. Per-slot ammo persists.
3. **Reload request.** Only from `READY`/`COOLDOWN`. Rejected silently if the magazine is full or the reserve is 0. Otherwise `RELOADING` for `reload_time`.
4. **Fire.** A fresh press is `wants_fire && !fire_held_last_tick`. SEMI needs a fresh press; AUTO fires while held. Firing is blocked in `RELOADING`/`SWITCHING`. With an empty magazine, a fire attempt emits `DRY_FIRE` once per press (a shot ends the empty spell, so a held trigger that empties a later magazine dry-fires and auto-reloads again; fixed in Phase 3C), and, when the definition's `auto_reload_on_dry_fire` is on (default, Phase 2.1), also starts a reload in the same tick through the normal reload request (so it is a no-op with reserve 0, and a switch cancels it like any reload). Otherwise, if `cooldown ≤ ε`, one round is consumed, `cooldown += 60 / RPM` (**accumulated, not reset**), `shot_index` increments, and `FIRED` is emitted. The cooldown then advances by `delta` **after** the fire check, so a 3-tick interval fires on ticks 0, 3, 6…. The fractional remainder carries over only while the weapon is actively firing or waiting on its cooldown, which keeps the average exact for non-integer intervals (700 RPM gives 117 shots in 10 s). When fire is released or blocked (reload, switch, empty), it is clamped to ≥ 0, so no burst credit is ever banked. A SEMI press during cooldown is dropped (no input buffering).
5. **Cap.** At most one shot per simulation step, which means at most 1800 RPM at 30 Hz. `WeaponDefinition.get_validation_errors()` flags faster weapons as unsupported.
6. **Locomotion.** Firing and reloading are allowed in every locomotion state, aiming or not. This is a deliberate Phase 2 decision; any "no fire while sprinting" rule would be added here, never in movement. Movement is not affected by firing.
7. **Spread input.** `spread = (aim_spread if aiming else hip_spread) + (moving_bonus if horizontal speed > moving_spread_speed_threshold)`. It is computed from simulation state (intent aim flag and body velocity), never from the camera.

### Shot resolution (`ShotResolver.resolve`)
1. **Validate.** The eye is reconstructed as `body_origin + UP × normal_pivot_height`. `aim_origin` must lie within `tolerance = sqrt(max_distance² + max_shoulder²) + crouch_pivot_drop + aim_origin_slack` of it, where `max_distance = max(normal_distance, aim_distance)` and `max_shoulder = max(normal_shoulder_offset, aim_shoulder_offset)`. All values come from `CameraConfig`; `aim_origin_slack` (2.0 m) covers camera follow lag at high speed. With the shipped config: sqrt(3.5² + 0.75²) + 0.5 + 2.0 ≈ 6.08 m. The spring arm only ever pulls the camera *closer*, so a real camera is always inside this sphere.
2. **Aim point.** Spread is applied, then a ray is cast from `aim_origin` for `max_range`, excluding the shooter. The first hit is the aim point; with no hit, the aim point is the ray end (a miss).
3. **Muzzle path.** The muzzle = body transform × (the definition's muzzle offset, with its height scaled by the current capsule height / standing height so it stays inside the crouched silhouette). Two segments are cast: body axis → muzzle (catches a muzzle poking through a thin wall), then muzzle → aim point. The muzzle query uses `hit_from_inside` so a muzzle embedded in a wall still registers. If a segment hits a collider other than the aim target, that nearer hit becomes the result. Camera nodes are never used for the muzzle.
4. **Result.** A `ShotResult` is returned and `damage = damage_per_shot` is carried through. Nothing is applied in Phase 2. `GameManager` dispatches a resolved hit to the hit object if it implements `on_shot_hit(result)`; only `ShootingTarget` does (it counts hits). That dispatch point is where Phase 3 will apply damage.

### Input
New actions: `fire` (LMB, held), `reload` (R), `weapon_primary` (1), `weapon_secondary` (2). `LocalInputSource` fills the intent. The aim ray comes from `CameraRig.get_aim_origin()` / `get_aim_direction()` (camera position plus forward vector, i.e. the crosshair), read in the physics tick, so it is the camera as last rendered. Slots: 1 = primary (rifle), 2 = secondary (pistol). Fire is also ignored entirely while the mouse is released. The **recapture click does not fire**: a fire press that began while the mouse was released stays blocked until the button is released (pure `LocalInputSource.resolve_fire()`, unit-tested).

### Presentation budget (Celeron N4500)
No particles. `ShotEffects` (under `World`) creates 16 tracer and 16 impact `MeshInstance3D`s once, sharing one unshaded material and one mesh per pool, and recycles the oldest. Tracers are a unit-length box scaled along the shot from the weapon placeholder's tip to the end point (visible 0.10 s; presentation only, Phase 2.2); impacts are a 0.12 m square facing the hit normal (visible 1.5 s). Physics interpolation is off for the pool, since effects are placed from the physics step. Tunables live in `shot_effects_config.tres`. GameManager connects every spawned player's `shot_resolved` to it, so remote players will draw through the same path later. There is no node creation or freeing per shot, and it processes only while an effect is visible. `WeaponVisual` is a box under the player's visual pivot (one mesh per slot, built once; sized by `visual_length`/`visual_width`; front end at the muzzle offset plus the definition's visual-only `visual_offset`/`visual_rotation_degrees`, Phase 2.1, which puts it outside the capsule so the shoulder camera sees it), hidden while switching and never used as a ray origin. Shots still start at `muzzle_offset`; only the drawn tracer starts at the box tip. `tests/test_weapon_visual.gd` guards both. `AmmoHud` updates on weapon signals only. No camera recoil.

### Allocation note
Per shot, a few small RefCounted objects are created (`WeaponEvent`, `ShotRequest`, `ShotResult`, plus the Dictionary returned by `intersect_ray`), at ≤ 10 per second. No nodes are created. The controller reuses one event array, which is cleared each step, so the returned array is valid only until the next step.

## 12. Health, damage and elimination (Phase 3)

### Principles
1. **One authority entry point.** All damage flows through one `DamageSystem` instance, owned by `GameManager`. Shots reach it only from `GameManager._dispatch_hit()` (the Phase 2 hook), via `apply_shot()`. Hazards reach it via `apply_flat()`. Health is changed only inside `scripts/combat/` (`HealthState`, reached through `Damageable`). Presentation never changes health. A source scan test (`test_shots`) enforces this.
2. **Pure core.** `HealthState`, `HitZoneMath` and `DamageEvent` are node-free and unit-tested without a scene tree.
3. **Simulation time only.** Respawn delays, hazard intervals and HUD/feed lifetimes advance by simulation `delta` (`step(delta)` / `advance(delta)`). There are no `Timer` nodes and no wall clock. UI pieces call `advance()` from `_process` and tests call it directly with fixed steps (the Phase 2.1 lesson).
4. **Server shape.** The future server calls `DamageSystem.apply_shot` for every validated hit and replicates `current`/`alive`. Clients only display. Damage amounts, elimination and respawn eligibility are decided in `scripts/combat/` and `GameManager`, never in UI or effect scripts.
5. **Idempotent elimination.** An entity is eliminated exactly once per life. Damage to a dead entity changes nothing and returns an event flagged `was_already_dead`.

### Components (`scripts/combat/`)
| Component | Kind | Responsibility |
|---|---|---|
| `HealthConfig` | Resource (`resources/configuration/health_config.tres`) | `max_health` 100, `respawn_delay` 3.0 s, zone multipliers (head 2.0, body 1.0, legs 0.75), zone boundaries as fractions of the **current capsule height** from the feet (legs < 0.35 ≤ body < 0.8 ≤ head), hazard damage and interval. (HUD timings such as flash, hit marker and kill feed live separately in `combat_hud_config.tres`, since they are presentation.) |
| `HitZone` | enum holder | `Zone { NONE, LEGS, BODY, HEAD }` and short display names. |
| `HitZoneMath` | static, pure | `classify(hit_y, body_origin_y, capsule_height, config)` and `multiplier(zone, config)`. Crouch-aware because it uses the current height. No extra colliders or Area nodes. |
| `HealthState` | RefCounted | `current`, `max_health`, `alive`; `apply_damage(amount) -> applied` clamped to the remaining health, never below 0; `reset()`. |
| `DamageEvent` | RefCounted data | victim/attacker ids and display names, `amount_requested`, `amount_applied`, `zone`, `weapon_id`, `shot_index`, `health_after`, `eliminated`, `was_already_dead`. |
| `Damageable` | Node (one per damageable entity) | Owns a `HealthState`, `entity_id` and `display_name`. A provider (the body plus a height callable) supplies the feet origin and current capsule height. Sets one metadata reference on its collider at setup, so the collider maps to its `Damageable` with no tree search. Signals: `health_changed(current, max)`, `damaged(event)`, `eliminated(event)`. |
| `DamageSystem` | RefCounted (one instance) | `apply_shot(result) -> DamageEvent`: victim from the collider's metadata, zone from the hit point, `damage = result.damage × multiplier`. A collider without a `Damageable` returns null ("no victim": walls, shooting targets). `apply_flat(victim, amount, attacker_id, attacker_name)` for hazards (zone NONE, no weapon). Re-emits every event as `damage_applied` and `entity_eliminated` so HUD, hit markers and the kill feed listen in one place. |
| `RespawnController` | RefCounted | `track(damageable, respawn_callable)`. On `eliminated` it counts `respawn_delay` of simulation time in `step(delta)` (driven by `GameManager._physics_process`, which runs only while a respawn is pending), then calls the callable. 3.0 s at 30 Hz is exactly 90 ticks. |

### Entity ids
- Players use their `peer_id` (≥ 1).
- Training dummies use a reserved negative range (−101, −102, …).
- `DamageSystem.ENVIRONMENT_ID = −1`, with the display name "Environment", is the attacker for hazards.

### Player while dead
- **Simulation:** `Player.simulate()` replaces the intent with a neutral one (keeping the look angles), zeroes horizontal velocity and runs only the movement step (`PlayerMovement.step_dead`), so gravity keeps the body grounded. The stance at death is kept: a crouched body stays crouched until respawn. Weapons are not stepped, so nothing fires, reloads or switches. Locomotion resolves from physics: **IDLE** once grounded (FALLING until then).
- **Not hittable:** the body's `collision_layer` is cleared while dead, so shot rays and the damage volume pass through and stop detecting it. The collision mask stays, so the body still rests on the world. `Damageable` also ignores damage to the dead, as a second line of defence. The layer is restored on respawn.
- **Dead shooter:** `Player.resolve_shot()` rejects requests with `ShotResult.reject_reason = shooter_dead`. That is the entry point a server will call with remote requests.
- **Camera and mouse:** the camera stays at the death position (no spectating). Mouse capture and Escape keep working.

### Respawn
- **Player:** `PlayerSpawner.respawn_player(player, transform)`, the same spawn module as `spawn_player()`. The entity is reused, which keeps its peer id, signals and HUD wiring. The transform comes from `GameManager.select_spawn_point(player)`: the `PlayerSpawn` marker today, and a single replaceable function for teams later.
- **Player reset** (`Player.reset_for_respawn`): transform, health, `WeaponInventory.reset()` (starting magazine and reserve, slot 0, READY, timers and cooldown cleared; `shot_index` keeps counting so spread seeds and network ordering never repeat), standing capsule, zero velocity, locomotion IDLE and aiming off, a cleared intent, and the collision layer restored.
- **Dummy:** `TrainingDummy.respawn()` shows the dummy again, restores its collision and resets its health.

### Test fixtures (not players)
- **`TrainingDummy`** (`scenes/environment/training_dummy.tscn`, `scripts/utilities/training_dummy.gd`): a capsule `StaticBody3D` with a `Damageable`. It flashes through a shared material swap when hit, and hides and becomes non-hittable when eliminated. Three are in the shooting lane (about 11 m, 25 m, and behind the cover wall).
- **`DamageVolume`** (`scripts/utilities/damage_volume.gd`): a red `Area3D` that applies `hazard_damage` every `hazard_interval` of simulation time to each `Damageable` body inside it, through `DamageSystem.apply_flat`, using a per-body accumulator. It runs physics processing only while occupied.

These fixtures go through the same pipeline a remote player will. They are not simulated players; real multiplayer testing starts in Phase 4+.

### HUD (signal-driven, `scripts/ui/`)
Durations and sizes come from `CombatHudConfig` (`resources/configuration/combat_hud_config.tres`).
All pieces use `ColorRect`/`Label` with shared styles, and none allocates per event.
- **Health:** `ceil(current) / max` with a two-`ColorRect` bar, bottom-left. Updated on `health_changed` only.
- **Damage flash:** full-screen red, alpha decaying over 0.3 s. Processes only while visible.
- **Hit marker:** an X at the crosshair for 0.15 s when a local player's shot damages an entity. White for a hit, red for a head hit, yellow for an elimination. Driven by `DamageEvent`, never by the shot result.
- **Elimination message:** "ELIMINATED" plus a respawn countdown while the local player is dead (read-only from `RespawnController`), and a brief "TARGET DOWN" when the local player eliminates something.
- **Kill feed (basic; addendum C):** top-right, newest at the bottom, at most 5 entries, each shown for 5 s. Format `<attacker> [<weapon>] <victim>`, with an `(HS)` marker for headshots. Kills without a weapon (environment) read `<attacker> eliminated <victim>`, e.g. `Environment eliminated You` (Phase 3.1). Names come from `DamageEvent`; the local player shows as "You". Five labels are created once, and lifetimes advance through `advance(delta)`. Driven only by `entity_eliminated`.

## 13. Networking (Phase 4)

Written before the Phase 4 code, as the plan requires. Code lives in `scripts/networking/`, the bot test tool in `tools/bot/` (exported, so the release build can run bots; `tests/` is not exported).

### 13.1 Principles
1. **Server authority.** The server owns every player's state. Clients send **intents only**: never positions, velocities, states or hits. The server's `Player.simulate()` result is the truth. There is no message type a client could use to send a position; anything a client sends that is not `Hello`, `IntentPacket` or `Ping` is dropped and counted.
2. **Same simulation everywhere.** The server simulates with `Player.simulate()`; the client predicts its own player with the same call on the same scene. There are no network copies of movement code.
3. **Deterministic simulation state.** `PlayerSimState` holds everything the tick depends on: position, facing yaw, velocity, the cached on-floor flag, crouch state, coyote timer, jump-used flag, locomotion state, aim flag, last airborne vertical speed, and the respawn input gate's flags. Each component saves and loads its own part (`save_state`/`load_state`), so nothing outside a component touches its fields. `PlayerSimState.capture()`/`apply()` round-trip exactly; tests replay the same intents from a restored state and compare.
   - **On-floor.** `CharacterBody3D.is_on_floor()` has no setter, and both the tick and `move_and_slide()` read it. On `apply()` the body's flag is re-established: `apply_floor_snap()` when the state is grounded, or a tiny upward move with snapping off when it is airborne (a zero-length move does not refresh the flags). (A cache was tried and dropped, because a Phase 1 test refreshes the flag with an external `move_and_slide()`.)
   - **Facing.** At the start of every tick the rotation is rebuilt from the yaw alone, so a tick depends on (yaw, position) and not on how the basis was last written.
   - **Measured determinism.** `capture(apply(s))` is exact, and flags and velocities replay identically. Positions and yaw replay to within one float ulp (at most 1.2e-7 m or rad over the test route). Jolt's queries give last-bit differences depending on whether physics frames pass between ticks, which scripts cannot control. That is 4 orders of magnitude below the 1 mm correction epsilon; the test tolerance is 1e-5.
   - **Players do not collide with each other** (`collision_mask = 1`, world only). A client's prediction therefore never depends on where other players are drawn.
4. **Binary, explicit messages.** `NetMessages` and its codecs encode to `PackedByteArray` with explicit field widths and decode with bounds checks. A decode failure returns null ("invalid") and never asserts. No `Dictionary`, `Object` or `Variant` is sent; `SceneMultiplayer.allow_object_decoding` stays off; transport is `send_bytes` and `peer_packet`, with no RPCs and no node paths on the wire. `server_relay` is off, so clients cannot reach each other.
5. **Validate everything from the network.** Packets above `max_packet_bytes` are dropped before decoding. Unknown or wrong-direction message ids are dropped. Decoded intents are bounded by construction (quantised integers, so always finite); the move vector is clamped to length 1 and pitch to the camera limits. Each client gets at most one simulated intent per server tick, the intent buffer is bounded, and a sequence too far ahead is invalid. Per-peer packet-rate limits drop the excess; repeated abuse disconnects the peer. Drops are counted in `NetStats`, and logging is rate-limited (at most one line per peer per second).
6. **Presentation is client-only.** Camera, HUD, effects and the remote-player interpolation never feed the simulation.
7. **Roles are explicit.** `NetRole.Role` is OFFLINE, SERVER (dedicated, no local player), CLIENT, or HOST (server plus a local player in one process). Gameplay code asks the role (`NetRole.is_authority()`, `has_local_player()`, `is_networked()`), never `multiplayer.is_server()`.

### 13.2 Components
| Component | Kind | Responsibility |
|---|---|---|
| `NetworkConfig` | Resource (`resources/configuration/network_config.tres`) | Port 7777, max players 20, protocol version, tick rate 30, snapshot divisor, interpolation delay, input buffer, prediction thresholds, rate limits, timeouts, simulator defaults (off). |
| `NetRole` | static | The role enum and the three questions above. |
| `NetMessages` | static, pure | Message ids, header, size limit, encode/decode for `Hello`, `Welcome`, `Reject`, `PlayerJoined`, `PlayerLeft`, `Ping`, `Pong`; dispatches `IntentPacket` to `NetIntentCodec` and `Snapshot` to `NetSnapshotCodec`. |
| `NetIntentCodec` | static, pure | Intent quantisation (also used by the client before predicting, so both sides simulate identical values) and `IntentPacket` with the last N intents. |
| `NetSnapshotCodec` | static, pure | `Snapshot`: server tick, the receiver's acknowledged sequence, the receiver's exact own state, then one compact record per player (versioned layout). |
| `PlayerSimState` | data | Capture/apply of the full simulation state (13.1 item 3). |
| `NetInputBuffer` | pure | The server's per-peer intent buffer and its rules (13.3). Preallocated ring, no per-tick allocation. |
| `NetClock` | pure | RTT and server-tick offset from Ping/Pong (smoothed), and the snapshot arrival timeline used for interpolation. |
| `NetStats` | data | RTT, snapshots/s, bytes in/out per second (current and session average), corrections, dropped/invalid/rate-limited counts, **stalls** (wall-clock gaps between session ticks longer than `NetworkConfig.absorbable_gap_ms()`, 167 ms) and the worst gap, and the networking work time per tick. Read by the debug overlay, the bot reports and the load test. |
| `NetPerfSampler` | RefCounted (timed runs only) | Per tick after a warm-up (`--warmup` or `perf_warmup_seconds`): physics-step time (avg, worst, overruns of the 33.3 ms budget), FPS, draw calls, static memory (debug builds only), object count. One `perf` report line. |
| `NetSession` | Node | Owns the ENet peer and its own `SceneMultiplayer` (assigned to its subtree, so tests can run a server and clients in one process). Host, join, close; the handshake; the peer table; rate limits; the client watchdog; signals `connected`, `disconnected(reason)`, `rejected(reason)`, `player_joined`, `player_left`, plus routed `intent_received` and `snapshot_received`. No gameplay. |
| `NetServerEndpoint` / `NetClientEndpoint` | RefCounted | The server and client halves of `NetSession` (kept apart for size): server receive with limits, the Hello handshake, kicks, handshake timeouts and join/leave announcements; client Hello, Welcome, routing and the watchdog. Session teardown is deferred, because closing inside a `SceneMultiplayer` signal frees the API mid-poll and crashes Godot (found in 4B). |
| `NetPeerTable` | pure | Pending handshakes, slots and names, and per-peer packet-rate and invalid-packet strikes. |
| `NetLaunchOptions` | pure | The mode and test options from the menu or command line (`--server`, `--host`, `--connect`, `--port`, `--name`, `--bot`, `--script`, `--seconds`, `--report`, `--screenshot`, `--sim-*`). |
| `NetworkGame` | Node (under GameManager) | Session bootstrap: creates `NetSession` and the server or client side, shows the HUD note, returns to the menu with the reason when a session ends, and handles timed test runs and reports. |
| `NetworkConditionSimulator` | RefCounted | Debug only: delays (latency plus jitter) and drops outgoing unreliable packets, released on simulation ticks. It exists only when a `--sim-*` option is given, so it costs nothing when off. Reliable packets are delayed but never dropped (ENet would resend them). |
| `ServerSimulation` | Node (server/host) | Join/leave through `PlayerSpawner`, one `NetInputBuffer` and one `NetworkIntentSource` per remote player, the tick counter, and snapshot building after all players have simulated (`process_physics_priority` +10). |
| `NetworkIntentSource` | IntentSource | On the server, fills a remote player's intent from its buffer (one per tick). |
| `NetClient` | Node (client) | Client counterpart of `ServerSimulation`: spawns the local player and remote proxies, sends one `IntentPacket` per tick, pings, routes snapshots to prediction and interpolation. |
| `ClientPrediction` | RefCounted (client) | Ring of unacknowledged intents and predicted states; reconciliation by restore and replay; visual error smoothing (13.3). |
| `RemotePlayerInterpolator` | RefCounted (client) | Per remote player: buffered snapshot samples drawn `interpolation_delay` in the past, limited extrapolation, a render time that never goes backwards. |
| Main menu | `scenes/ui/main_menu.tscn` | Host, Join (IP and port), Play Offline, status text; parses `--server`, `--host`, `--connect=IP:PORT`, `--bot`. |
| Bot client | `tools/bot/` | A real client (`NetSession` plus `NetClient`) whose local intent source is a scripted route. Headless, writes a report file. A test tool, not a player stand-in. |

### 13.3 Timing and buffering decisions
- **Network tick = physics tick = 30 Hz.** A client sends one `IntentPacket` per physics tick (intent sequence numbers start at 1). The server simulates exactly one intent per player per tick. Snapshots go out every `snapshot_divisor` ticks (default 1, 30 Hz; 2 gives 15 Hz on weak hosts).
- **Redundancy.** Each `IntentPacket` carries the newest `intent_redundancy` (default 4) intents, so a lost packet is covered by the next one.
- **Server input buffer** (`NetInputBuffer`, per peer):
  - **Start.** It waits (simulating neutral ticks) until `input_buffer_ticks` (2) intents are buffered, then starts at the oldest.
  - **Normal.** Each tick it consumes the intent with sequence `expected` and advances.
  - **Missing.** It repeats the last intent with the one-tick actions (jump, reload, switch) cleared, for at most `max_repeat_ticks` (3) ticks. A repeat consumes that sequence: the real intent arriving later is discarded, and the client's reconciliation absorbs the difference.
  - **Starved** (more than `max_repeat_ticks` missing). It applies a neutral intent (no movement or actions, look kept) and does not advance. It returns to the start state, so a client that stalled resumes cleanly.
  - **Late or duplicate** (sequence below `expected`, or already buffered). Discarded; this is normal with redundancy, so it is counted separately and not as abuse.
  - **Burst.** More than `input_buffer_max` (8) buffered: the oldest are dropped and `expected` jumps forward, bounding added latency.
  - **Too far ahead** (more than 64 past `expected`). Invalid; counted.
  - **Acknowledgement.** The acknowledged sequence is the last consumed (or repeated) one.
- **Client prediction.**
  - The local intent is quantised through `NetIntentCodec` and then simulated immediately with `Player.simulate()`. The intent and the resulting `PlayerSimState` are stored by sequence.
  - On a snapshot, the receiver's exact server state for the acknowledged sequence is compared with the stored prediction. A position error above `correction_epsilon` (1 mm) or any flag mismatch triggers a correction: apply the server state, then replay all newer pending intents, with presentation signals suppressed during replay.
  - The visual difference before and after is smoothed out (the `Visual` node is offset and the offset decays at `smoothing_rate`) when below `snap_threshold` (1 m), and snapped above it.
  - **Documented bound (4C test).** With the simulator at 100 ms latency, 30 ms jitter and 5 % loss on server and client (about 220 ms RTT), the largest prediction error at an acknowledged sequence stays under 0.5 m, there are no snaps, and corrections stay under 10 % of comparisons (	ests/test_net_conditions.gd).
- **Remote players** are not simulated on clients. Their physics process is off and physics interpolation is disabled on those nodes to avoid double smoothing. They are drawn at `render_tick = snapshot timeline − interpolation_delay_ticks` (3 ticks = 100 ms), interpolating position and yaw between the two surrounding samples. Discrete state (crouch, aim, locomotion) comes from the older sample. When snapshots are late, they extrapolate with the last velocity for at most `max_extrapolation_ticks`, then hold. The render tick never decreases.
- **Clock.** Ping every `ping_interval` (0.5 s). The Pong carries the server tick, and `NetClock` smooths RTT and the server-tick offset (EMA). The interpolation timeline follows snapshot arrivals, also smoothed, so it does not depend on the RTT estimate.
- **The local player keeps physics interpolation**, as in Phase 1.
- **Timeouts.** A client with no packet from the server for `server_timeout` (5 s) disconnects and returns to the menu with "Server not responding". A connection that has not finished the handshake within `handshake_timeout` (5 s) is dropped by the server.

### 13.4 Messages (binary, little-endian; byte 0 is the message id)
| Message | Direction / channel | Fields |
|---|---|---|
| `Hello` | C→S reliable | u16 protocol version, u8 name length (≤ 16 bytes UTF-8), name |
| `Welcome` | S→C reliable | i32 assigned peer id, u32 server tick, u8 tick rate, u8 snapshot divisor, u8 spawn slot, 3×f32 spawn position, f32 spawn yaw |
| `Reject` | S→C reliable | u8 reason (1 version mismatch, 2 server full, 3 bad hello, 4 abuse), u16 server protocol version |
| `PlayerJoined` | S→C reliable | i32 peer id, u8 spawn slot, u8 name length, name |
| `PlayerLeft` | S→C reliable | i32 peer id |
| `Ping` / `Pong` | C→S / S→C unreliable | u32 client time (ms); Pong adds u32 server tick |
| `IntentPacket` | C→S unreliable | u32 newest sequence, u8 count (1..8), then count intents newest first, 8 bytes each |
| `Snapshot` | S→C unreliable | u32 server tick, u32 acknowledged sequence, u8 record layout version, u8 has-own-state, own state (43 bytes), u8 record count, records (30 bytes each) |

**Intent (8 bytes).** Move x and y as s8 (×127; step 0.0079). The encoder keeps the integer pair inside length 127 (truncated toward zero), so a quantised intent encodes to itself and client and server simulate the same value; the decoder still renormalises anything longer (crafted packets). Flags u8 (run, crouch, jump, aim, fire, reload). Weapon slot s8. Yaw u16 over a full turn (step 0.0055°). Pitch s16 ×10⁻⁴ rad, clamped to the camera limits. The aim ray is not sent in Phase 4 (combat replication is Phase 6).

**Own state (exact).** Position and velocity 6×f32, yaw f32, coyote timer f64, last airborne vertical speed f32, and flags u8 (on floor, crouched, jump used, aiming). Then u8 locomotion state and u8 input-gate bits. Godot's `Vector3` is single precision, so f32 is lossless for it; the timer is a double, so it is sent as f64.

**Remote record (30 bytes, layout version 1).**
- i32 peer id, then position 3×f32 (exact).
- Yaw u16 and pitch s16, as in the intent.
- Flags u8 (crouched, aiming, on floor) and u8 locomotion state.
- Capsule height u16 in mm (error ≤ 0.5 mm).
- Velocity 3×s16 at 0.01 m/s (error ≤ 0.005 m/s), used only for extrapolation.

New fields go at the end under a new layout version. A 20-player snapshot is 655 bytes (12 header + 43 own state + 20 × 30), under the 1200-byte packet limit: about 19.7 KB/s per client at 30 Hz before transport overhead.

### 13.5 Process priority on Windows (found in 4C/4D)
Windows 11 throttles windowless programs that run at Normal priority. An empty headless server measured a 13 ms physics step at Normal, 3 ms at AboveNormal and 1.4 ms at High, and stalled for 100 to 370 ms at Normal. A stall longer than the input buffer plus repeats (167 ms) starves the servers buffers and causes corrections and snaps.
- **Users.** `build/start_server.bat` starts the dedicated server with `start /b /high`. A server uses about 8 to 26 % of one core here, so High is safe. `build/start_bots.bat` starts bots at AboveNormal. Windowed clients are foreground programs and are not throttled.
- **Tests and tools.** Multi-process tests raise their spawned servers to High and bots to AboveNormal (`tests/process_priority.gd`, one PowerShell call). `tools/load_test.ps1` does the same and runs itself at High so its sampling is not starved.
- Godot has no process-priority API, so this lives in the launchers. A host (server plus windowed player) needs nothing.

### 13.6 Spawning and roles in the scene
- **Offline** (the "Play Offline" button, and every Phase 1–3 test). `main.tscn` runs exactly as before: GameManager spawns peer 1 locally at `PlayerSpawn`, with no `NetSession`.
- **Network session.** The main menu sets `GameManager.launch`; GameManager then adds a `NetworkGame`, which creates the `NetSession` plus either `ServerSimulation` (SERVER, HOST) or `NetClient` (CLIENT). Remote players get a floating name tag (`Label3D`).
  - **Joins.** The server assigns the lowest free spawn slot (0–19). The spawn is marker `slot % 10` of the 10 `NetSpawns` markers, offset by 1.5 m for slots 10–19, so it is deterministic from the slot.
  - **Spawning.** All players are created through `PlayerSpawner.spawn_player()`. On the server every player is simulated, and remote ones get a `NetworkIntentSource`. On a client, the player whose peer id matches its own is local (input, camera, prediction); the others are proxies with no simulation, input or camera, freed on `PlayerLeft`.
- **Combat** is disabled in network sessions until Phase 6:
  - `Player.set_combat_enabled(false)` skips the weapons step;
  - the damage-volume fixture gets no damage system;
  - the combat HUD is hidden, and an on-screen note says "Combat arrives in Phase 6".
