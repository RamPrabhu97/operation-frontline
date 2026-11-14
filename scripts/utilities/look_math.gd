class_name LookMath
extends RefCounted
## Pure look-angle math, shared by the look input and the tests.
## Angles are stored as two floats (yaw, pitch) and rebuilt into a basis each
## frame, so there is no accumulated rotation drift and never any roll.


## Applies a pointer delta (pixels) to yaw/pitch (radians).
## Returns Vector2(new_yaw, new_pitch). Yaw is wrapped to [-PI, PI), pitch clamped.
static func apply_delta(yaw: float, pitch: float, delta_pixels: Vector2,
		degrees_per_pixel: float, pitch_min_degrees: float,
		pitch_max_degrees: float) -> Vector2:
	var new_yaw: float = wrapf(yaw - deg_to_rad(delta_pixels.x * degrees_per_pixel), -PI, PI)
	var new_pitch: float = clampf(pitch - deg_to_rad(delta_pixels.y * degrees_per_pixel),
			deg_to_rad(pitch_min_degrees), deg_to_rad(pitch_max_degrees))
	return Vector2(new_yaw, new_pitch)


## Frame-rate independent smoothing factor for exponential approach.
static func smoothing_weight(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
