extends "res://tests/test_case.gd"
## Phase 4A: control messages and IntentPacket round trips, quantisation bounds,
## and fuzzing (truncated, random and bit-flipped bytes never crash and decode
## either to null/false or to values inside the documented bounds).

const PITCH_MIN: float = -1.2217 # -70 deg
const PITCH_MAX: float = 1.0472 # 60 deg
const M = preload("res://scripts/networking/net_messages.gd")

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func run(_tree: SceneTree) -> void:
	_rng.seed = 4242
	_test_control_round_trips()
	_test_intents()
	_test_fuzz()


func _test_control_round_trips() -> void:
	var hello: M.Hello = M.Hello.new()
	hello.protocol_version = 1
	hello.name = "Bot_07"
	var h: M.Hello = M.decode_hello(M.encode_hello(hello))
	check(h != null and h.protocol_version == 1 and h.name == "Bot_07", "Hello round trip")
	hello.name = "A very long player name"
	h = M.decode_hello(M.encode_hello(hello))
	check(h != null and h.name == "A very long play", "Hello name truncated to 16 bytes (got '%s')" % (h.name if h else "null"))
	hello.name = "Zoë"
	h = M.decode_hello(M.encode_hello(hello))
	check(h != null and h.name == "Zo?", "non-ASCII name characters become '?'")

	var welcome: M.Welcome = M.Welcome.new()
	welcome.peer_id = 1234567890
	welcome.server_tick = 4000000000
	welcome.tick_rate = 30
	welcome.snapshot_divisor = 2
	welcome.spawn_slot = 19
	welcome.spawn_position = Vector3(1.5, 0.25, -7.125)
	welcome.spawn_yaw = -2.5
	var w: M.Welcome = M.decode_welcome(M.encode_welcome(welcome))
	check(w != null and w.peer_id == 1234567890 and w.server_tick == 4000000000 and w.tick_rate == 30
			and w.snapshot_divisor == 2 and w.spawn_slot == 19 and w.spawn_position == welcome.spawn_position
			and w.spawn_yaw == -2.5, "Welcome round trip")

	var reject: M.Reject = M.Reject.new()
	reject.reason = M.RejectReason.SERVER_FULL
	reject.server_version = 3
	var rj: M.Reject = M.decode_reject(M.encode_reject(reject))
	check(rj != null and rj.reason == M.RejectReason.SERVER_FULL and rj.server_version == 3, "Reject round trip")
	var bad_reason: PackedByteArray = M.encode_reject(reject)
	bad_reason[1] = 99
	check(M.decode_reject(bad_reason) == null, "Reject with an unknown reason is invalid")

	var joined: M.PlayerJoined = M.PlayerJoined.new()
	joined.peer_id = -5
	joined.spawn_slot = 3
	joined.name = "Host"
	var j: M.PlayerJoined = M.decode_player_joined(M.encode_player_joined(joined))
	check(j != null and j.peer_id == -5 and j.spawn_slot == 3 and j.name == "Host", "PlayerJoined round trip")
	check(M.decode_player_left(M.encode_player_left(77)) == 77, "PlayerLeft round trip")
	var ping: M.Ping = M.decode_ping(M.encode_ping(123456))
	check(ping != null and ping.client_time_ms == 123456, "Ping round trip")
	var pong_in: M.Pong = M.Pong.new()
	pong_in.client_time_ms = 99
	pong_in.server_tick = 31337
	var pong: M.Pong = M.decode_pong(M.encode_pong(pong_in))
	check(pong != null and pong.client_time_ms == 99 and pong.server_tick == 31337, "Pong round trip")
	check(M.decode_ping(M.encode_pong(pong_in)) == null and M.decode_hello(M.encode_ping(1)) == null,
			"a message decoded as another type is invalid")
	check(M.is_client_to_server(M.Id.INTENT) and not M.is_client_to_server(M.Id.SNAPSHOT)
			and M.is_server_to_client(M.Id.SNAPSHOT) and not M.is_server_to_client(M.Id.HELLO),
			"direction rules: clients may send only Hello/Intent/Ping")


