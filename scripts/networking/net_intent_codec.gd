class_name NetIntentCodec
extends RefCounted
## IntentPacket encode/decode and intent quantisation (8 bytes per intent,
## layout in architecture §13.4). The client quantises its own intent with the
## same code before predicting, so client and server simulate identical values.
## Decoded intents are bounded by construction: integers only, move clamped to
## length 1, pitch clamped to the camera limits, slot -1..7.

const INTENT_BYTES: int = 8
const MAX_INTENTS: int = 8
const MOVE_SCALE: float = 127.0
const YAW_STEPS: int = 65536
const PITCH_SCALE: float = 10000.0
const FLAG_RUN: int = 1
const FLAG_CROUCH: int = 2
const FLAG_JUMP: int = 4
const FLAG_AIM: int = 8
const FLAG_FIRE: int = 16
const FLAG_RELOAD: int = 32
const MAX_SLOT: int = 7


## A decoded packet. The first `count` intents are valid, newest first; the
## objects are reused between decodes (no per-packet allocation).
class IntentPacket:
	var newest_seq: int = 0
	var count: int = 0
	var intents: Array[PlayerIntent] = []

	func sequence_of(index: int) -> int:
		return newest_seq - index


static func encode(newest_seq: int, intents: Array[PlayerIntent], count: int) -> PackedByteArray:
	var w: NetWriter = NetWriter.new(NetMessages.Id.INTENT).u32(newest_seq).u8(count)
	for i: int in count:
		_write_intent(w, intents[i])
	return w.bytes()


## Fills `out`; false when malformed (then `out` must not be used).
static func decode(bytes: PackedByteArray, out: IntentPacket, pitch_min: float, pitch_max: float) -> bool:
	if NetMessages.peek_id(bytes) != NetMessages.Id.INTENT:
		return false
	var r: NetReader = NetReader.new(bytes, 1)
	out.newest_seq = r.u32()
	out.count = r.u8()
	if not r.ok or out.count < 1 or out.count > MAX_INTENTS or out.newest_seq < out.count:
		return false
	while out.intents.size() < out.count:
		out.intents.append(PlayerIntent.new())
	for i: int in out.count:
		if not _read_intent(r, out.intents[i], pitch_min, pitch_max):
			return false
	return r.ok and r.at_end()


## Applies exactly the wire rounding to `intent` in place.
static func quantize(intent: PlayerIntent, pitch_min: float, pitch_max: float) -> void:
	var q: Vector2i = _move_wire(intent.move)
	intent.move = _move_from(q.x, q.y)
	intent.look_yaw = yaw_from_wire(yaw_to_wire(intent.look_yaw))
	intent.look_pitch = clampf(pitch_to_wire(intent.look_pitch) / PITCH_SCALE, pitch_min, pitch_max)
	intent.requested_weapon_slot = clampi(intent.requested_weapon_slot, -1, MAX_SLOT)


static func _write_intent(w: NetWriter, intent: PlayerIntent) -> void:
	var flags: int = (FLAG_RUN if intent.wants_run else 0) | (FLAG_CROUCH if intent.wants_crouch else 0) \
			| (FLAG_JUMP if intent.wants_jump else 0) | (FLAG_AIM if intent.wants_aim else 0) \
			| (FLAG_FIRE if intent.wants_fire else 0) | (FLAG_RELOAD if intent.wants_reload else 0)
	var q: Vector2i = _move_wire(intent.move)
	w.s8(q.x).s8(q.y).u8(flags) \
			.s8(clampi(intent.requested_weapon_slot, -1, MAX_SLOT)) \
			.u16(yaw_to_wire(intent.look_yaw)).s16(pitch_to_wire(intent.look_pitch))


static func _read_intent(r: NetReader, out: PlayerIntent, pitch_min: float, pitch_max: float) -> bool:
	var mx: int = r.s8()
	var my: int = r.s8()
	var flags: int = r.u8()
	var slot: int = r.s8()
	var yaw: int = r.u16()
	var pitch: int = r.s16()
	if not r.ok or mx < -127 or my < -127 or flags > 63 or slot < -1 or slot > MAX_SLOT:
		return false
	out.move = _move_from(mx, my)
	out.wants_run = flags & FLAG_RUN != 0
	out.wants_crouch = flags & FLAG_CROUCH != 0
	out.wants_jump = flags & FLAG_JUMP != 0
	out.wants_aim = flags & FLAG_AIM != 0
	out.wants_fire = flags & FLAG_FIRE != 0
	out.wants_reload = flags & FLAG_RELOAD != 0
	out.requested_weapon_slot = slot
	out.look_yaw = yaw_from_wire(yaw)
	out.look_pitch = clampf(pitch / PITCH_SCALE, pitch_min, pitch_max)
	return true


## The wire integers for a move vector, kept inside length 127 on the integer
## grid (truncated toward zero), so decoding never renormalises a valid client
## value and quantize() is idempotent: client prediction and server agree.
static func _move_wire(move: Vector2) -> Vector2i:
	var q: Vector2i = Vector2i(_move_q(move.x), _move_q(move.y))
	var len_sq: int = q.x * q.x + q.y * q.y
	if len_sq <= 127 * 127:
		return q
	var scale: float = MOVE_SCALE / sqrt(float(len_sq))
	return Vector2i(int(q.x * scale), int(q.y * scale))


static func _move_q(value: float) -> int:
	return clampi(roundi(value * MOVE_SCALE), -127, 127) if is_finite(value) else 0


static func _move_from(x: int, y: int) -> Vector2:
	var move: Vector2 = Vector2(x / MOVE_SCALE, y / MOVE_SCALE)
	return move.normalized() if move.length_squared() > 1.0 else move


static func yaw_to_wire(yaw: float) -> int:
	if not is_finite(yaw):
		return YAW_STEPS / 2
	return roundi((wrapf(yaw, -PI, PI) + PI) / TAU * YAW_STEPS) % YAW_STEPS


static func yaw_from_wire(steps: int) -> float:
	return float(steps) / YAW_STEPS * TAU - PI


static func pitch_to_wire(pitch: float) -> int:
	return clampi(roundi(pitch * PITCH_SCALE), -32767, 32767) if is_finite(pitch) else 0
