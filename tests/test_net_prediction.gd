extends "res://tests/scene_test_case.gd"
## Phase 4C (in the real level): ClientPrediction reconciliation with injected
## server divergence (small: replayed and hidden by a decaying visual offset;
## large: snapped), no correction when the server agrees, stale acks ignored,
## replay muted; RemotePlayerInterpolator never draws a player backwards under
## jitter, reordering, duplicates and loss; redundant intents make the loss of
## every 3rd IntentPacket invisible to the server.

const DT: float = 1.0 / 30.0

var _config: NetworkConfig
var _jumps: int = 0


func run(tree: SceneTree) -> void:
	await start(tree)
	_config = load("res://resources/configuration/network_config.tres")
	player.set_physics_process(false)
	player.jumped.connect(func() -> void: _jumps += 1)
	await _test_reconciliation()
	await _test_interpolation()
	await _test_redundancy()
	await finish()


func _walk_intent(seq: int) -> PlayerIntent:
	var intent: PlayerIntent = PlayerIntent.new()
	intent.move = Vector2(0, -1)
	intent.look_yaw = 0.3
	intent.wants_jump = seq == 25
	return intent


func _test_reconciliation() -> void:
	await place(Vector3(0, 0.02, 3), 0.0)
	var prediction: ClientPrediction = ClientPrediction.new(player, _config)
	var states: Dictionary = {}
	for seq: int in range(1, 41):
		await tree_ref.physics_frame
		var intent: PlayerIntent = _walk_intent(seq)
		prediction.record_intent(seq, intent)
		player.simulate(intent, DT)
		states[seq] = PlayerSimState.new()
		states[seq].capture(player)
	await tree_ref.physics_frame
	check(not prediction.reconcile(10, states[10]), "server agrees at ack 10: no correction")
	check(prediction.compared == 1 and prediction.corrections == 0, "one comparison, zero corrections")
	var jumps_before: int = _jumps
	var before: Vector3 = player.global_position
	var server: PlayerSimState = PlayerSimState.new()
	server.copy_from(states[20])
	server.position += Vector3(0.3, 0, 0) # injected divergence
	check(prediction.reconcile(20, server), "0.3 m divergence at ack 20: corrected")
	var shift: Vector3 = player.global_position - before
	check(shift.distance_to(Vector3(0.3, 0, 0)) < 0.02, "replay of 21..40 (incl. a jump) from the server state carries the shift (%s)" % shift)
	check(_jumps == jumps_before, "replay is muted: the replayed jump emitted no signal")
	var drawn: Vector3 = player.global_position + prediction.visual_offset
	check(drawn.distance_to(before) < 0.0001 and prediction.snaps == 0,
			"no visible snap: the visual stays where it was (offset %s)" % prediction.visual_offset)
	for i: int in 10:
		prediction.decay(DT)
	check(prediction.visual_offset.length() < 0.01, "the hidden correction fades within 0.33 s (%.4f m)" % prediction.visual_offset.length())
	check(not prediction.reconcile(15, states[15]), "a stale ack (15 < 20) is ignored")
	var far: PlayerSimState = PlayerSimState.new()
	far.copy_from(states[30])
	far.position += Vector3(0, 0, 3.0)
	prediction.reconcile(30, far)
	check(prediction.snaps == 1 and prediction.visual_offset == Vector3.ZERO and prediction.corrections == 2,
			"a 3 m divergence (above snap_threshold %.1f m) snaps" % _config.snap_threshold)
	player.set_visual_offset(Vector3.ZERO)


