# Operation Frontline — Project Architecture

Status: Phase 1 (foundation and player controller). Godot 4.7.2, GDScript, Compatibility renderer.

## 1. Folder structure

```
res://
  assets/materials/            shared flat-colour StandardMaterial3D resources
  scenes/main/main.tscn        entry scene: GameManager + World + spawner + UI
  scenes/player/player.tscn    player (CharacterBody3D) incl. local-only control nodes
  scenes/environment/          test_level.tscn (blockout of LevelBlock nodes)
  scenes/ui/                   hud.tscn (crosshair), debug_overlay.tscn
  scripts/core/                DebugLog (gated debug output)
  scripts/input/               InputActions, IntentSource, LocalInputSource, LookInput, MouseCaptureController
  scripts/player/              Player, PlayerIntent, LocomotionState, MovementMath,
                               PlayerMovementConfig, CameraConfig, CameraRig
  scripts/player/components/   PlayerMovement, PlayerCrouch, LocomotionStateMachine
  scripts/game/                GameManager, PlayerSpawner
  scripts/ui/                  DebugOverlay
  scripts/utilities/           LevelBlock (@tool blockout box), LookMath
  resources/configuration/     player_movement_config.tres, camera_config.tres
  tests/                       headless test runner and tests (no addons)
  docs/                        this file, roadmap, phase handoffs
```

Deviations from the planned layout, with reasons:
- `scripts/ui/` added: the debug overlay needs a script and does not belong in player or game code.
- `resources/player/` not created: nothing goes there in Phase 1 (rule: no empty folders).
- Future folders (`networking/`, `combat/`, `weapons/`, `audio/`, ...) are created by the phase that needs them; see the roadmap.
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
- **Deterministic tick order** in `Player.simulate()`: crouch → speed → acceleration → gravity → jump → move → facing → state.
- **Validation hooks**: clamping and rules already live in the simulation (move length, run-vs-crouch, jump rules). Speed and position sanity checks can be added server-side in `PlayerMovement`.
- **Identity**: `peer_id`/`is_local` decide whether local control exists. Remote players are simulated or interpolated from server state without input or camera nodes.
- **Spawning**: `PlayerSpawner.spawn_player()` will become server-driven (for example a `MultiplayerSpawner` on the spawn parent) without changing callers.
- **Signals** (`landed`, `jumped`, `locomotion_state_changed`, `aiming_changed`) let later systems (audio, fall damage, animation) attach without touching movement.

## 8. Future integration points
| System (phase) | Where it plugs in |
|---|---|
| Weapons/shooting (2) | Intent gains `wants_fire`/`wants_reload`; a `WeaponComponent` on Player runs in `simulate()` after movement and uses the facing plus look pitch. The crosshair HUD already exists. Rule logic is pure, as in `MovementMath`. |
| Health/damage (3) | `HealthComponent` (RefCounted) on Player. `landed(impact_speed)` can feed fall damage. Damage is applied only by authority. |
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
