# Operation Frontline — Development Roadmap

Planning items only. Each phase starts only after the planner approves the previous handoff.

| # | Phase | Scope (one line) | Main systems added |
|---|---|---|---|
| 1 | Project foundation and player controller **(done)** | Project setup, intent pipeline, movement, camera, states, tests. | Player, intent sources, movement/crouch/state components, camera rig, test level |
| 2 | Weapon system and shooting mechanics **(done)** | Hitscan weapons behind server-authority-ready interfaces (projectiles deferred). | `scripts/weapons/`, `scripts/effects/`, weapon configs, fire/reload intents, ammo state |
| 3 | Health, damage and elimination **(done)** | Damage model, hit zones, elimination, respawn, combat HUD and a **basic kill feed** (addendum C). | `scripts/combat/` (HealthState, Damageable, DamageSystem, RespawnController), combat HUD, kill feed; fall damage via `landed` stays unused |
| 4 | Multiplayer networking foundation **(done, awaiting approval)** | Godot high-level multiplayer/ENet, dedicated-server capable; **tick rate decided here**. | `scripts/networking/`, NetworkIntentSource, server simulation, snapshots, prediction/reconciliation |
| 5 | Team creation, joining and matchmaking | Lobby, team assignment by server, join flow. | Team manager, lobby UI, session config |
| 6 | Multiplayer combat and synchronisation | Server-authoritative hits, lag compensation, replicated combat state. | Hit validation, rewind, replicated health/ammo |
| 7 | Battlefield environment | Real map with a **performance budget per zone**. | Map scenes, team spawn sets, zone budgets |
| 8 | Headquarters and defensive systems | HQ objects and defences. | HQ entity, destructible state, defences |
| 9 | Infiltration and sabotage mechanics | Sabotage interactions on the enemy HQ. | Interaction system, sabotage objectives |
| 10 | Match management and victory conditions | Match flow, scoring, HQ-destroyed and score win conditions. | Match state machine, scoreboard |
| 11 | UI, sound and gameplay feedback | Menus, HUD polish, audio, feedback; kill feed **polish, sound and layout only** (the basic feed exists since Phase 3). | `audio/`, HUD/menus, feedback events (hooking existing signals) |
| 12 | Optimisation, security and final testing | Profiling, hardening, release testing. | Profiling passes, anti-cheat review, release build pipeline |

## Planner notes
- Security/anti-cheat considerations and a **20-player performance test on the target hardware class must begin during phases 4–6**, not wait for phase 12.
- Phases 2 and 3 must be designed so their logic can move server-side without rewrites: pure rule functions, intent-driven inputs, state changed only inside `Player.simulate()`-style authoritative ticks.
- The simulation step is 30 Hz (Phase 1). Phase 4 picks the network tick with that in mind.
- Phase 2 status (2026-11-15): complete incl. the 2.1 closeout, see docs/PHASE_2_HANDOFF.md. Phase 3 hooks into `GameManager._dispatch_hit()` using `ShotResult.damage`. Phase 6 replaces the local `Player.resolve_shot()` call with server-side resolution plus lag compensation; requests already carry `shot_index` and the aim ray.
- Phase 3 status (2026-11-17): complete incl. addendum C (basic kill feed), see docs/PHASE_3_HANDOFF.md. Phase 4 feeds `Player.simulate` from a NetworkIntentSource; Phase 6 moves `DamageSystem.apply_shot` behind server-validated hits and replicates health and the alive flag.
- Phase 4 status (2026-11-18): complete (checkpoints 4A to 4D), see docs/PHASE_4_HANDOFF.md and docs/NETWORK_TEST_GUIDE.md. Network tick = physics tick = 30 Hz, snapshots at 30 Hz. Measured on the Celeron: a dedicated server holds 19 bots at a 6.5 ms average tick (no overruns) and about 18 KB/s down per client. The limit on one PC is the client processes, not the server. Phase 5 builds the lobby and teams on `NetSession`/`ServerSimulation`; Phase 6 replicates combat (`Player.set_combat_enabled` is the switch) and adds lag compensation on top of the servers tick and the clients acknowledged sequences.
