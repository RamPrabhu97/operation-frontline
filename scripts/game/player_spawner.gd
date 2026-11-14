class_name PlayerSpawner
extends Node
## The single place players are created. In the networking phase this becomes
## server-driven spawning (e.g. via MultiplayerSpawner); callers keep using
## spawn_player() and do not change.

signal player_spawned(player: Player)
signal player_respawned(player: Player)

@export var player_scene: PackedScene
## Node that spawned players are parented to (must be a Node3D at the world origin).
@export var spawn_parent: Node3D


func spawn_player(peer_id: int, is_local: bool, spawn_transform: Transform3D) -> Player:
	if player_scene == null or spawn_parent == null:
		push_error("PlayerSpawner: player_scene or spawn_parent is not assigned.")
		return null
	var player: Player = player_scene.instantiate() as Player
	if player == null:
		push_error("PlayerSpawner: player_scene root is not a Player.")
		return null
	player.name = "Player_%d" % peer_id
	player.peer_id = peer_id
	player.is_local = is_local
	# Set before entering the tree so _ready (and the camera/look setup) sees it.
	player.transform = spawn_parent.global_transform.affine_inverse() * spawn_transform
	spawn_parent.add_child(player)
	player.reset_physics_interpolation()
	DebugLog.info("Spawned %s at %s" % [player.name, spawn_transform.origin])
	player_spawned.emit(player)
	return player


## Respawns an existing (eliminated) player at spawn_transform. The entity is
## reused (same peer_id, signals and HUD wiring); Player.reset_for_respawn()
## restores health, ammo, stance and state.
func respawn_player(player: Player, spawn_transform: Transform3D) -> void:
	player.reset_for_respawn(spawn_transform)
	DebugLog.info("Respawned %s at %s" % [player.name, spawn_transform.origin])
	player_respawned.emit(player)
