class_name DebugOverlay
extends CanvasLayer
## F3 overlay: FPS, locomotion state, aiming flag, speed. Hidden by default and
## does no per-frame work while hidden. Text refreshes a few times per second.

const REFRESH_INTERVAL: float = 0.25

var _player: Player
var _since_refresh: float = 0.0

@onready var _label: Label = $Panel/Label


func _ready() -> void:
	visible = false
	set_process(false)
	set_physics_process(false)


func set_player(player: Player) -> void:
	_player = player


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TOGGLE_DEBUG_OVERLAY):
		visible = not visible
		set_process(visible)
		_since_refresh = REFRESH_INTERVAL
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_since_refresh += delta
	if _since_refresh < REFRESH_INTERVAL:
		return
	_since_refresh = 0.0
	if not is_instance_valid(_player):
		_label.text = "FPS: %d\n(no player)" % Engine.get_frames_per_second()
		return
	_label.text = "FPS: %d\nState: %s\nAiming: %s\nSpeed: %.2f m/s" % [
		Engine.get_frames_per_second(),
		LocomotionState.display_name(_player.get_locomotion_state()),
		"yes" if _player.is_aiming() else "no",
		_player.get_horizontal_speed(),
	]
