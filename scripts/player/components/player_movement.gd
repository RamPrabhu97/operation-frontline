class_name PlayerMovement
extends RefCounted
## Movement simulation step: takes a PlayerIntent plus delta and moves the body.
## No camera, UI or Input references, so a server can run the same step with
## intents received over the network.

signal jumped

## Rises smaller than this are ignored (floor snapping already handles them).
const STEP_MIN_HEIGHT: float = 0.02
## Tiny extra lift so the capsule clears the ledge corner during the horizontal move.
const STEP_CLEARANCE: float = 0.005

var _body: CharacterBody3D
var _config: PlayerMovementConfig
var _crouch: PlayerCrouch
var _time_since_grounded: float = 0.0
var _jump_used: bool = false
## Fed to step() while dead: no actions.
var _neutral_intent: PlayerIntent = PlayerIntent.new()


func _init(body: CharacterBody3D, config: PlayerMovementConfig, crouch: PlayerCrouch) -> void:
	_body = body
	_config = config
	_crouch = crouch
	_body.up_direction = Vector3.UP
	_body.floor_snap_length = config.floor_snap_length
	_body.floor_max_angle = deg_to_rad(config.floor_max_angle_degrees)
	_body.floor_constant_speed = true
	_body.floor_block_on_wall = true


## Dead tick: horizontal velocity zeroed and a neutral (no-action) intent, so
## only gravity acts and the body stays grounded. The stance at death is kept
## (a body does not stand up); respawn forces standing.
func step_dead(delta: float) -> void:
	_body.velocity.x = 0.0
	_body.velocity.z = 0.0
	_neutral_intent.wants_crouch = _crouch.is_crouched
	step(_neutral_intent, delta)
	_body.velocity.x = 0.0
	_body.velocity.z = 0.0


## Respawn: forget coyote time and jump state.
func reset() -> void:
	_time_since_grounded = 0.0
	_jump_used = false


func is_on_floor() -> bool:
	return _body.is_on_floor()


func save_state(state: PlayerSimState) -> void:
	state.on_floor = _body.is_on_floor()
	state.time_since_grounded = _time_since_grounded
	state.jump_used = _jump_used


## Loads the timers, then sets the body's on-floor flag (no setter exists): a
## floor snap when grounded, a tiny upward move without snapping when airborne.
## Body transform and velocity must already be applied; they are restored after.
func load_state(state: PlayerSimState) -> void:
	_time_since_grounded = state.time_since_grounded
	_jump_used = state.jump_used
	var transform: Transform3D = _body.global_transform
	var velocity: Vector3 = _body.velocity
	if state.on_floor and not _body.is_on_floor():
		_body.apply_floor_snap()
	elif not state.on_floor and _body.is_on_floor():
		var snap: float = _body.floor_snap_length
		_body.floor_snap_length = 0.0
		_body.velocity = Vector3.UP * 0.01 # a zero move would not refresh the flags
		_body.move_and_slide()
		_body.floor_snap_length = snap
	_body.global_transform = transform
	_body.velocity = velocity


func step(intent: PlayerIntent, delta: float) -> void:
	# Rebuild the rotation from the yaw alone, so a tick depends only on
	# (yaw, position): a restored PlayerSimState then reproduces it exactly.
	_body.rotation = Vector3(0.0, _body.rotation.y, 0.0)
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
	if grounded and vertical <= 0.0:
		_try_step_up(horizontal, delta)
	_body.move_and_slide()
	_update_facing(intent, wish, delta)


## Small-ledge step-up. If this tick's horizontal motion is blocked by a wall-like
## surface, and the body could stand on top of it within max_step_height (with
## headroom), lift the body onto it. move_and_slide then does the horizontal move
## and floor snapping keeps it there. Physics interpolation smooths the lift visually.
func _try_step_up(horizontal: Vector3, delta: float) -> void:
	if _config.max_step_height <= 0.0 or horizontal.length_squared() < 0.0001:
		return
	var from: Transform3D = _body.global_transform
	var motion: Vector3 = horizontal * delta
	var blocked: KinematicCollision3D = KinematicCollision3D.new()
	if not _body.test_move(from, motion, blocked, 0.001, false, 4) or not _hits_wall(blocked):
		return
	var lift: Vector3 = Vector3.UP * _config.max_step_height
	if _body.test_move(from, lift):
		return # No headroom to rise.
	var raised: Transform3D = from.translated(lift)
	# Probe far enough that the capsule's axis ends up over the ledge.
	var probe: Vector3 = horizontal.normalized() * (_config.capsule_radius + motion.length())
	if _body.test_move(raised, probe):
		return # Still blocked when raised: too tall to step.
	var ahead: Transform3D = raised.translated(probe)
	var ground: KinematicCollision3D = KinematicCollision3D.new()
	if not _body.test_move(ahead, -lift, ground):
		return
	if ground.get_normal().angle_to(Vector3.UP) > _body.floor_max_angle:
		return
	var step_height: float = _config.max_step_height - ground.get_travel().length()
	if step_height > STEP_MIN_HEIGHT:
		_body.global_position.y += step_height + STEP_CLEARANCE


func _hits_wall(collision: KinematicCollision3D) -> bool:
	for i: int in collision.get_collision_count():
		var normal: Vector3 = collision.get_normal(i)
		if normal.y > -0.5 and normal.angle_to(Vector3.UP) > _body.floor_max_angle:
			return true
	return false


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
