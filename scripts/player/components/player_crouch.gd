class_name PlayerCrouch
extends RefCounted
## Crouch stance: resizes the collision capsule (feet stay planted) and refuses to
## stand up when there is no headroom.

var is_crouched: bool = false

var _body: CharacterBody3D
var _shape_node: CollisionShape3D
var _shape: CapsuleShape3D
var _visual: Node3D
var _config: PlayerMovementConfig


func _init(body: CharacterBody3D, shape_node: CollisionShape3D, visual: Node3D,
		config: PlayerMovementConfig) -> void:
	_body = body
	_shape_node = shape_node
	_visual = visual
	_config = config
	# Each player needs its own shape instance, since the height changes at runtime.
	_shape = CapsuleShape3D.new()
	_shape.radius = config.capsule_radius
	_shape_node.shape = _shape
	_apply_height(config.standing_height)


## Hold-to-crouch: crouch immediately, stand only when there is room.
func update(wants_crouch: bool) -> void:
	if wants_crouch and not is_crouched:
		is_crouched = true
		_apply_height(_config.crouch_height)
	elif not wants_crouch and is_crouched and has_headroom():
		is_crouched = false
		_apply_height(_config.standing_height)


## True when the full standing capsule would fit. Sweeps the current (crouched)
## capsule upward by the height difference; any hit means a ceiling is in the way.
func has_headroom() -> bool:
	var rise: float = _config.standing_height - _config.crouch_height
	return not _body.test_move(_body.global_transform, Vector3.UP * rise)


## Respawn: back to the standing capsule unconditionally (spawn points have headroom).
func force_stand() -> void:
	is_crouched = false
	_apply_height(_config.standing_height)


## State restore: crouched or standing capsule, unconditionally.
func set_crouched(value: bool) -> void:
	if value != is_crouched:
		is_crouched = value
		_apply_height(_config.crouch_height if value else _config.standing_height)


func current_height() -> float:
	return _shape.height


func _apply_height(height: float) -> void:
	_shape.height = height
	# Body origin is at the feet, so the capsule centre sits at half height.
	_shape_node.position = Vector3(0.0, height * 0.5, 0.0)
	# The visual pivot is at the feet too, so scaling keeps the feet planted.
	_visual.scale = Vector3(1.0, height / _config.standing_height, 1.0)
