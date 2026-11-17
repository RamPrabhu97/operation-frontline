class_name GameManager
extends Node
## Session bootstrap: loads the level, spawns the local player at the level's
## PlayerSpawn marker and connects the client-side UI and shot effects. Owns the
## single DamageSystem: resolved hits are applied in _dispatch_hit() (the only
## shot damage call site), hazard fixtures get the system injected. Network
## sessions (Phase 4): with `launch` set by the main menu, a NetworkGame child
## runs the session and players are spawned per network slot; combat stays
## disabled until Phase 6. Without `launch` the offline path is unchanged.

const SPAWN_MARKER_NAME: String = "PlayerSpawn"
## Level node holding the network spawn markers (slot % count picks one).
const NET_SPAWNS_NAME: String = "NetSpawns"
## Slots beyond the marker count are pushed back this far per extra round (m).
const SPAWN_ROUND_OFFSET: float = 1.5
const NAME_TAG_HEIGHT: float = 2.15

@export var level_scene: PackedScene
@export var health_config: HealthConfig

var level: Node3D
var local_player: Player
## The damage authority for this session (the server's, once networking exists).
var damage_system: DamageSystem
## Simulation-timed respawns for players and fixtures; stepped from _physics_process.
var respawn_controller: RespawnController
## Network session settings from the main menu; null = offline (the default).
var launch: NetLaunchOptions
var network: NetworkGame

@onready var _world: Node3D = $World
@onready var _spawner: PlayerSpawner = $PlayerSpawner
@onready var _debug_overlay: DebugOverlay = $DebugOverlay
@onready var _shot_effects: ShotEffects = $World/ShotEffects
@onready var _hud: Hud = $HUD


func _ready() -> void:
	set_physics_process(false)
	if level_scene == null or health_config == null:
		push_error("GameManager: level_scene or health_config is not assigned.")
		return
	for problem: String in health_config.get_validation_errors():
		push_warning("GameManager: health config: " + problem)
	damage_system = DamageSystem.new(health_config)
	respawn_controller = RespawnController.new(health_config.respawn_delay)
	# Runs before the players' own physics tick (parent first), only while needed.
	respawn_controller.respawn_scheduled.connect(func(_d: Damageable) -> void: set_physics_process(true))
	_spawner.player_spawned.connect(_on_player_spawned)
	level = level_scene.instantiate() as Node3D
	_world.add_child(level)
	_setup_fixtures()
	if launch != null:
		network = NetworkGame.new()
		network.name = "Network"
		add_child(network)
		network.start(self, launch)
		return

	var spawn: Marker3D = level.get_node_or_null(SPAWN_MARKER_NAME) as Marker3D
	if spawn == null:
		push_error("GameManager: level has no Marker3D named '%s'." % SPAWN_MARKER_NAME)
		return
	local_player = _spawner.spawn_player(1, true, spawn.global_transform)
	if local_player != null:
		_debug_overlay.set_player(local_player)


func _physics_process(delta: float) -> void:
	respawn_controller.step(delta)
	if not respawn_controller.has_pending():
		set_physics_process(false)


## Where a player (re)spawns. Single replaceable rule: teams plug in here later.
func select_spawn_point(_player: Player) -> Transform3D:
	return (level.get_node(SPAWN_MARKER_NAME) as Marker3D).global_transform


## Network spawn point for a slot (deterministic): marker slot % count, pushed
## back SPAWN_ROUND_OFFSET per extra round so no two slots share a spot.
func spawn_point_for_slot(slot: int) -> Transform3D:
	var markers: Node = level.get_node(NET_SPAWNS_NAME)
	var marker: Marker3D = markers.get_child(slot % markers.get_child_count()) as Marker3D
	var spawn: Transform3D = marker.global_transform
	spawn.origin += spawn.basis.z * SPAWN_ROUND_OFFSET * (slot / markers.get_child_count())
	return spawn


## Network sessions: every player (local, server-simulated or remote proxy) is
## created here through the PlayerSpawner, with combat disabled until Phase 6.
func spawn_network_player(peer_id: int, slot: int, is_local: bool, display_name: String) -> Player:
	var player: Player = _spawner.spawn_player(peer_id, is_local, spawn_point_for_slot(slot))
	player.set_combat_enabled(false)
	if is_local:
		_debug_overlay.set_player(player)
	else:
		var tag: Label3D = Label3D.new()
		tag.text = display_name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = Vector3(0, NAME_TAG_HEIGHT, 0)
		tag.pixel_size = 0.004
		player.add_child(tag)
	return player


## Called by NetworkGame once the session runs: network HUD note and overlay stats.
func on_network_started(session: NetSession) -> void:
	_hud.show_network_mode("%s · Combat arrives in Phase 6" % NetRole.display_name(session.role))
	_debug_overlay.set_network(session)


func _on_player_spawned(player: Player) -> void:
	if player.get_damageable() != null:
		damage_system.register(player.get_damageable())
		respawn_controller.track(player.get_damageable(), _respawn_player.bind(player))
	player.shot_resolved.connect(_dispatch_hit)
	player.shot_resolved.connect(_show_shot_effects.bind(player))
	if player.is_local and launch == null:
		_hud.bind_player(player, damage_system, respawn_controller)


func _respawn_player(player: Player) -> void:
	_spawner.respawn_player(player, select_spawn_point(player))


## Presentation only: tracers start at the shooter's weapon tip.
func _show_shot_effects(result: ShotResult, shooter: Player) -> void:
	_shot_effects.show_shot(result, shooter.get_tracer_start(result))


## The single shot-damage call site (authority). Damage goes through the
## DamageSystem; plain hit objects (ShootingTarget) are also told about the hit.
func _dispatch_hit(result: ShotResult) -> void:
	damage_system.apply_shot(result)
	if result.accepted and result.is_hit and is_instance_valid(result.collider) \
			and result.collider.has_method(ShotResult.HIT_CALLBACK):
		result.collider.call(ShotResult.HIT_CALLBACK, result)


## Test fixtures in the level (not players): dummies join the damage registry,
## hazard volumes get the damage authority injected. One tree query at load.
func _setup_fixtures() -> void:
	for dummy: TrainingDummy in get_tree().get_nodes_in_group(TrainingDummy.GROUP):
		damage_system.register(dummy.get_damageable())
		respawn_controller.track(dummy.get_damageable(), dummy.respawn)
	for volume: DamageVolume in get_tree().get_nodes_in_group(DamageVolume.GROUP):
		if launch == null: # network sessions: no damage until Phase 6
			volume.damage_system = damage_system
