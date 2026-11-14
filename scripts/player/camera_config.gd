class_name CameraConfig
extends Resource
## All camera and look tunables. Edited in resources/configuration/camera_config.tres.
## Each mode (normal / aim) has its own distance, shoulder offset, height and FOV;
## the rig blends between them with a 0..1 aim weight.

@export_group("Look")
## Degrees of rotation per pixel of mouse movement.
@export var mouse_sensitivity: float = 0.15
## Multiplier on mouse_sensitivity while aiming.
@export_range(0.05, 1.0) var aim_sensitivity_multiplier: float = 0.5
@export var pitch_min_degrees: float = -70.0
@export var pitch_max_degrees: float = 60.0

@export_group("Normal mode")
@export var normal_distance: float = 3.5
@export var normal_shoulder_offset: float = 0.6
@export var normal_pivot_height: float = 1.6
@export var normal_fov: float = 70.0

@export_group("Aim mode")
@export var aim_distance: float = 1.6
@export var aim_shoulder_offset: float = 0.75
@export var aim_pivot_height: float = 1.6
@export var aim_fov: float = 50.0

@export_group("Smoothing and collision")
## Exponential rate of the normal <-> aim transition.
@export var aim_transition_rate: float = 10.0
## Exponential rate at which the pivot follows the player.
@export var follow_rate: float = 18.0
## How far the pivot drops while the player is crouched.
@export var crouch_pivot_drop: float = 0.5
## Radius of the sphere the spring arms cast (keeps the camera off thin walls).
@export var collision_probe_radius: float = 0.2
@export_flags_3d_physics var collision_mask: int = 1

@export_group("Shot validation")
## Extra distance allowed between the reported aim origin (camera) and where the
## camera could be, covering follow lag at speed (about speed / follow_rate).
@export var aim_origin_slack: float = 2.0


func distance_at(aim_weight: float) -> float:
	return lerpf(normal_distance, aim_distance, aim_weight)


func shoulder_offset_at(aim_weight: float) -> float:
	return lerpf(normal_shoulder_offset, aim_shoulder_offset, aim_weight)


func pivot_height_at(aim_weight: float) -> float:
	return lerpf(normal_pivot_height, aim_pivot_height, aim_weight)


func fov_at(aim_weight: float) -> float:
	return lerpf(normal_fov, aim_fov, aim_weight)


## Farthest a legitimate camera can be from the reconstructed eye
## (feet + normal_pivot_height). Used by ShotValidator; see architecture section 11.
func max_aim_origin_distance() -> float:
	var distance: float = maxf(normal_distance, aim_distance)
	var shoulder: float = maxf(normal_shoulder_offset, aim_shoulder_offset)
	return sqrt(distance * distance + shoulder * shoulder) + crouch_pivot_drop + aim_origin_slack


## Returns human-readable problems; empty when the config is sane.
func get_validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if mouse_sensitivity <= 0.0:
		errors.append("mouse_sensitivity must be positive")
	if pitch_min_degrees >= pitch_max_degrees or pitch_min_degrees < -89.0 or pitch_max_degrees > 89.0:
		errors.append("pitch limits must satisfy -89 <= min < max <= 89")
	if aim_distance >= normal_distance:
		errors.append("aim_distance must be shorter than normal_distance")
	if aim_fov >= normal_fov or aim_fov <= 1.0:
		errors.append("aim_fov must be positive and narrower than normal_fov")
	if collision_probe_radius <= 0.0:
		errors.append("collision_probe_radius must be positive")
	return errors
