extends "res://tests/test_case.gd"
## Crouch input modes: hold (default) and toggle, resolved by the input source.


func run(_tree: SceneTree) -> void:
	var cfg: PlayerMovementConfig = load("res://resources/configuration/player_movement_config.tres")
	check(not cfg.crouch_is_toggle, "crouch defaults to hold mode")

	# Hold mode: wants_crouch follows the key, no toggle state is kept.
	check(_press_sequence(false, [[true, true], [true, false], [false, false]]) == [true, true, false],
			"hold: crouch while held, stand on release")

	# Toggle mode: [held, just_pressed] per tick.
	var ticks: Array = [
		[true, true],    # press   -> crouch
		[true, false],   # hold    -> still crouched (no re-flip)
		[false, false],  # release -> still crouched
		[false, false],
		[true, true],    # press   -> stand
		[false, false],  # release -> standing
		[true, true],    # press   -> crouch again
	]
	check(_press_sequence(true, ticks) == [true, true, true, true, false, false, true],
			"toggle: each press flips stance, holding/releasing does not")


## Runs resolve_crouch over a sequence of [held, just_pressed] ticks, returns wants_crouch per tick.
func _press_sequence(is_toggle: bool, ticks: Array) -> Array:
	var toggled: bool = false
	var result: Array = []
	for tick: Array in ticks:
		var r: Vector2i = LocalInputSource.resolve_crouch(is_toggle, tick[0], tick[1], toggled)
		result.append(r.x == 1)
		toggled = r.y == 1
		if not is_toggle:
			check(not toggled, "hold mode never keeps toggle state")
	return result
