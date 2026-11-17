class_name NetSnapshotCodec
extends RefCounted
## Snapshot encode/decode (architecture §13.4): server tick, the receiver's
## acknowledged intent sequence, the receiver's exact own state (for
## reconciliation), then one compact record per player. The record layout is
## versioned: new fields go at the end under a new RECORD_VERSION.

const RECORD_VERSION: int = 1
const RECORD_BYTES: int = 30
const OWN_STATE_BYTES: int = 43
const MAX_RECORDS: int = 64
const HEIGHT_SCALE: float = 1000.0
const VELOCITY_SCALE: float = 100.0
const OWN_ON_FLOOR: int = 1
const OWN_CROUCHED: int = 2
const OWN_JUMP_USED: int = 4
const OWN_AIMING: int = 8
const REC_CROUCHED: int = 1
const REC_AIMING: int = 2
const REC_ON_FLOOR: int = 4


## One player as seen by others (quantised: yaw/pitch like intents, height in
## mm, velocity in cm/s for extrapolation only).
class PlayerRecord:
	var peer_id: int = 0
	var position: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var pitch: float = 0.0
	var crouched: bool = false
	var aiming: bool = false
	var on_floor: bool = false
	var locomotion: LocomotionState.State = LocomotionState.State.IDLE
	var height: float = 0.0
	var velocity: Vector3 = Vector3.ZERO


## A decoded snapshot. Objects are reused between decodes; the first
## record_count records are valid.
class Snapshot:
	var server_tick: int = 0
	var ack_seq: int = 0
	var has_own: bool = false
	var own: PlayerSimState = PlayerSimState.new()
	var record_count: int = 0
	var records: Array[PlayerRecord] = []


## The shared part: record count and records (built once per tick for all receivers).
static func encode_records(records: Array[PlayerRecord], count: int) -> PackedByteArray:
	var w: NetWriter = NetWriter.new(count)
	for i: int in count:
		var rec: PlayerRecord = records[i]
		var flags: int = (REC_CROUCHED if rec.crouched else 0) | (REC_AIMING if rec.aiming else 0) \
				| (REC_ON_FLOOR if rec.on_floor else 0)
		w.s32(rec.peer_id).vec3(rec.position).u16(NetIntentCodec.yaw_to_wire(rec.yaw)) \
				.s16(NetIntentCodec.pitch_to_wire(rec.pitch)).u8(flags).u8(rec.locomotion) \
				.u16(clampi(roundi(rec.height * HEIGHT_SCALE), 0, 65535))
		for axis: int in 3:
			w.s16(clampi(roundi(rec.velocity[axis] * VELOCITY_SCALE), -32767, 32767))
	return w.bytes()


## Full message for one receiver. own is null for a receiver without a player.
static func encode(server_tick: int, ack_seq: int, own: PlayerSimState, records_part: PackedByteArray) -> PackedByteArray:
	var w: NetWriter = NetWriter.new(NetMessages.Id.SNAPSHOT).u32(server_tick).u32(ack_seq) \
			.u8(RECORD_VERSION).u8(1 if own != null else 0)
	if own != null:
		var flags: int = (OWN_ON_FLOOR if own.on_floor else 0) | (OWN_CROUCHED if own.crouched else 0) \
				| (OWN_JUMP_USED if own.jump_used else 0) | (OWN_AIMING if own.aiming else 0)
		w.vec3(own.position).vec3(own.velocity).f32(own.yaw).f64(own.time_since_grounded) \
				.f32(own.last_airborne_vertical_velocity).u8(flags).u8(own.locomotion).u8(own.gate_bits)
	var bytes: PackedByteArray = w.bytes()
	bytes.append_array(records_part)
	return bytes


## Fills `out`; false when malformed or of an unknown record version.
static func decode(bytes: PackedByteArray, out: Snapshot) -> bool:
	if NetMessages.peek_id(bytes) != NetMessages.Id.SNAPSHOT:
		return false
	var r: NetReader = NetReader.new(bytes, 1)
	out.server_tick = r.u32()
	out.ack_seq = r.u32()
	var version: int = r.u8()
	var has_own: int = r.u8()
	if not r.ok or version != RECORD_VERSION or has_own > 1:
		return false
	out.has_own = has_own == 1
	if out.has_own and not _read_own(r, out.own):
		return false
	out.record_count = r.u8()
	if not r.ok or out.record_count > MAX_RECORDS:
		return false
	while out.records.size() < out.record_count:
		out.records.append(PlayerRecord.new())
	for i: int in out.record_count:
		if not _read_record(r, out.records[i]):
			return false
	return r.ok and r.at_end()


static func _read_own(r: NetReader, own: PlayerSimState) -> bool:
	own.position = r.vec3()
	own.velocity = r.vec3()
	own.yaw = r.f32()
	own.time_since_grounded = r.f64()
	own.last_airborne_vertical_velocity = r.f32()
	var flags: int = r.u8()
	var locomotion: int = r.u8()
	own.gate_bits = r.u8()
	if not r.ok or flags > 15 or locomotion >= LocomotionState.State.size() or own.gate_bits > 31:
		return false
	own.on_floor = flags & OWN_ON_FLOOR != 0
	own.crouched = flags & OWN_CROUCHED != 0
	own.jump_used = flags & OWN_JUMP_USED != 0
	own.aiming = flags & OWN_AIMING != 0
	own.locomotion = locomotion as LocomotionState.State
	return true


static func _read_record(r: NetReader, rec: PlayerRecord) -> bool:
	rec.peer_id = r.s32()
	rec.position = r.vec3()
	rec.yaw = NetIntentCodec.yaw_from_wire(r.u16())
	rec.pitch = r.s16() / NetIntentCodec.PITCH_SCALE
	var flags: int = r.u8()
	var locomotion: int = r.u8()
	rec.height = r.u16() / HEIGHT_SCALE
	for axis: int in 3:
		rec.velocity[axis] = r.s16() / VELOCITY_SCALE
	if not r.ok or flags > 7 or locomotion >= LocomotionState.State.size():
		return false
	rec.crouched = flags & REC_CROUCHED != 0
	rec.aiming = flags & REC_AIMING != 0
	rec.on_floor = flags & REC_ON_FLOOR != 0
	rec.locomotion = locomotion as LocomotionState.State
	return true
