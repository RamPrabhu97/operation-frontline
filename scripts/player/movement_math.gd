class_name MovementMath
extends RefCounted
## Pure movement rules. No nodes, no Input, no camera: these functions can run
## on a server or in a headless test with identical results.


## Target ground speed for the current stance. Running is ignored while crouched,
## so pressing crouch while running drops straight to crouch speed.
static func target_speed(config: PlayerMovementConfig, is_crouched: bool,
		wants_run: bool, is_aiming: bool) -> float:
	var speed: float = config.walk_speed
	if is_crouched:
		speed = config.crouch_speed
	elif wants_run:
		speed = config.run_speed
	if is_aiming:
		speed *= config.aim_speed_multiplier
	return speed


## World-space wish direction on the XZ plane. Untrusted input is clamped to length 1,
## so a diagonal can never be faster than a straight line.
static func wish_direction(move: Vector2, look_yaw: float) -> Vector3:
	var clamped: Vector2 = move.limit_length(1.0)
	return Vector3(clamped.x, 0.0, clamped.y).rotated(Vector3.UP, look_yaw)


## Moves horizontal velocity toward the target. Accelerates when speeding up or
## turning, decelerates when slowing down. Never snaps instantly.
static func step_horizontal(current: Vector3, target: Vector3, acceleration: float,
		deceleration: float, delta: float) -> Vector3:
	var rate: float = acceleration
	if target.length_squared() < current.length_squared():
		rate = deceleration
	return current.move_toward(target, rate * delta)


## Vertical velocity after gravity, limited to max_fall_speed.
static func apply_gravity(vertical_velocity: float, gravity: float,
		max_fall_speed: float, delta: float) -> float:
	return maxf(vertical_velocity - gravity * delta, -max_fall_speed)


## A jump needs ground (or coyote time), no jump already used since leaving the
## ground, and the player must not be crouched (also blocks a blocked-crouch jump).
static func can_jump(has_ground_support: bool, is_crouched: bool, jump_used: bool) -> bool:
	return has_ground_support and not is_crouched and not jump_used


## Yaw (radians) that makes a body's -Z face along direction. Direction must be non-zero.
static func yaw_for_direction(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


## Smoothly turns current_yaw toward target_yaw along the shortest arc.
static func approach_yaw(current_yaw: float, target_yaw: float, rate: float, delta: float) -> float:
	return lerp_angle(current_yaw, target_yaw, LookMath.smoothing_weight(rate, delta))
