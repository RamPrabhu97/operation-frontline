extends "res://tests/test_case.gd"
## Instantiates the real main scene headless and drives the player with scripted
## intents: settle, run into a wall, jump (with a mid-air re-press), crouch,
## headroom under the crawl gap, walk out and stand up. Checks bounds at the end.

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
const S = LocomotionState.State
## Front face of Block100 (1.0 m obstacle straight ahead of the spawn).
const WALL_FACE_Z: float = -11.25

var _tree: SceneTree
var _player: Player
var _source: IntentSource
var _states_seen: Dictionary = {}
var _landings: int = 0


func run(tree: SceneTree) -> void:
	_tree = tree
	var main: GameManager = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	tree.root.add_child(main)
	await _ticks(1)
	_player = main.local_player
	check(_player != null, "main scene spawned a local player")
	if _player == null:
		main.queue_free()
		return

	var spawn: Marker3D = main.level.get_node("PlayerSpawn") as Marker3D
	var offset: Vector3 = _player.global_position - spawn.global_position
	check(Vector2(offset.x, offset.z).length() < 0.01, "player spawned at PlayerSpawn")

	_source = ScriptedIntentSource.new()
	_player.add_child(_source)
	_player.set_intent_source(_source)
	_player.locomotion_state_changed.connect(func(_old: int, new_state: int) -> void: _states_seen[new_state] = true)
	_player.landed.connect(func(_speed: float) -> void: _landings += 1)
	var next: PlayerIntent = _source.get("next")

	await _ticks(10)
	check(_player.is_on_floor(), "player rests on the ground after spawn")
	check(_player.global_position.y > -0.05 and _player.global_position.y < 0.1, "no sinking into the ground")

	# Run forward (camera yaw 0 = -Z) into the 1.0 m block.
	next.move = Vector2(0, -1)
	next.wants_run = true
	await _ticks(75)
	var z: float = _player.global_position.z
	check(_states_seen.has(S.RUNNING), "RUNNING reached")
	check(z > WALL_FACE_Z, "did not pass through the wall (z=%.2f)" % z)
	check(z < WALL_FACE_Z + 0.6, "ran all the way to the wall (z=%.2f)" % z)

	next.move = Vector2.ZERO
	next.wants_run = false
	await _ticks(15)
	check(_player.get_locomotion_state() == S.IDLE, "decelerates to IDLE")

	# Jump once; press jump again while airborne; it must not re-jump.
	var landings_before: int = _landings
	var max_y: float = 0.0
	next.wants_jump = true
	for i: int in 40:
		if i == 8:
			next.wants_jump = true
		await _ticks(1)
		max_y = maxf(max_y, _player.global_position.y)
	check(_states_seen.has(S.JUMPING) and _states_seen.has(S.FALLING), "JUMPING and FALLING reached")
	check(max_y > 0.6 and max_y < 1.0, "single jump height (max_y=%.2f)" % max_y)
	check(_landings == landings_before + 1, "exactly one landing")
	check(_player.is_on_floor(), "back on the ground after the jump")

	# Crouch: smaller capsule, CROUCHING, and no jump while crouched.
	next.wants_crouch = true
	await _ticks(5)
	var cfg: PlayerMovementConfig = _player.movement_config
	check(_player.is_crouched() and _player.get_locomotion_state() == S.CROUCHING, "crouch works")
	check_near(_player.get_collision_height(), cfg.crouch_height, 0.001, "crouch shrinks the capsule")
	next.wants_jump = true
	await _ticks(5)
	check(_player.global_position.y < 0.1, "cannot jump while crouched")

	# Under the crawl gap roof, releasing crouch must keep the player crouched.
	var roof: Node3D = main.level.get_node("CrawlGap/CrawlRoof") as Node3D
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(roof.global_position.x, 0.02, roof.global_position.z)
	_player.reset_physics_interpolation()
	await _ticks(3)
	next.wants_crouch = false
	await _ticks(5)
	check(_player.is_crouched(), "stays crouched under the low ceiling")

	# Walk out (+Z) with crouch released: stands up automatically once clear.
	next.move = Vector2(0, 1)
	await _ticks(50)
	next.move = Vector2.ZERO
	await _ticks(3)
	check(not _player.is_crouched(), "stands up after leaving the low ceiling")
	check_near(_player.get_collision_height(), cfg.standing_height, 0.001, "capsule restored to standing")

	var p: Vector3 = _player.global_position
	check(absf(p.x) < 30.0 and absf(p.z) < 30.0 and p.y > -0.5 and p.y < 3.0, "player within level bounds %s" % p)

	main.queue_free()
	await _ticks(1)


func _ticks(count: int) -> void:
	for _i: int in count:
		await _tree.physics_frame
