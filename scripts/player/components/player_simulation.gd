class_name PlayerSimulation
extends RefCounted
## One player's simulation tick in a fixed order: respawn input gate -> movement
## (crouch, jump, facing) -> locomotion state -> weapons (fire/reload/switch,
## shot resolution). While dead the intent is ignored: gravity only, locomotion
## from physics (IDLE once grounded), no weapons. Also the simulation half of the
## respawn reset. Player owns it and stays the one tick entry point.

var crouch: PlayerCrouch
var movement: PlayerMovement
var locomotion: LocomotionStateMachine
## Null when the player has no weapons.
var weapons: PlayerWeapons
## Network sessions turn this off until Phase 6 (weapons are not stepped).
var combat_enabled: bool = true

var _body: CharacterBody3D
var _config: PlayerMovementConfig
var _input_gate: RespawnInputGate = RespawnInputGate.new()


func _init(body: CharacterBody3D, shape_node: CollisionShape3D, visual: Node3D,
		config: PlayerMovementConfig) -> void:
	_body = body
	_config = config
	crouch = PlayerCrouch.new(body, shape_node, visual, config)
	movement = PlayerMovement.new(body, config, crouch)
	locomotion = LocomotionStateMachine.new()


## Builds the component, warning about config problems. Returns null (with an
## error) when there is no movement config: the player is then disabled.
static func create(body: CharacterBody3D, shape_node: CollisionShape3D, visual: Node3D,
		config: PlayerMovementConfig) -> PlayerSimulation:
	if config == null:
		push_error("Player: movement_config is not assigned; player disabled.")
		return null
	for problem: String in config.get_validation_errors():
		push_warning("Player: movement config: " + problem)
	return PlayerSimulation.new(body, shape_node, visual, config)


func step(intent: PlayerIntent, delta: float, alive: bool) -> void:
	if not alive:
		movement.step_dead(delta)
		locomotion.update(movement.is_on_floor(), _body.velocity, crouch.is_crouched, false, false,
				_config.idle_speed_threshold)
		return
	var tick_intent: PlayerIntent = _input_gate.filter(intent)
	movement.step(tick_intent, delta)
	locomotion.update(movement.is_on_floor(), _body.velocity, crouch.is_crouched,
			tick_intent.wants_run, tick_intent.wants_aim, _config.idle_speed_threshold)
	if weapons != null and combat_enabled:
		weapons.step(tick_intent, delta, crouch.current_height())


## Authoritative resolution of a (possibly remote) shot request. Physics step
## only. A dead shooter's requests are rejected.
func resolve_shot(request: ShotRequest, alive: bool) -> ShotResult:
	if not alive:
		return ShotResult.rejected(request, ShotValidator.SHOOTER_DEAD)
	return weapons.resolve(request, crouch.current_height())


## Respawn: placed at the spawn, still, standing, IDLE, starting weapons, and
## held actions must be released before they act.
func reset(spawn_transform: Transform3D) -> void:
	_body.global_transform = spawn_transform
	_body.velocity = Vector3.ZERO
	crouch.force_stand()
	movement.reset()
	locomotion.reset()
	if weapons != null:
		weapons.inventory.reset()
	_input_gate.arm()


func save_state(state: PlayerSimState) -> void:
	state.position = _body.global_position
	state.yaw = _body.rotation.y
	state.velocity = _body.velocity
	state.crouched = crouch.is_crouched
	movement.save_state(state)
	locomotion.save_state(state)
	state.gate_bits = _input_gate.get_bits()


## Restores a captured state exactly. The body is placed first (the floor sync
## needs it), and position, rotation and velocity are set again last, so the
## rotation comes from the yaw alone (as at the start of every tick).
func load_state(state: PlayerSimState) -> void:
	_place(state)
	crouch.set_crouched(state.crouched)
	movement.load_state(state)
	locomotion.load_state(state)
	_input_gate.set_bits(state.gate_bits)
	_place(state)


func _place(state: PlayerSimState) -> void:
	_body.global_position = state.position
	_body.rotation = Vector3(0.0, state.yaw, 0.0)
	_body.velocity = state.velocity


## Presentation of a state received from the network (remote players, and the
## local player before prediction): stance and flags only, no physics, no signals.
func show_state(crouched: bool, aiming: bool, locomotion_state: LocomotionState.State) -> void:
	crouch.set_crouched(crouched)
	locomotion.state = locomotion_state
	locomotion.is_aiming = aiming


## Prediction replay: the components' signals (jumped, landed, state and aim
## changes, weapon events) are blocked so presentation does not see re-runs.
func set_signals_blocked(blocked: bool) -> void:
	movement.set_block_signals(blocked)
	locomotion.set_block_signals(blocked)
	if weapons != null:
		weapons.set_block_signals(blocked)
