# Operation Frontline — Development Standards

Standing requirements issued by the planner during Phase 3. They apply to every phase from now on, together with the architecture rules in `CLAUDE.md` and `docs/PROJECT_ARCHITECTURE.md`.

## 1. Gameplay over graphics
Capsule or low-poly soldiers and cube-based buildings are enough. No expensive graphics, realistic textures or advanced lighting, and no time spent polishing visual assets. What matters is that every implemented feature works correctly.

## 2. Every feature must be playable and demonstrable
A feature is not complete just because its scripts exist. It must work in the real game:
- health visibly decreases on damage
- players are really eliminated at zero health
- respawning works
- ammunition updates correctly
- shooting does the correct damage
- switching and reloading work in play

Each major gameplay system has a **playable test scenario in the real game** (the main scene and test level). No separate demo scenes.

## 3. Maintain one playable game
Each phase extends the existing project. There are no disconnected demos, and all earlier functionality is preserved.

**Regression discipline:**
- Run `tests/run_all.gd` after every significant change, not only at checkpoints, and keep it green.
- Before a checkpoint commit that touched shared code (player, input, camera, `GameManager`), play the previous phase's manual route in the windowed build for at least a minute. Say in the commit message how that was done: hand-played, or a scripted windowed run.
- If a regression is found, fix it before continuing and record it in the handoff.

## 4. Visual feedback is required, polish is not
Important gameplay events must be visible through simple UI: health indicators, damage feedback, elimination notifications, the respawn countdown, ammunition information, and a basic kill feed. Plain text and `ColorRect`s are enough.

## 5. Multiplayer is the ultimate objective
Keep preparing for real online multiplayer. Never substitute local simulations or fake players for networked players. When networking arrives, several independent game clients must connect and play against real people.

Test fixtures (training dummies, damage volumes, shooting targets) are **not players** and are always described as fixtures.

## 6. Do not expand the current phase
No AI, matchmaking, full battlefield environments or unrelated systems ahead of their phase. Provide integration points for future phases, nothing more.

## 7. Final acceptance
Every phase ends with:
- a playable demonstration: an exported Windows build plus a short manual route
- a detailed handoff

The project must be stable and playable before the next phase starts.

## Handoff format (Phase 3 onward)
Every handoff keeps the 12 numbered sections and the AUTOMATED / RUN / MANUAL (user) / NOT TESTED labels in its acceptance table. In addition, it has:
- **Status summary** (near the top). Every feature goes into exactly one of four groups:
  - **Implemented and tested**: say which evidence (AUTOMATED, RUN, or the user's playtest).
  - **Implemented but not manually tested**: automated checks pass, but a human still needs to check it.
  - **Not implemented.**
  - **Deferred to a future phase**: name the phase.
- **Playable scenarios.** For each major system (movement, shooting, reload/switch, damage, elimination, respawn, kill feed), say where in the real level to go, what to do, and what the player should see.

Manual routes assume a USB mouse. On a laptop touchpad, Windows ignores pointer movement while a key is held.
