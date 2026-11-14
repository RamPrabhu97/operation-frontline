class_name GameManager
extends Node
## Session bootstrap: loads the level, spawns the local player at the level's
## PlayerSpawn marker and connects the client-side UI and shot effects. Owns the
## single DamageSystem: resolved hits are applied in _dispatch_hit() (the only
## shot damage call site), hazard fixtures get the system injected. Match rules,
## teams and networking attach here in later phases.

const SPAWN_MARKER_NAME: String = "PlayerSpawn"

@export var level_scene: PackedScene
@export var health_config: HealthConfig

var level: Node3D
var local_player: Player
## The damage authority for this session (the server's, once networking exists).
var damage_system: DamageSystem

@onready var _world: Node3D = $World
@onready var _spawner: PlayerSpawner = $PlayerSpawner
@onready var _debug_overlay: DebugOverlay = $DebugOverlay
@onready var _shot_effects: ShotEffects = $World/ShotEffects
@onready var _ammo_hud: AmmoHud = $HUD/AmmoHud


func _ready() -> void:
	if level_scene == null or health_config == null:
		push_error("GameManager: level_scene or health_config is not assigned.")
		return
	for problem: String in health_config.get_validation_errors():
		push_warning("GameManager: health config: " + problem)
	damage_system = DamageSystem.new(health_config)
	_spawner.player_spawned.connect(_on_player_spawned)
	level = level_scene.instantiate() as Node3D
	_world.add_child(level)
	_setup_fixtures()

	var spawn: Marker3D = level.get_node_or_null(SPAWN_MARKER_NAME) as Marker3D
	if spawn == null:
		push_error("GameManager: level has no Marker3D named '%s'." % SPAWN_MARKER_NAME)
		return
	local_player = _spawner.spawn_player(1, true, spawn.global_transform)
	if local_player != null:
		_debug_overlay.set_player(local_player)


func _on_player_spawned(player: Player) -> void:
	if player.get_damageable() != null:
		damage_system.register(player.get_damageable())
	player.shot_resolved.connect(_dispatch_hit)
	player.shot_resolved.connect(_show_shot_effects.bind(player))
	if player.is_local:
		_ammo_hud.set_player(player)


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
	for volume: DamageVolume in get_tree().get_nodes_in_group(DamageVolume.GROUP):
		volume.damage_system = damage_system
