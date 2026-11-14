extends "res://tests/test_case.gd"
## Phase 2.1: the placeholder weapon's visual offset is presentation only. Shots
## must start at WeaponDefinition.muzzle_offset no matter where the box is drawn,
## and the box must sit outside the capsule and on screen (hip and aimed).

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
const CAPSULE_RADIUS: float = 0.35

var _tree: SceneTree
var _main: GameManager
var _player: Player
var _rig: CameraRig
var _next: PlayerIntent
var _visual: WeaponVisual
var _last: ShotResult


func run(tree: SceneTree) -> void:
	_tree = tree
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(_main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(_main)
	await _ticks(2)
	_player = _main.local_player
	_rig = _player.get_node("LocalControl/CameraRig") as CameraRig
	_visual = _player.get_node("Visual/WeaponVisual") as WeaponVisual
	var source: IntentSource = ScriptedIntentSource.new()
	_player.add_child(source)
	_player.set_intent_source(source)
	_next = source.get("next")
	_player.shot_resolved.connect(func(result: ShotResult) -> void: _last = result)
	await _ticks(10) # settle on the ground

	var inventory: WeaponInventory = _player.get_weapon_inventory()
	var rifle: WeaponDefinition = inventory.slots[0]
	check(not rifle.visual_offset.is_zero_approx(), "rifle has a visual offset configured")
	var expected_muzzle: Vector3 = _player.global_transform * rifle.muzzle_offset
	await _fire_once()
	check(_last != null and _last.start_position.is_equal_approx(expected_muzzle),
			"shot starts at body transform x muzzle_offset (%s vs %s)" % [_last.start_position if _last else null, expected_muzzle])
	check(_visual.get_front_position().distance_to(expected_muzzle) > 0.2,
			"the drawn box front is away from the muzzle (offset applied visually)")

	# Move the box far away: the muzzle must not follow.
	var saved: Vector3 = rifle.visual_offset
	rifle.visual_offset = Vector3(2.0, 1.0, -1.0)
	_visual.setup(inventory)
	await _fire_once()
	check(_last.start_position.is_equal_approx(expected_muzzle), "changing visual_offset does not move the shot muzzle")
	rifle.visual_offset = saved
	_visual.setup(inventory)

	_check_placement("rifle")
	_next.wants_aim = true
	await _ticks(30)
	_check_on_screen("rifle, aimed")
	_next.wants_aim = false
	await _ticks(30)
	_check_on_screen("rifle, hip")
	_next.requested_weapon_slot = 1
	await _ticks(15)
	_check_placement("pistol")
	_check_on_screen("pistol, hip")
	_main.queue_free()
	await _ticks(1)


func _check_placement(label: String) -> void:
	var local: Vector3 = _player.global_transform.affine_inverse() * _visual.global_position
	var half_width: float = (_visual.mesh as BoxMesh).size.x * 0.5
	check(_visual.visible and Vector2(local.x, local.z).length() > CAPSULE_RADIUS + half_width
			and local.x > CAPSULE_RADIUS, "%s box sits outside the capsule on the right (x %.2f)" % [label, local.x])


func _check_on_screen(label: String) -> void:
	var camera: Camera3D = _rig.get_camera()
	var front: Vector3 = _visual.get_front_position()
	var screen: Vector2 = camera.unproject_position(front)
	var size: Vector2 = Vector2(camera.get_viewport().get_visible_rect().size)
	check(not camera.is_position_behind(front) and Rect2(Vector2.ZERO, size).has_point(screen),
			"%s: box front is on screen (%s)" % [label, screen])


func _fire_once() -> void:
	_last = null
	_next.wants_fire = true
	await _ticks(1)
	_next.wants_fire = false
	await _ticks(4)


## Advances physics ticks, aiming from the real camera along its forward ray.
func _ticks(count: int) -> void:
	for i: int in count:
		if _rig != null:
			_next.aim_origin = _rig.get_aim_origin()
			_next.aim_direction = _rig.get_aim_direction()
		await _tree.physics_frame
