class_name Player
extends CharacterBody3D
## Player root: node wiring plus the public API. The tick itself (gate ->
## movement -> locomotion -> weapons, dead tick) lives in PlayerSimulation; life
## and hittability in PlayerLife. It owns gameplay state; camera/UI only read it.
## Input and camera nodes live under LocalControl and exist only on the locally
## controlled instance.

signal locomotion_state_changed(old_state: LocomotionState.State, new_state: LocomotionState.State)
signal landed(impact_speed: float)
signal aiming_changed(is_aiming: bool)
signal jumped
signal weapon_event(event: WeaponEvent)
signal shot_resolved(result: ShotResult)
## After reset_for_respawn(): presentation refreshes (HUD, weapon visual).
signal respawned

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
## False on network-driven instances: the tick still fills the intent (if a
## source is set) but does not simulate (remote proxies, Phase 4B local player).
var simulation_enabled: bool = true

var _intent_source: IntentSource
var _sim: PlayerSimulation
var _life: PlayerLife
var _look: LookInput

@onready var _visual: Node3D = $Visual
@onready var _weapon_visual: WeaponVisual = _visual.get_node_or_null("WeaponVisual") as WeaponVisual
@onready var _local_control: Node = $LocalControl


func _ready() -> void:
	_sim = PlayerSimulation.create(self, $CollisionShape as CollisionShape3D, _visual, movement_config)
	if _sim == null:
		set_physics_process(false)
		return
	_sim.movement.jumped.connect(jumped.emit)
	_sim.locomotion.state_changed.connect(locomotion_state_changed.emit)
	_sim.locomotion.landed.connect(landed.emit)
	_sim.locomotion.aiming_changed.connect(aiming_changed.emit)
	_setup_weapons()
	_life = PlayerLife.create(self, $Damageable as Damageable, peer_id, _sim.crouch.current_height, health_config)
	if is_local:
		_setup_local_control()
	else:
		_local_control.queue_free()
		_local_control = null


func _physics_process(delta: float) -> void:
	if _intent_source != null:
		_intent_source.fill_intent(intent)
	if simulation_enabled:
		simulate(intent, delta)


## One authoritative simulation tick. Later the server calls this with intents
## received over the network; the local client calls it for its own player.
func simulate(tick_intent: PlayerIntent, delta: float) -> void:
	_sim.step(tick_intent, delta, is_alive())


## Replaces where intents come from (scripted tests now, network later).
func set_intent_source(source: IntentSource) -> void:
	_intent_source = source


func get_intent_source() -> IntentSource:
	return _intent_source


## Network sessions disable weapons until Phase 6.
func set_combat_enabled(enabled: bool) -> void:
	_sim.combat_enabled = enabled


## Shows a state received from the server (no simulation, no physics).
func show_network_state(position: Vector3, yaw: float, crouched: bool, aiming: bool,
		locomotion: LocomotionState.State) -> void:
	global_position = position
	rotation = Vector3(0.0, yaw, 0.0)
	_sim.show_state(crouched, aiming, locomotion)


func get_locomotion_state() -> LocomotionState.State:
	return _sim.locomotion.state


func is_aiming() -> bool:
	return _sim.locomotion.is_aiming


func is_crouched() -> bool:
	return _sim.crouch.is_crouched


func get_collision_height() -> float:
	return _sim.crouch.current_height()


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Read-only for presentation (HUD); null when the player has no weapons.
func get_weapon_inventory() -> WeaponInventory:
	return _sim.weapons.inventory if _sim.weapons != null else null


## Where tracers are drawn from: the placeholder weapon's tip, or the shot's own
## start when there is no visible weapon. Presentation only; never a ray origin.
func get_tracer_start(result: ShotResult) -> Vector3:
	return _weapon_visual.tracer_start(result) if _weapon_visual != null else result.start_position


## Authoritative resolution of a (possibly remote) shot request. Physics step only.
## A dead shooter's requests are rejected.
func resolve_shot(request: ShotRequest) -> ShotResult:
	return _sim.resolve_shot(request, is_alive())


## Simulation state for prediction and determinism tests (see PlayerSimState).
func capture_sim_state(state: PlayerSimState) -> void:
	_sim.save_state(state)


func apply_sim_state(state: PlayerSimState) -> void:
	_sim.load_state(state)


## Prediction replay: presentation signals are blocked while true.
func set_presentation_muted(muted: bool) -> void:
	_sim.set_signals_blocked(muted)


## Hides a prediction correction: the visual is drawn offset from the body.
func set_visual_offset(offset: Vector3) -> void:
	_visual.position = offset


## True when the player has no health set up (cannot die) or is alive.
func is_alive() -> bool:
	return _life == null or _life.is_alive()


## Read-only for HUD/feedback; null when health is not set up.
func get_damageable() -> Damageable:
	return _life.damageable if _life != null else null


## Respawn reset (authority). Called only through PlayerSpawner.respawn_player():
## new transform, full health and starting ammo, standing, still, IDLE, not
## aiming, intent cleared, hittable again. Held actions must be released first.
func reset_for_respawn(spawn_transform: Transform3D) -> void:
	_sim.reset(spawn_transform)
	intent.reset_to_look(rotation.y)
	if _look != null:
		_look.face(rotation.y)
	if _intent_source != null:
		_intent_source.reset_held_state()
	if _life != null:
		_life.restore()
	reset_physics_interpolation()
	respawned.emit()


func _setup_local_control() -> void:
	_look = _local_control.get_node("LookInput") as LookInput
	_intent_source = _local_control.get_node("LocalInputSource") as IntentSource
	# Start looking the way the spawn point faces.
	_look.yaw = rotation.y
	intent.look_yaw = rotation.y
	(_local_control.get_node("CameraRig") as CameraRig).follow(self, _look)


func _setup_weapons() -> void:
	_sim.weapons = PlayerWeapons.create(self, peer_id, [primary_weapon, secondary_weapon],
			movement_config, camera_config)
	if _sim.weapons == null:
		return
	_sim.weapons.weapon_event.connect(weapon_event.emit)
	_sim.weapons.shot_resolved.connect(shot_resolved.emit)
	if _weapon_visual != null:
		_weapon_visual.setup(_sim.weapons.inventory)
		_weapon_visual.follow(weapon_event, respawned)
