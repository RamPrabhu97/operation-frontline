class_name PlayerIntent
extends RefCounted
## What a player wants to do for one simulation tick. Plain data only.
##
## The movement simulation consumes this object and never reads Input directly.
## Today it is filled by LocalInputSource; later the server fills it from
## network packets and touch controls fill it on mobile. Values are untrusted:
## the simulation clamps/validates them (e.g. move is length-limited to 1).

## Strafe (x, +right) and forward/back (y, -forward), like Input.get_vector().
var move: Vector2 = Vector2.ZERO
var wants_run: bool = false
var wants_crouch: bool = false
## True only on the tick the jump was pressed (an edge, not a held state).
var wants_jump: bool = false
var wants_aim: bool = false
## Look direction in radians. Yaw is the basis for camera-relative movement.
var look_yaw: float = 0.0
var look_pitch: float = 0.0


func copy_from(other: PlayerIntent) -> void:
	move = other.move
	wants_run = other.wants_run
	wants_crouch = other.wants_crouch
	wants_jump = other.wants_jump
	wants_aim = other.wants_aim
	look_yaw = other.look_yaw
	look_pitch = other.look_pitch


## Clears actions but keeps the look direction (used when input is suspended).
func clear_actions() -> void:
	move = Vector2.ZERO
	wants_run = false
	wants_crouch = false
	wants_jump = false
	wants_aim = false
