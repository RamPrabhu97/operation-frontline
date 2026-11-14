class_name InputActions
extends RefCounted
## Single source of truth for InputMap action names.
## Bindings themselves live in project.godot (Project Settings > Input Map), so
## they can be rebound without code changes. Scripts reference these constants,
## never raw action strings.

const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACK: StringName = &"move_back"
const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const RUN: StringName = &"run"
const CROUCH: StringName = &"crouch"
const JUMP: StringName = &"jump"
const AIM: StringName = &"aim"
const RELEASE_MOUSE: StringName = &"release_mouse"
const CAPTURE_MOUSE: StringName = &"capture_mouse"
const TOGGLE_DEBUG_OVERLAY: StringName = &"toggle_debug_overlay"
const FIRE: StringName = &"fire"
const RELOAD: StringName = &"reload"
const WEAPON_PRIMARY: StringName = &"weapon_primary"
const WEAPON_SECONDARY: StringName = &"weapon_secondary"

const ALL: Array[StringName] = [
	MOVE_FORWARD, MOVE_BACK, MOVE_LEFT, MOVE_RIGHT,
	RUN, CROUCH, JUMP, AIM,
	RELEASE_MOUSE, CAPTURE_MOUSE, TOGGLE_DEBUG_OVERLAY,
	FIRE, RELOAD, WEAPON_PRIMARY, WEAPON_SECONDARY,
]
