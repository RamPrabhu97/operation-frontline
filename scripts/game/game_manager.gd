class_name GameManager
extends Node
## Session bootstrap: loads the level, spawns the local player at the level's
## PlayerSpawn marker and connects the client-side UI. Match rules, teams and
## networking will attach here in later phases.

const SPAWN_MARKER_NAME: String = "PlayerSpawn"

@export var level_scene: PackedScene

var level: Node3D
var local_player: Player

@onready var _world: Node3D = $World
@onready var _spawner: PlayerSpawner = $PlayerSpawner
@onready var _debug_overlay: DebugOverlay = $DebugOverlay


func _ready() -> void:
	if level_scene == null:
		push_error("GameManager: level_scene is not assigned.")
		return
	level = level_scene.instantiate() as Node3D
	_world.add_child(level)

	var spawn: Marker3D = level.get_node_or_null(SPAWN_MARKER_NAME) as Marker3D
	if spawn == null:
		push_error("GameManager: level has no Marker3D named '%s'." % SPAWN_MARKER_NAME)
		return
	local_player = _spawner.spawn_player(1, true, spawn.global_transform)
	if local_player != null:
		_debug_overlay.set_player(local_player)
