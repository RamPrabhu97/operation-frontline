class_name NetMessages
extends RefCounted
## Message ids, direction rules and the control messages (handshake, join/leave,
## ping). Pure: encode to PackedByteArray, decode with bounds checks, returning
## null for anything malformed (wrong id, truncated, trailing bytes, bad text).
## IntentPacket is in NetIntentCodec, Snapshot in NetSnapshotCodec. Layouts:
## docs/PROJECT_ARCHITECTURE.md §13.4.

enum Id { HELLO = 1, WELCOME, REJECT, PLAYER_JOINED, PLAYER_LEFT, PING, PONG, INTENT, SNAPSHOT }
enum RejectReason { NONE, VERSION_MISMATCH, SERVER_FULL, BAD_HELLO, ABUSE }

const MAX_NAME_BYTES: int = 16


class Hello:
	var protocol_version: int = 0
	var name: String = ""


class Welcome:
	var peer_id: int = 0
	var server_tick: int = 0
	var tick_rate: int = 0
	var snapshot_divisor: int = 1
	var spawn_slot: int = 0
	var spawn_position: Vector3 = Vector3.ZERO
	var spawn_yaw: float = 0.0


class Reject:
	var reason: RejectReason = RejectReason.NONE
	var server_version: int = 0


class PlayerJoined:
	var peer_id: int = 0
	var spawn_slot: int = 0
	var name: String = ""


class Ping:
	var client_time_ms: int = 0


class Pong:
	var client_time_ms: int = 0
	var server_tick: int = 0


## The message id (byte 0), or -1 for an empty packet.
static func peek_id(bytes: PackedByteArray) -> int:
	return bytes[0] if bytes.size() > 0 else -1


static func is_client_to_server(id: int) -> bool:
	return id == Id.HELLO or id == Id.INTENT or id == Id.PING


static func is_server_to_client(id: int) -> bool:
	return id >= Id.WELCOME and id <= Id.SNAPSHOT and id != Id.INTENT and id != Id.PING


static func reject_text(reason: RejectReason) -> String:
	match reason:
		RejectReason.VERSION_MISMATCH:
			return "Version mismatch: this game and the server are different builds."
		RejectReason.SERVER_FULL:
			return "Server full."
		RejectReason.BAD_HELLO:
			return "Connection refused: invalid handshake."
		RejectReason.ABUSE:
			return "Disconnected by the server (too many invalid packets)."
	return "Connection refused."


static func encode_hello(m: Hello) -> PackedByteArray:
	return NetWriter.new(Id.HELLO).u16(m.protocol_version).ascii(m.name, MAX_NAME_BYTES).bytes()


static func decode_hello(bytes: PackedByteArray) -> Hello:
	var r: NetReader = _reader(bytes, Id.HELLO)
	var m: Hello = Hello.new()
	m.protocol_version = r.u16()
	m.name = _name(r)
	return m if r.ok and r.at_end() else null


static func encode_welcome(m: Welcome) -> PackedByteArray:
	return NetWriter.new(Id.WELCOME).s32(m.peer_id).u32(m.server_tick).u8(m.tick_rate) \
			.u8(m.snapshot_divisor).u8(m.spawn_slot).vec3(m.spawn_position).f32(m.spawn_yaw).bytes()


static func decode_welcome(bytes: PackedByteArray) -> Welcome:
	var r: NetReader = _reader(bytes, Id.WELCOME)
	var m: Welcome = Welcome.new()
	m.peer_id = r.s32()
	m.server_tick = r.u32()
	m.tick_rate = r.u8()
	m.snapshot_divisor = r.u8()
	m.spawn_slot = r.u8()
	m.spawn_position = r.vec3()
	m.spawn_yaw = r.f32()
	var valid: bool = m.tick_rate > 0 and m.snapshot_divisor > 0
	return m if r.ok and r.at_end() and valid else null


static func encode_reject(m: Reject) -> PackedByteArray:
	return NetWriter.new(Id.REJECT).u8(m.reason).u16(m.server_version).bytes()


static func decode_reject(bytes: PackedByteArray) -> Reject:
	var r: NetReader = _reader(bytes, Id.REJECT)
	var m: Reject = Reject.new()
	var reason: int = r.u8()
	m.server_version = r.u16()
	if reason < 1 or reason >= RejectReason.size():
		return null
	m.reason = reason as RejectReason
	return m if r.ok and r.at_end() else null


static func encode_player_joined(m: PlayerJoined) -> PackedByteArray:
	return NetWriter.new(Id.PLAYER_JOINED).s32(m.peer_id).u8(m.spawn_slot).ascii(m.name, MAX_NAME_BYTES).bytes()


static func decode_player_joined(bytes: PackedByteArray) -> PlayerJoined:
	var r: NetReader = _reader(bytes, Id.PLAYER_JOINED)
	var m: PlayerJoined = PlayerJoined.new()
	m.peer_id = r.s32()
	m.spawn_slot = r.u8()
	m.name = _name(r)
	return m if r.ok and r.at_end() else null


static func encode_player_left(peer_id: int) -> PackedByteArray:
	return NetWriter.new(Id.PLAYER_LEFT).s32(peer_id).bytes()


## The peer id that left, or 0 when malformed (0 is never a valid peer id).
static func decode_player_left(bytes: PackedByteArray) -> int:
	var r: NetReader = _reader(bytes, Id.PLAYER_LEFT)
	var peer_id: int = r.s32()
	return peer_id if r.ok and r.at_end() else 0


static func encode_ping(client_time_ms: int) -> PackedByteArray:
	return NetWriter.new(Id.PING).u32(client_time_ms).bytes()


static func decode_ping(bytes: PackedByteArray) -> Ping:
	var r: NetReader = _reader(bytes, Id.PING)
	var m: Ping = Ping.new()
	m.client_time_ms = r.u32()
	return m if r.ok and r.at_end() else null


static func encode_pong(m: Pong) -> PackedByteArray:
	return NetWriter.new(Id.PONG).u32(m.client_time_ms).u32(m.server_tick).bytes()


static func decode_pong(bytes: PackedByteArray) -> Pong:
	var r: NetReader = _reader(bytes, Id.PONG)
	var m: Pong = Pong.new()
	m.client_time_ms = r.u32()
	m.server_tick = r.u32()
	return m if r.ok and r.at_end() else null


## A reader positioned after the id byte; already failed when the id differs.
static func _reader(bytes: PackedByteArray, id: Id) -> NetReader:
	var r: NetReader = NetReader.new(bytes, 1)
	if peek_id(bytes) != id:
		r.ok = false
	return r


static func _name(r: NetReader) -> String:
	var length: int = r.u8()
	if length > MAX_NAME_BYTES:
		r.ok = false
		return ""
	return r.ascii(length)