func _test_intents() -> void:
	var intents: Array[PlayerIntent] = []
	for i: int in 4:
		intents.append(_random_intent())
	intents[0].move = Vector2(0.70710678, -0.70710678) # quantises to slightly over length 1
	intents[1].look_yaw = 7.0 # unwrapped input
	intents[2].look_pitch = 3.0 # beyond the camera limit
	var bytes: PackedByteArray = NetIntentCodec.encode(500, intents, 4)
	check(bytes.size() == 6 + 4 * NetIntentCodec.INTENT_BYTES, "IntentPacket size: 6 + 8 bytes per intent (%d)" % bytes.size())
	var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
	check(NetIntentCodec.decode(bytes, packet, PITCH_MIN, PITCH_MAX) and packet.newest_seq == 500
			and packet.count == 4 and packet.sequence_of(3) == 497, "IntentPacket round trip header")
	var exact: bool = true
	var worst: Vector3 = Vector3.ZERO # move, yaw, pitch error vs the original
	for i: int in 4:
		var original: PlayerIntent = intents[i]
		var q: PlayerIntent = PlayerIntent.new()
		q.copy_from(original)
		NetIntentCodec.quantize(q, PITCH_MIN, PITCH_MAX)
		var d: PlayerIntent = packet.intents[i]
		exact = exact and d.move == q.move and d.look_yaw == q.look_yaw and d.look_pitch == q.look_pitch \
				and d.wants_run == original.wants_run and d.wants_crouch == original.wants_crouch \
				and d.wants_jump == original.wants_jump and d.wants_aim == original.wants_aim \
				and d.requested_weapon_slot == q.requested_weapon_slot
		check(d.move.length() <= 1.0 + 1e-6, "decoded move length <= 1 (%f)" % d.move.length())
		worst = worst.max(Vector3(d.move.distance_to(original.move.limit_length(1.0)),
				absf(angle_difference(d.look_yaw, original.look_yaw)),
				absf(d.look_pitch - clampf(original.look_pitch, PITCH_MIN, PITCH_MAX))))
	check(exact, "decoded intents equal the client's quantise() result exactly (client predicts with these)")
	check(worst.x <= 0.012 and worst.y <= PI / 65536.0 + 1e-9 and worst.z <= 0.5 / NetIntentCodec.PITCH_SCALE + 1e-9,
			"quantisation within bounds: move <= 0.012, yaw <= 4.8e-5 rad, pitch <= 5e-5 rad (worst %s)" % str(worst))
	# The client sends its already-quantised intent: quantising again (on encode) must not change it.
	var drift: int = 0
	var once: PlayerIntent = PlayerIntent.new()
	var twice: PlayerIntent = PlayerIntent.new()
	for step: int in 3600:
		once.move = Vector2.from_angle(step * TAU / 3600.0) * (1.0 if step % 2 == 0 else 0.97)
		once.look_yaw = step * 0.0123
		NetIntentCodec.quantize(once, PITCH_MIN, PITCH_MAX)
		twice.copy_from(once)
		NetIntentCodec.quantize(twice, PITCH_MIN, PITCH_MAX)
		drift += 0 if twice.move == once.move and twice.look_yaw == once.look_yaw else 1
	check(drift == 0, "quantize() is idempotent over 3600 move directions (%d drifted)" % drift)
	var huge: PackedByteArray = NetIntentCodec.encode(3, intents, 4) # newest_seq 3 < count 4: seq 0 would exist
	check(not NetIntentCodec.decode(huge, packet, PITCH_MIN, PITCH_MAX), "IntentPacket with sequence numbers below 1 is invalid")


func _random_intent() -> PlayerIntent:
	var intent: PlayerIntent = PlayerIntent.new()
	intent.move = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).limit_length(1.0)
	intent.wants_run = _rng.randi() % 2 == 0
	intent.wants_crouch = _rng.randi() % 2 == 0
	intent.wants_jump = _rng.randi() % 2 == 0
	intent.wants_aim = _rng.randi() % 2 == 0
	intent.look_yaw = _rng.randf_range(-PI, PI)
	intent.look_pitch = _rng.randf_range(PITCH_MIN, PITCH_MAX)
	intent.requested_weapon_slot = _rng.randi_range(-1, 1)
	return intent


## Every truncation of every valid message, 3000 random packets and 2000
## bit-flipped valid packets: no engine error (run_all fails on any), and every
## accepted intent stays in bounds.
func _test_fuzz() -> void:
	var samples: Array[PackedByteArray] = [
		M.encode_hello(M.Hello.new()), M.encode_ping(5), M.encode_player_left(9),
		NetIntentCodec.encode(10, [_random_intent(), _random_intent()], 2),
	]
	var truncated_ok: bool = true
	for sample: PackedByteArray in samples:
		for length: int in sample.size():
			truncated_ok = truncated_ok and not _decodes(sample.slice(0, length))
		truncated_ok = truncated_ok and _decodes(sample)
		var extra: PackedByteArray = sample.duplicate()
		extra.append(0)
		truncated_ok = truncated_ok and not _decodes(extra)
	check(truncated_ok, "every truncation (and one trailing byte) of a valid message is invalid; the full message is valid")
	var in_bounds: bool = true
	for i: int in 5000:
		var bytes: PackedByteArray
		if i < 3000:
			bytes.resize(_rng.randi_range(0, 64) if i % 10 else _rng.randi_range(0, 1300))
			for b: int in bytes.size():
				bytes[b] = _rng.randi() % 256
			if bytes.size() > 0 and i % 2 == 0:
				bytes[0] = _rng.randi_range(1, 9) # a known id with random content
		else:
			bytes = samples[i % samples.size()].duplicate()
			bytes[_rng.randi() % bytes.size()] ^= 1 << (_rng.randi() % 8)
		_decodes(bytes)
		var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
		if NetIntentCodec.decode(bytes, packet, PITCH_MIN, PITCH_MAX):
			for k: int in packet.count:
				var d: PlayerIntent = packet.intents[k]
				in_bounds = in_bounds and d.move.length() <= 1.0 + 1e-6 and d.look_pitch >= PITCH_MIN \
						and d.look_pitch <= PITCH_MAX and absf(d.look_yaw) <= PI
	check(in_bounds, "5000 random / bit-flipped packets: no crash, accepted intents always in bounds")


## True when any decoder accepts the bytes.
func _decodes(bytes: PackedByteArray) -> bool:
	var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
	var snapshot: NetSnapshotCodec.Snapshot = NetSnapshotCodec.Snapshot.new()
	var any: bool = M.decode_hello(bytes) != null or M.decode_welcome(bytes) != null \
			or M.decode_reject(bytes) != null or M.decode_player_joined(bytes) != null \
			or M.decode_player_left(bytes) != 0 or M.decode_ping(bytes) != null or M.decode_pong(bytes) != null
	any = NetIntentCodec.decode(bytes, packet, PITCH_MIN, PITCH_MAX) or any
	return NetSnapshotCodec.decode(bytes, snapshot) or any
