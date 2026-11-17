class_name PlayerSimState
extends RefCounted
## Everything one player's simulation tick depends on (Phase 4, networking §13.1).
## capture()/apply() round-trip exactly, so a client can restore the server's
## state and replay its own pending intents. Each component saves and loads its
## own fields; this class is plain data plus comparison.

var position: Vector3 = Vector3.ZERO
## Body facing (rotation.y).
var yaw: float = 0.0
var velocity: Vector3 = Vector3.ZERO
## PlayerMovement's cached on-floor flag (the body's own flag is re-synced on apply).
var on_floor: bool = false
var crouched: bool = false
## Coyote timer: seconds since last grounded.
var time_since_grounded: float = 0.0
var jump_used: bool = false
var locomotion: LocomotionState.State = LocomotionState.State.IDLE
var aiming: bool = false
var last_airborne_vertical_velocity: float = 0.0
## RespawnInputGate flags as a bit mask (RespawnInputGate.BIT_*).
var gate_bits: int = 0


func capture(player: Player) -> void:
	player.capture_sim_state(self)


func apply(player: Player) -> void:
	player.apply_sim_state(self)


func copy_from(other: PlayerSimState) -> void:
	position = other.position
	yaw = other.yaw
	velocity = other.velocity
	on_floor = other.on_floor
	crouched = other.crouched
	time_since_grounded = other.time_since_grounded
	jump_used = other.jump_used
	locomotion = other.locomotion
	aiming = other.aiming
	last_airborne_vertical_velocity = other.last_airborne_vertical_velocity
	gate_bits = other.gate_bits


## Exact equality (bit-for-bit floats): used by determinism tests.
func equals(other: PlayerSimState) -> bool:
	return position == other.position and yaw == other.yaw and velocity == other.velocity \
			and on_floor == other.on_floor and crouched == other.crouched \
			and time_since_grounded == other.time_since_grounded and jump_used == other.jump_used \
			and locomotion == other.locomotion and aiming == other.aiming \
			and last_airborne_vertical_velocity == other.last_airborne_vertical_velocity \
			and gate_bits == other.gate_bits


## True when only the discrete parts match (prediction: flags must agree).
func flags_match(other: PlayerSimState) -> bool:
	return on_floor == other.on_floor and crouched == other.crouched and jump_used == other.jump_used \
			and locomotion == other.locomotion and aiming == other.aiming and gate_bits == other.gate_bits


func describe() -> String:
	return "pos=%s yaw=%.5f vel=%s floor=%s crouch=%s coyote=%.4f jump_used=%s loco=%d aim=%s gate=%d" % [
		position, yaw, velocity, on_floor, crouched, time_since_grounded, jump_used, locomotion,
		aiming, gate_bits]


## Names of the fields that differ (exactly) from `other`; for test messages.
func diff(other: PlayerSimState) -> String:
	var parts: PackedStringArray = []
	if position != other.position:
		parts.append("position %s vs %s (d=%s)" % [position, other.position, str(position.distance_to(other.position))])
	if yaw != other.yaw:
		parts.append("yaw d=%s" % str(yaw - other.yaw))
	if velocity != other.velocity:
		parts.append("velocity d=%s" % str(velocity.distance_to(other.velocity)))
	if time_since_grounded != other.time_since_grounded:
		parts.append("coyote d=%s" % str(time_since_grounded - other.time_since_grounded))
	if last_airborne_vertical_velocity != other.last_airborne_vertical_velocity:
		parts.append("last_vy")
	if not flags_match(other):
		parts.append("flags")
	return ", ".join(parts)
