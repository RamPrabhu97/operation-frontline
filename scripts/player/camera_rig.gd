class_name CameraRig
extends Node3D
## Over-the-shoulder third-person camera. Client-only presentation: it reads the
## player's interpolated position and stance and the local look angles, and never
## writes gameplay state.
##
## Node layout (see scenes/player/player.tscn):
##   CameraRig (pivot; yaw + pitch)
##     ShoulderArm (SpringArm3D pointing right: shoulder offset, collision-checked)
##       ShoulderEnd (placed by the arm)
##         BackPivot (turns back to face the rig's +Z)
##           BackArm (SpringArm3D pointing back: camera distance, collision-checked)
##             Camera3D (placed by the arm)
## Two arms mean neither the sideways shoulder offset nor the distance can push
## the camera through a wall.

@export var config: CameraConfig

var _target: Player
var _look: LookInput
var _aim_weight: float = 0.0
var _pivot: Vector3 = Vector3.ZERO

@onready var _shoulder_arm: SpringArm3D = $ShoulderArm
@onready var _back_arm: SpringArm3D = $ShoulderArm/ShoulderEnd/BackPivot/BackArm
@onready var _camera: Camera3D = $ShoulderArm/ShoulderEnd/BackPivot/BackArm/Camera3D


func _ready() -> void:
	top_level = true
	# Driven every rendered frame from the interpolated player transform.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_process(false)
	set_physics_process(false)
	if config == null:
		push_error("CameraRig: config is not assigned.")
		return
	var probe: SphereShape3D = SphereShape3D.new()
	probe.radius = config.collision_probe_radius
	for arm: SpringArm3D in [_shoulder_arm, _back_arm]:
		arm.shape = probe
		arm.collision_mask = config.collision_mask
		arm.margin = 0.05


## Starts following a player. Snaps to the target so there is no swoop on spawn.
func follow(target: Player, look: LookInput) -> void:
	if config == null:
		return
	_target = target
	_look = look
	_shoulder_arm.add_excluded_object(target.get_rid())
	_back_arm.add_excluded_object(target.get_rid())
	_aim_weight = 0.0
	_pivot = _desired_pivot()
	_apply(0.0)
	_camera.make_current()
	set_process(true)


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		set_process(false)
		return
	var aim_goal: float = 1.0 if _target.is_aiming() else 0.0
	_aim_weight = lerpf(_aim_weight, aim_goal,
			LookMath.smoothing_weight(config.aim_transition_rate, delta))
	_pivot = _pivot.lerp(_desired_pivot(), LookMath.smoothing_weight(config.follow_rate, delta))
	_apply(_aim_weight)


func get_camera() -> Camera3D:
	return _camera


## Crosshair ray origin: the camera position as last rendered.
func get_aim_origin() -> Vector3:
	return _camera.global_position


## Crosshair ray direction (unit): the camera's forward vector, i.e. screen centre.
func get_aim_direction() -> Vector3:
	return -_camera.global_basis.z.normalized()


func _desired_pivot() -> Vector3:
	var height: float = config.pivot_height_at(_aim_weight)
	if _target.is_crouched():
		height -= config.crouch_pivot_drop
	return _target.get_global_transform_interpolated().origin + Vector3(0.0, height, 0.0)


func _apply(aim_weight: float) -> void:
	# Rebuilt from angles every frame: no drift, no roll.
	global_transform = Transform3D(Basis.from_euler(Vector3(_look.pitch, _look.yaw, 0.0)), _pivot)
	_shoulder_arm.spring_length = config.shoulder_offset_at(aim_weight)
	_back_arm.spring_length = config.distance_at(aim_weight)
	_camera.fov = config.fov_at(aim_weight)