func _test_interpolation() -> void:
	var proxy: Player = main.spawn_network_player(777, 5, false, "Proxy")
	proxy.set_physics_process(false)
	var interpolator: RemotePlayerInterpolator = RemotePlayerInterpolator.new(proxy, 3.0, 30)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	# Server walks +X at 4 m/s; snapshots arrive with jitter (reordered), 5% lost, some duplicated.
	var arrivals: Array = []
	for tick: int in 300:
		if rng.randf() < 0.05:
			continue
		var arrive: float = tick + 1.5 + rng.randf_range(-0.9, 0.9) # in ticks
		arrivals.append([arrive, tick])
		if rng.randf() < 0.05:
			arrivals.append([arrive + 0.4, tick])
	arrivals.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var record: NetSnapshotCodec.PlayerRecord = NetSnapshotCodec.PlayerRecord.new()
	record.velocity = Vector3(4, 0, 0)
	record.on_floor = true
	var next_arrival: int = 0
	var last_x: float = -INF
	var backwards: float = 0.0
	var frame_time: float = 0.0
	while frame_time < 300.0:
		while next_arrival < arrivals.size() and arrivals[next_arrival][0] <= frame_time:
			var tick: int = arrivals[next_arrival][1]
			record.position = Vector3(tick * 4.0 / 30.0, 0, 20)
			interpolator.push(tick, record)
			next_arrival += 1
		# The timeline estimate wobbles (and sometimes steps back); the drawn tick must not.
		interpolator.update(frame_time - 3.0 + rng.randf_range(-0.6, 0.6))
		if last_x > -INF:
			backwards = maxf(backwards, last_x - proxy.global_position.x)
		last_x = proxy.global_position.x
		frame_time += 1.0 / 1.5 # ~45 FPS of rendering against 30 Hz ticks
	check(backwards <= 0.0001, "interpolated remote player never moves backwards (worst %.5f m)" % backwards)
	check(absf(proxy.global_position.x - 299 * 4.0 / 30.0) < 0.5, "and ends where the server had it (%.2f)" % proxy.global_position.x)
	proxy.queue_free()
	await tree_ref.physics_frame


## The client sends 200 intents, 4 per packet; every 3rd packet is lost. The
## server's buffer still applies all 200, in order, so the result is unchanged.
func _test_redundancy() -> void:
	var buffer: NetInputBuffer = NetInputBuffer.new(_config.input_buffer_ticks, _config.input_buffer_max, _config.max_repeat_ticks)
	var history: Array[PlayerIntent] = []
	for i: int in 4:
		history.append(PlayerIntent.new())
	var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
	var sent: Array[PlayerIntent] = []
	var applied: Array[PlayerIntent] = []
	var out: PlayerIntent = PlayerIntent.new()
	for seq: int in range(1, 201):
		var intent: PlayerIntent = PlayerIntent.new()
		intent.move = Vector2(sin(seq * 0.1), -1).limit_length(1.0)
		intent.look_yaw = seq * 0.01
		intent.wants_jump = seq % 37 == 0
		NetIntentCodec.quantize(intent, -1.2, 1.0)
		sent.append(intent)
		var oldest: PlayerIntent = history.pop_back()
		oldest.copy_from(intent)
		history.push_front(oldest)
		if seq % 3 != 0: # every 3rd packet lost
			NetIntentCodec.decode(NetIntentCodec.encode(seq, history, mini(seq, 4)), packet, -1.2, 1.0)
			for i: int in range(packet.count - 1, -1, -1):
				buffer.push(packet.sequence_of(i), packet.intents[i])
		var status: NetInputBuffer.Pop = buffer.pop(out)
		if status == NetInputBuffer.Pop.FRESH:
			var copy: PlayerIntent = PlayerIntent.new()
			copy.copy_from(out)
			applied.append(copy)
	# Drain what is still buffered (popping past it would correctly repeat).
	while buffer.buffered > 0:
		if buffer.pop(out) == NetInputBuffer.Pop.FRESH:
			var copy: PlayerIntent = PlayerIntent.new()
			copy.copy_from(out)
			applied.append(copy)
	var same: bool = applied.size() == 200
	for i: int in mini(applied.size(), 200):
		same = same and applied[i].move == sent[i].move and applied[i].look_yaw == sent[i].look_yaw \
				and applied[i].wants_jump == sent[i].wants_jump
	check(same and buffer.repeated == 0 and buffer.neutral == 0,
			"every 3rd packet lost: all 200 intents applied fresh and in order (applied %d, repeated %d)" % [applied.size(), buffer.repeated])
	# Same intents -> same server result (simulated twice from one state).
	await place(Vector3(0, 0.02, 3), 0.0)
	var start: PlayerSimState = PlayerSimState.new()
	start.capture(player)
	var results: Array[Vector3] = []
	for stream: Array[PlayerIntent] in [sent, applied]:
		await tree_ref.physics_frame
		start.apply(player)
		for intent: PlayerIntent in stream:
			player.simulate(intent, DT)
		results.append(player.global_position)
	check(results[0].distance_to(results[1]) < 0.0001, "server result unchanged by the losses (%s vs %s)" % results)
