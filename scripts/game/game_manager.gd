class_name GameManager
extends Node
## Session bootstrap: loads the level, spawns the local player at the level's
## PlayerSpawn marker and connects the client-side UI and shot effects. Match
## rules, teams and networking attach here in later phases. It also dispatches
## resolved hits to hit objects (the future damage-application point).

const SPAWN_MARKER_NAME: String = "PlayerSpawn"

@export var level_scene: PackedScene

var level: Node3D
var local_player: Player

@onready var _world: Node3D = $World
@onready var _spawner: PlayerSpawner = $PlayerSpawner
@onready var _debug_overlay: DebugOverlay = $DebugOverlay
@onready var _shot_effects: ShotEffects = $World/ShotEffects
@onready var _ammo_hud: AmmoHud = $HUD/AmmoHud


func _ready() -> void:
	if level_scene == null:
		push_error("GameManager: level_scene is not assigned.")
		return
	_spawner.player_spawned.connect(_on_player_spawned)
	level = level_scene.instantiate() as Node3D
	_world.add_child(level)

	var spawn: Marker3D = level.get_node_or_null(SPAWN_MARKER_NAME) as Marker3D
	if spawn == null:
		push_error("GameManager: level has no Marker3D named '%s'." % SPAWN_MARKER_NAME)
		return
	local_player = _spawner.spawn_player(1, true, spawn.global_transform)
	if local_player != null:
		_debug_overlay.set_player(local_player)


func _on_player_spawned(player: Player) -> void:
	player.shot_resolved.connect(_dispatch_hit)
	player.shot_resolved.connect(_show_shot_effects.bind(player))
	if player.is_local:
		_ammo_hud.set_player(player)


## Presentation only: tracers start at the shooter's weapon tip.
func _show_shot_effects(result: ShotResult, shooter: Player) -> void:
	_shot_effects.show_shot(result, shooter.get_tracer_start(result))


## Tells the hit object about an accepted hit. Nothing is applied here in Phase 2;
## this is where Phase 3 will apply damage (on the authority).
func _dispatch_hit(result: ShotResult) -> void:
	if result.accepted and result.is_hit and is_instance_valid(result.collider) \
			and result.collider.has_method(ShotResult.HIT_CALLBACK):
		result.collider.call(ShotResult.HIT_CALLBACK, result)
