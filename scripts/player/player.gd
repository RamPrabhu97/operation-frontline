class_name Player
extends CharacterBody3D
## Player root. Orchestrates one simulation tick in a fixed order:
##   intent source -> movement (incl. crouch, jump, facing) -> locomotion state
##   -> weapons (fire/reload/switch rules, shot resolution).
## While dead (Damageable at 0) the tick ignores the intent: no movement input,
## no weapons; gravity only. It owns gameplay state; camera/UI only read it.
## Input and camera nodes live under LocalControl and exist only on the locally
## controlled instance.

signal locomotion_state_changed(old_state: LocomotionState.State, new_state: LocomotionState.State)
signal landed(impact_speed: float)
signal aiming_changed(is_aiming: bool)
signal jumped
signal weapon_event(event: WeaponEvent)
signal shot_resolved(result: ShotResult)

@export var movement_config: PlayerMovementConfig
## Needed by the shot validator (aim-origin tolerance); same resource the camera uses.
@export var camera_config: CameraConfig
@export var primary_weapon: WeaponDefinition
@export var secondary_weapon: WeaponDefinition
@export var health_config: HealthConfig
## Network identity for later phases. Unused in Phase 1 (always 1).
@export var peer_id: int = 1
## True only on the instance this machine controls (input + camera active).
@export var is_local: bool = true

## The intent consumed this tick. Read-only for other systems.
var intent: PlayerIntent = PlayerIntent.new()

var _intent_source: IntentSource
var _crouch: PlayerCrouch
var _movement: PlayerMovement
var _locomotion: LocomotionStateMachine
var _weapons: PlayerWeapons
## Fed to movement while dead: no actions, so only gravity acts.
var _neutral_intent: PlayerIntent = PlayerIntent.new()
## collision_layer while alive; cleared while dead so shots and hazards pass through.
var _alive_layer: int = 0

@onready var _collision_shape: CollisionShape3D = $CollisionShape
@onready var _visual: Node3D = $Visual
@onready var _local_control: Node = $LocalControl
@onready var _damageable: Damageable = $Damageable


func _ready() -> void:
	if movement_config == null:
		push_error("Player: movement_config is not assigned; player disabled.")
		set_physics_process(false)
		return
	for problem: String in movement_config.get_validation_errors():
		push_warning("Player: movement config: " + problem)

	_crouch = PlayerCrouch.new(self, _collision_shape, _visual, movement_config)
	_movement = PlayerMovement.new(self, movement_config, _crouch)
	_locomotion = LocomotionStateMachine.new()
	_movement.jumped.connect(jumped.emit)
	_locomotion.state_changed.connect(locomotion_state_changed.emit)
	_locomotion.landed.connect(landed.emit)
	_locomotion.aiming_changed.connect(aiming_changed.emit)
	_setup_weapons()
	_setup_health()

	if is_local:
		_setup_local_control()
	else:
		_local_control.queue_free()
		_local_control = null


func _physics_process(delta: float) -> void:
	if _intent_source != null:
		_intent_source.fill_intent(intent)
	simulate(intent, delta)


## One authoritative simulation tick. Later the server calls this with intents
## received over the network; the local client calls it for its own player.
func simulate(tick_intent: PlayerIntent, delta: float) -> void:
	if not is_alive():
		_simulate_dead(delta)
		return
	_movement.step(tick_intent, delta)
	_locomotion.update(is_on_floor(), velocity, _crouch.is_crouched,
			tick_intent.wants_run, tick_intent.wants_aim, movement_config.idle_speed_threshold)
	if _weapons != null:
		_weapons.step(tick_intent, delta, _crouch.current_height())


## Replaces where intents come from (scripted tests now, network later).
func set_intent_source(source: IntentSource) -> void:
	_intent_source = source


func get_locomotion_state() -> LocomotionState.State:
	return _locomotion.state


func is_aiming() -> bool:
	return _locomotion.is_aiming


