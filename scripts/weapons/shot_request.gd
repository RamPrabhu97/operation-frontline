class_name ShotRequest
extends RefCounted
## A client's claim "I fired this shot". This is what a client will send to the
## server. Every field is untrusted: ShotValidator checks it before resolution.

var shooter_peer_id: int = 0
var weapon_id: StringName = &""
var shot_index: int = 0
## Crosshair ray from the client camera (world space; direction is unit length).
var aim_origin: Vector3 = Vector3.ZERO
var aim_direction: Vector3 = Vector3.FORWARD
var is_aiming: bool = false
var is_moving: bool = false
