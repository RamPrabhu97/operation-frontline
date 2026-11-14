class_name MouseCaptureController
extends Node
## Owns the mouse capture mode for gameplay.
## Escape (release_mouse) frees the cursor; a click in the window
## (capture_mouse) captures it again. The recapturing click is consumed so it
## can never trigger a gameplay action (e.g. firing in a later phase).

signal capture_changed(is_captured: bool)

@export var capture_on_start: bool = true


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if capture_on_start:
		capture()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.RELEASE_MOUSE):
		release()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(InputActions.CAPTURE_MOUSE) and not is_captured():
		capture()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Alt-tab away: the OS frees the cursor; keep our state consistent.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_captured():
		release()


func is_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func capture() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	capture_changed.emit(true)


func release() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	capture_changed.emit(false)
