extends "res://tests/test_case.gd"
## Step-up in the real test level: the 0.3 m step is walkable, the 0.5 m block is
## not, no step-up while airborne, and step-up respects headroom for the current
## capsule (standing blocked under the 2.0 m ceiling, crouched allowed).

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
## Front face of the obstacle row (Step030, Block050, ...).
const ROW_FACE_Z: float = -11.25

var _tree: SceneTree
var _player: Player
var _next: PlayerIntent


func run(tree: SceneTree) -> void:
	_tree = tree
	var main: GameManager = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(main)
	await _ticks(1)
	_player = main.local_player
	var source: IntentSource = ScriptedIntentSource.new()
	_player.add_child(source)
	_player.set_intent_source(source)
	_next = source.get("next")

	var y: float = await _walk(Vector3(-6, 0.02, ROW_FACE_Z + 1.0), false, 18)
	check(y > 0.27 and y < 0.34 and _player.is_on_floor() and _player.global_position.z < ROW_FACE_Z,
			"walks onto the 0.3 m step without jumping (y=%.2f)" % y)

	y = await _walk(Vector3(-3, 0.02, ROW_FACE_Z + 1.0), false, 18)
	check(y < 0.05 and _player.global_position.z > ROW_FACE_Z, "0.5 m block still blocks (y=%.2f)" % y)

	# Airborne against the 0.3 m step face: must not be lifted while in the air.
	_next.move = Vector2(0, -1)
	_place(Vector3(-6, 0.2, ROW_FACE_Z + 0.37))
	# Refresh floor state after the teleport. A small upward velocity disables floor
	# snapping, which would otherwise pull the body down onto the ground.
	_player.velocity = Vector3(0, 0.01, 0)
	_player.move_and_slide()
	check(not _player.is_on_floor(), "test setup: player is airborne")
	_player.velocity = Vector3(0, 0, -2)
	var max_y: float = 0.0
	for _i: int in 3:
		await _ticks(1)
		max_y = maxf(max_y, _player.global_position.y)
	check(max_y <= 0.201, "no step-up while airborne (max_y=%.3f)" % max_y)
	await _ticks(15)
	check(_player.global_position.y > 0.27, "steps up once grounded again")

	var low_step: Node3D = main.level.get_node("StepUnderCeiling/LowStep") as Node3D
	var face_z: float = low_step.global_position.z + 0.75
	y = await _walk(Vector3(22, 0.02, face_z + 1.0), false, 18)
	check(y < 0.05 and _player.global_position.z > face_z,
			"standing: no step-up without headroom (y=%.2f)" % y)
	y = await _walk(Vector3(22, 0.02, face_z + 1.0), true, 30)
	check(y > 0.27 and _player.is_crouched(), "crouched: steps up where the crouched capsule fits (y=%.2f)" % y)

	# Ramp and stairs still work: walk up to the platform (top 2.73 m) and landing (1.2 m).
	y = await _walk(Vector3(-20, 0.02, 5.0), false, 95)
	check(absf(y - 2.73) < 0.05 and _player.is_on_floor(), "walks up the 20 deg ramp (y=%.2f)" % y)
	y = await _walk(Vector3(-25, 0.02, 4.0), false, 45)
	check(absf(y - 1.2) < 0.05 and _player.is_on_floor(), "walks up the staircase (y=%.2f)" % y)

	main.queue_free()
	await _ticks(1)


## Places the player, walks forward (-Z) for `ticks`, settles, returns final height.
func _walk(start: Vector3, crouched: bool, ticks: int) -> float:
	_next.move = Vector2.ZERO
	_next.wants_crouch = crouched
	_place(start)
	await _ticks(5)
	_next.move = Vector2(0, -1)
	await _ticks(ticks)
	_next.move = Vector2.ZERO
	await _ticks(8)
	return _player.global_position.y


func _place(position: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = position
	_player.reset_physics_interpolation()


func _ticks(count: int) -> void:
	for _i: int in count:
		await _tree.physics_frame
