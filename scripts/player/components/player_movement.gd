class_name PlayerMovement
extends RefCounted
## Movement simulation step: takes a PlayerIntent plus delta and moves the body.
## No camera, UI or Input references, so a server can run the same step with
## intents received over the network.

signal jumped

var _body: CharacterBody3D
var _config: PlayerMovementConfig
var _crouch: PlayerCrouch
var _time_since_grounded: float = 0.0
var _jump_used: bool = false


func _init(body: CharacterBody3D, config: PlayerMovementConfig, crouch: PlayerCrouch) -> void:
	_body = body
	_config = config
	_crouch = crouch
	_body.up_direction = Vector3.UP
	_body.floor_snap_length = config.floor_snap_length
	_body.floor_max_angle = deg_to_rad(config.floor_max_angle_degrees)
	_body.floor_constant_speed = true
	_body.floor_block_on_wall = true


func step(intent: PlayerIntent, delta: float) -> void:
	var grounded: bool = _body.is_on_floor()
	if grounded:
		_time_since_grounded = 0.0
		_jump_used = false
	else:
		_time_since_grounded += delta

	_crouch.update(intent.wants_crouch)

	var speed: float = MovementMath.target_speed(_config, _crouch.is_crouched,
			intent.wants_run, intent.wants_aim)
	var wish: Vector3 = MovementMath.wish_direction(intent.move, intent.look_yaw)
	var control: float = 1.0 if grounded else _config.air_control
	var horizontal: Vector3 = MovementMath.step_horizontal(
			Vector3(_body.velocity.x, 0.0, _body.velocity.z), wish * speed,
			_config.ground_acceleration * control, _config.ground_deceleration * control, delta)

	var vertical: float = _body.velocity.y
	if not grounded:
		vertical = MovementMath.apply_gravity(vertical, _config.gravity, _config.max_fall_speed, delta)

	var has_ground_support: bool = grounded or _time_since_grounded <= _config.coyote_time
	if intent.wants_jump and MovementMath.can_jump(has_ground_support, _crouch.is_crouched, _jump_used):
		vertical = _config.jump_velocity
		_jump_used = true
		jumped.emit()

	_body.velocity = Vector3(horizontal.x, vertical, horizontal.z)
	_body.move_and_slide()
	_update_facing(intent, wish, delta)


## Aiming: face the camera yaw. Otherwise: turn toward the movement direction.
func _update_facing(intent: PlayerIntent, wish: Vector3, delta: float) -> void:
	var target_yaw: float
	var rate: float
	if intent.wants_aim:
		target_yaw = intent.look_yaw
		rate = _config.aim_turn_rate
	elif wish.length_squared() > 0.0001:
		target_yaw = MovementMath.yaw_for_direction(wish)
		rate = _config.turn_rate
	else:
		return
	_body.rotation.y = MovementMath.approach_yaw(_body.rotation.y, target_yaw, rate, delta)
