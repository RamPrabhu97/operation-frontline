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
		locomotion.update(_body.is_on_floor(), _body.velocity, crouch.is_crouched, false, false,
				_config.idle_speed_threshold)
		return
	var tick_intent: PlayerIntent = _input_gate.filter(intent)
	movement.step(tick_intent, delta)
	locomotion.update(_body.is_on_floor(), _body.velocity, crouch.is_crouched,
			tick_intent.wants_run, tick_intent.wants_aim, _config.idle_speed_threshold)
	if weapons != null:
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
