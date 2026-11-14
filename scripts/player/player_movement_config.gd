class_name PlayerMovementConfig
extends Resource
## All movement tunables. Edited in resources/configuration/player_movement_config.tres.
## Distances in metres, speeds in m/s, accelerations in m/s^2, times in seconds.

@export_group("Speeds")
@export var walk_speed: float = 3.5
@export var run_speed: float = 6.5
@export var crouch_speed: float = 1.8
## Applied on top of the current speed while aiming.
@export_range(0.1, 1.0) var aim_speed_multiplier: float = 0.75
## Below this horizontal speed a grounded player counts as idle.
@export var idle_speed_threshold: float = 0.1

@export_group("Stance input")
## Off: hold crouch to stay crouched. On: press to switch stance.
## Read only by the input source; the movement simulation just sees wants_crouch.
@export var crouch_is_toggle: bool = false

@export_group("Acceleration")
@export var ground_acceleration: float = 30.0
@export var ground_deceleration: float = 40.0
## Fraction of ground acceleration/deceleration available while airborne.
@export_range(0.0, 1.0) var air_control: float = 0.3

@export_group("Jump and gravity")
@export var jump_velocity: float = 5.0
@export var gravity: float = 15.0
@export var max_fall_speed: float = 30.0
## Grace period after walking off a ledge during which a jump is still allowed. 0 disables.
@export var coyote_time: float = 0.1

@export_group("Facing")
## Exponential turn rate toward the movement direction when not aiming.
@export var turn_rate: float = 12.0
## Exponential turn rate toward the camera yaw while aiming.
@export var aim_turn_rate: float = 25.0

@export_group("Collision")
@export var capsule_radius: float = 0.35
@export var standing_height: float = 1.8
@export var crouch_height: float = 1.1
@export var floor_snap_length: float = 0.3
@export var floor_max_angle_degrees: float = 46.0
## Highest ledge the player walks up without jumping (0 disables step-up).
@export var max_step_height: float = 0.35


## Returns human-readable problems; empty when the config is sane.
func get_validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not (crouch_speed > 0.0 and crouch_speed < walk_speed and walk_speed < run_speed):
		errors.append("speeds must satisfy 0 < crouch < walk < run")
	if ground_acceleration <= 0.0 or ground_deceleration <= 0.0:
		errors.append("ground acceleration/deceleration must be positive")
	if jump_velocity <= 0.0 or gravity <= 0.0 or max_fall_speed <= 0.0:
		errors.append("jump velocity, gravity and max fall speed must be positive")
	if coyote_time < 0.0:
		errors.append("coyote_time must not be negative")
	if capsule_radius <= 0.0 or crouch_height < capsule_radius * 2.0:
		errors.append("crouch_height must be at least the capsule diameter")
	if crouch_height >= standing_height:
		errors.append("crouch_height must be lower than standing_height")
	if max_step_height < 0.0 or max_step_height >= crouch_height * 0.5:
		errors.append("max_step_height must be in [0, crouch_height / 2)")
	if floor_max_angle_degrees <= 0.0 or floor_max_angle_degrees >= 89.0:
		errors.append("floor_max_angle_degrees must be in (0, 89)")
	return errors
