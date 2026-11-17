extends "res://tests/test_case.gd"
## Phase 4A: Snapshot round trip (exact own state, quantised records within the
## documented bounds), the 20-player size budget, and truncation/fuzz safety.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func run(_tree: SceneTree) -> void:
	_rng.seed = 77
	var own: PlayerSimState = PlayerSimState.new()
	own.position = Vector3(12.345678, 0.987654, -33.25)
	own.velocity = Vector3(-4.1, 5.5, 0.3)
	own.yaw = PackedFloat32Array([2.71828])[0] # rotation.y is single precision
	own.on_floor = false
	own.crouched = true
	own.time_since_grounded = 0.1 + 1.0 / 30.0 # a double that float32 could not hold
	own.jump_used = true
	own.locomotion = LocomotionState.State.FALLING
	own.aiming = true
	own.last_airborne_vertical_velocity = -3.75
	own.gate_bits = RespawnInputGate.BIT_FIRE | RespawnInputGate.BIT_CROUCH
	var records: Array[NetSnapshotCodec.PlayerRecord] = []
	for i: int in 20:
		records.append(_random_record(i))
	var part: PackedByteArray = NetSnapshotCodec.encode_records(records, 20)
	var bytes: PackedByteArray = NetSnapshotCodec.encode(123456, 789, own, part)
	check(bytes.size() == 12 + NetSnapshotCodec.OWN_STATE_BYTES + 20 * NetSnapshotCodec.RECORD_BYTES,
			"snapshot size: 12 + 43 + 30 per record (%d bytes)" % bytes.size())
	check(bytes.size() <= 1200, "20-player snapshot fits the 1200-byte packet limit (%d)" % bytes.size())
	var snap: NetSnapshotCodec.Snapshot = NetSnapshotCodec.Snapshot.new()
	check(NetSnapshotCodec.decode(bytes, snap) and snap.server_tick == 123456 and snap.ack_seq == 789
			and snap.has_own and snap.record_count == 20, "snapshot header round trip")
	check(snap.own.equals(own), "own state round-trips exactly (%s)" % snap.own.diff(own))
	var worst: PackedFloat64Array = [0.0, 0.0, 0.0, 0.0, 0.0] # pos, yaw, pitch, height, velocity
	var flags_ok: bool = true
	for i: int in 20:
		var a: NetSnapshotCodec.PlayerRecord = records[i]
		var b: NetSnapshotCodec.PlayerRecord = snap.records[i]
		worst[0] = maxf(worst[0], a.position.distance_to(b.position))
		worst[1] = maxf(worst[1], absf(angle_difference(a.yaw, b.yaw)))
		worst[2] = maxf(worst[2], absf(a.pitch - b.pitch))
		worst[3] = maxf(worst[3], absf(a.height - b.height))
		var dv: Vector3 = (a.velocity - b.velocity).abs()
		worst[4] = maxf(worst[4], maxf(dv.x, maxf(dv.y, dv.z)))
		flags_ok = flags_ok and a.peer_id == b.peer_id and a.crouched == b.crouched and a.aiming == b.aiming \
				and a.on_floor == b.on_floor and a.locomotion == b.locomotion
	check(flags_ok, "record ids and discrete fields exact")
	check(worst[0] == 0.0 and worst[1] <= PI / 65536.0 + 1e-9 and worst[2] <= 5e-5 + 1e-9
			and worst[3] <= 0.0005 + 1e-9 and worst[4] <= 0.005 + 1e-6,
			"record quantisation: position exact, yaw <= 4.8e-5, pitch <= 5e-5, height <= 0.5 mm, velocity <= 0.005 m/s (worst %s)" % str(worst))

	var no_own: PackedByteArray = NetSnapshotCodec.encode(5, 0, null, NetSnapshotCodec.encode_records(records, 2))
	check(NetSnapshotCodec.decode(no_own, snap) and not snap.has_own and snap.record_count == 2,
			"snapshot without own state (dedicated-server spectator shape)")
	var wrong_version: PackedByteArray = bytes.duplicate()
	wrong_version[9] = 2
	check(not NetSnapshotCodec.decode(wrong_version, snap), "unknown record layout version is rejected")
	var nan: PackedByteArray = no_own.duplicate()
	nan.encode_float(12 + 4, NAN) # first record: after the 12-byte header and its peer id
	check(not NetSnapshotCodec.decode(nan, snap), "a non-finite position is rejected")
	var truncated_ok: bool = true
	for length: int in bytes.size():
		truncated_ok = truncated_ok and not NetSnapshotCodec.decode(bytes.slice(0, length), snap)
	check(truncated_ok, "every truncation of a snapshot is invalid")
	var survived: bool = true
	for i: int in 1500:
		var fuzzed: PackedByteArray = bytes.duplicate()
		for flip: int in _rng.randi_range(1, 4):
			fuzzed[_rng.randi() % fuzzed.size()] = _rng.randi() % 256
		if NetSnapshotCodec.decode(fuzzed, snap):
			survived = survived and snap.record_count <= NetSnapshotCodec.MAX_RECORDS \
					and snap.own.position.is_finite()
	check(survived, "1500 corrupted snapshots: no crash, decoded values always finite and bounded")


func _random_record(i: int) -> NetSnapshotCodec.PlayerRecord:
	var rec: NetSnapshotCodec.PlayerRecord = NetSnapshotCodec.PlayerRecord.new()
	rec.peer_id = 1000 + i * 7919
	rec.position = Vector3(_rng.randf_range(-40, 40), _rng.randf_range(0, 3), _rng.randf_range(-40, 40))
	rec.yaw = _rng.randf_range(-PI, PI)
	rec.pitch = _rng.randf_range(-1.2, 1.0)
	rec.crouched = i % 3 == 0
	rec.aiming = i % 2 == 0
	rec.on_floor = i % 5 != 0
	rec.locomotion = (i % LocomotionState.State.size()) as LocomotionState.State
	rec.height = 1.2 if rec.crouched else 1.8
	rec.velocity = Vector3(_rng.randf_range(-7, 7), _rng.randf_range(-20, 6), _rng.randf_range(-7, 7))
	return rec
