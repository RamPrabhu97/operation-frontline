class_name BotRoutes
extends RefCounted
## TEST TOOL. Scripted routes for bot clients (real network clients driven by a
## script instead of a keyboard; never a stand-in for a player in a match).
## Deterministic per tick, so a test can predict exactly what a bot sends.
## Finite routes end standing still, so positions settle for comparisons.

const ROUTES: PackedStringArray = ["square", "runner", "croucher", "mixed", "idle"]


static func is_known(route: String) -> bool:
	return ROUTES.has(route)


## Fills `intent` for tick `tick` (0-based) of `route`.
static func fill(route: String, tick: int, intent: PlayerIntent) -> void:
	intent.clear_actions()
	intent.look_pitch = 0.0
	match route:
		"square": # four 2 s legs (N, E, S, W), then stand
			_leg(intent, tick, 60, 4, Vector2(0, -1), false)
		"runner": # run forward and back with a jump in each leg, then stand
			_leg(intent, tick, 45, 4, Vector2(0, -1), true)
			intent.wants_jump = tick < 180 and tick % 45 == 20
		"croucher": # crouch-walk a square while aiming, then stand
			_leg(intent, tick, 60, 4, Vector2(0, -1), false)
			intent.wants_crouch = tick < 240
			intent.wants_aim = tick < 240
		"mixed": # endless load: walk/run legs, jumps and crouches
			var leg: int = (tick / 50) % 8
			intent.look_yaw = wrapf(leg * PI / 4.0, -PI, PI)
			intent.move = Vector2(0, -1)
			intent.wants_run = leg % 2 == 1
			intent.wants_jump = tick % 50 == 25 and leg % 4 == 1
			intent.wants_crouch = leg == 6
		_: # idle
			pass


## `legs` legs of `length` ticks, each turned 90 degrees (or reversed when
## `back_and_forth`); the look yaw steers camera-relative movement.
static func _leg(intent: PlayerIntent, tick: int, length: int, legs: int, move: Vector2, back_and_forth: bool) -> void:
	if tick >= length * legs:
		return
	var leg: int = tick / length
	intent.move = move
	intent.wants_run = back_and_forth
	intent.look_yaw = PI * (leg % 2) if back_and_forth else wrapf(-leg * PI / 2.0, -PI, PI)