func is_crouched() -> bool:
	return _crouch.is_crouched


func get_collision_height() -> float:
	return _crouch.current_height()


## Read-only for presentation (HUD); null when the player has no weapons.
func get_weapon_inventory() -> WeaponInventory:
	return _weapons.inventory if _weapons != null else null


## Where tracers are drawn from: the placeholder weapon's tip, or the shot's own
## start when there is no visible weapon. Presentation only; never a ray origin.
func get_tracer_start(result: ShotResult) -> Vector3:
	var weapon_visual: WeaponVisual = _visual.get_node_or_null("WeaponVisual") as WeaponVisual
	if weapon_visual == null or not weapon_visual.visible or weapon_visual.mesh == null:
		return result.start_position
	return weapon_visual.get_front_position()


## Authoritative resolution of a (possibly remote) shot request. Physics step only.
## A dead shooter's requests are rejected.
func resolve_shot(request: ShotRequest) -> ShotResult:
	if not is_alive():
		var rejected: ShotResult = ShotResult.new()
		rejected.shooter_peer_id = request.shooter_peer_id
		rejected.weapon_id = request.weapon_id
		rejected.shot_index = request.shot_index
		rejected.reject_reason = ShotValidator.SHOOTER_DEAD
		return rejected
	return _weapons.resolve(request, _crouch.current_height())


## True when the player has no health component (cannot die) or is alive.
func is_alive() -> bool:
	return _damageable == null or _damageable.health == null or _damageable.is_alive()


## Read-only for HUD/feedback; null when health is not set up.
func get_damageable() -> Damageable:
	return _damageable if _damageable != null and _damageable.health != null else null


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Dead tick: velocity zeroed, movement runs with a neutral intent (gravity keeps
## the body grounded), locomotion resolves from physics (IDLE once grounded),
## weapons are not stepped.
func _simulate_dead(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_movement.step(_neutral_intent, delta)
	velocity.x = 0.0
	velocity.z = 0.0
	_locomotion.update(is_on_floor(), velocity, _crouch.is_crouched, false, false,
			movement_config.idle_speed_threshold)


func _setup_health() -> void:
	if health_config == null:
		push_error("Player: health_config is not assigned; player cannot take damage.")
		return
	_alive_layer = collision_layer
	_damageable.entity_id = peer_id
	_damageable.display_name = "Player %d" % peer_id
	_damageable.setup(self, _crouch.current_height, health_config)
	_damageable.eliminated.connect(func(_event: DamageEvent) -> void: collision_layer = 0)


func _setup_local_control() -> void:
	var look: LookInput = _local_control.get_node("LookInput") as LookInput
	var rig: CameraRig = _local_control.get_node("CameraRig") as CameraRig
	_intent_source = _local_control.get_node("LocalInputSource") as IntentSource
	# Start looking the way the spawn point faces.
	look.yaw = rotation.y
	intent.look_yaw = rotation.y
	rig.follow(self, look)


func _setup_weapons() -> void:
	var definitions: Array[WeaponDefinition] = []
	for definition: WeaponDefinition in [primary_weapon, secondary_weapon]:
		if definition != null:
			for problem: String in definition.get_validation_errors():
				push_warning("Player: weapon %s: %s" % [definition.weapon_id, problem])
			definitions.append(definition)
	if definitions.is_empty():
		return
	if camera_config == null:
		push_error("Player: camera_config is required for shot validation; weapons disabled.")
		return
	_weapons = PlayerWeapons.new(self, peer_id, definitions, movement_config, camera_config)
	_weapons.weapon_event.connect(weapon_event.emit)
	_weapons.shot_resolved.connect(shot_resolved.emit)
	var weapon_visual: WeaponVisual = _visual.get_node_or_null("WeaponVisual") as WeaponVisual
	if weapon_visual != null:
		weapon_visual.setup(_weapons.inventory)
		weapon_event.connect(weapon_visual.on_weapon_event)
