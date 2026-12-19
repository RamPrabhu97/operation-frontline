class_name NetClient
extends Node
## Client side of a network session: spawns the local player (on Welcome) and
## remote proxies (on PlayerJoined), sends one IntentPacket per tick with the
## newest intents (process_physics_priority -10: before the players tick),
## pings, and routes snapshots: remote records to their interpolators, the own
## state to ClientPrediction. The local player is predicted: it simulates its
## own quantised intent at once; reconciliation runs at the start of the next
## physics tick (never in the idle frame where packets arrive).

var local_player: Player
var clock: NetClock
var prediction: ClientPrediction

var _session: NetSession
var _game: GameManager
var _config: NetworkConfig
var _source: IntentSource
var _proxies: Dictionary = {}
## peer id -> last drawn position of players who left (for the bot report).
var _departed: Dictionary = {}
var _seq: int = 0
var _history: Array[PlayerIntent] = []
var _snapshot: NetSnapshotCodec.Snapshot = NetSnapshotCodec.Snapshot.new()
var _newest_snapshot_tick: int = -1
var _ping_elapsed: float = 0.0
var _pitch_min: float
var _pitch_max: float
var _bot_source: IntentSource
## Newest own state received and the sequence it acknowledges (0 = none pending).
var _pending_state: PlayerSimState = PlayerSimState.new()
var _pending_ack: int = 0


## bot_source replaces the keyboard/mouse input of the local player (bot test tool).
func setup(session: NetSession, game: GameManager, camera_config: CameraConfig, bot_source: IntentSource) -> void:
	_session = session
	_game = game
	_config = session.config
	_bot_source = bot_source
	clock = NetClock.new(_config.tick_rate)
	_pitch_min = deg_to_rad(camera_config.pitch_min_degrees)
	_pitch_max = deg_to_rad(camera_config.pitch_max_degrees)
	for i: int in _config.intent_redundancy:
		_history.append(PlayerIntent.new())
	process_physics_priority = -10
	set_physics_process(false)
	set_process(false)
	session.connected.connect(_on_connected)
	session.player_joined.connect(_on_player_joined)
	session.player_left.connect(_on_player_left)
	session.snapshot_received.connect(_on_snapshot)
	session.pong_received.connect(_on_pong)


func proxies() -> Dictionary:
	return _proxies


func _on_connected(welcome: NetMessages.Welcome) -> void:
	local_player = _game.spawn_network_player(welcome.peer_id, welcome.spawn_slot, true, "")
	_source = local_player.get_intent_source()
	if _bot_source != null:
		local_player.add_child(_bot_source)
		_source = _bot_source
	local_player.set_intent_source(null) # this node fills (and sends) the intent first
	prediction = ClientPrediction.new(local_player, _config)
	set_physics_process(true)
	set_process(true)


func _on_player_joined(peer_id: int, slot: int, player_name: String) -> void:
	if peer_id == _session.local_peer_id or _proxies.has(peer_id):
		return
	var proxy: Player = _game.spawn_network_player(peer_id, slot, false, player_name)
	proxy.simulation_enabled = false
	proxy.set_physics_process(false)
	proxy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_proxies[peer_id] = RemotePlayerInterpolator.new(proxy, _config.max_extrapolation_ticks, _config.tick_rate)


func _on_player_left(peer_id: int) -> void:
	var interpolator: RemotePlayerInterpolator = _proxies.get(peer_id)
	if interpolator != null:
		_departed[peer_id] = interpolator.player.global_position
		interpolator.player.queue_free()
		_proxies.erase(peer_id)


func _physics_process(delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	if _pending_ack > 0:
		prediction.reconcile(_pending_ack, _pending_state)
		_session.stats.corrections = prediction.corrections
		_pending_ack = 0
	var intent: PlayerIntent = local_player.intent
	_source.fill_intent(intent)
	NetIntentCodec.quantize(intent, _pitch_min, _pitch_max)
	_seq += 1
	var oldest: PlayerIntent = _history.pop_back()
	oldest.copy_from(intent)
	_history.push_front(oldest)
	prediction.record_intent(_seq, intent) # the player simulates it right after this node
	_session.send_to_server(NetIntentCodec.encode(_seq, _history, mini(_seq, _history.size())), false)
	_ping_elapsed += delta
	if _ping_elapsed >= _config.ping_interval:
		_ping_elapsed = 0.0
		_session.send_to_server(NetMessages.encode_ping(Time.get_ticks_msec() & 0xFFFFFFFF), false)
	_session.stats.add_work(Time.get_ticks_usec() - start)


func _process(delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	if prediction != null:
		prediction.decay(delta)
	if clock.has_timeline():
		var render: float = clock.timeline_tick(_now()) - _config.interpolation_delay_ticks
		for interpolator: RemotePlayerInterpolator in _proxies.values():
			interpolator.update(render)
	_session.stats.add_work(Time.get_ticks_usec() - start)


func _on_snapshot(bytes: PackedByteArray) -> void:
	if not NetSnapshotCodec.decode(bytes, _snapshot):
		_session.stats.invalid_packets += 1
		return
	clock.on_snapshot(_snapshot.server_tick, _now())
	var newest: bool = _snapshot.server_tick > _newest_snapshot_tick
	_newest_snapshot_tick = maxi(_newest_snapshot_tick, _snapshot.server_tick)
	if newest and _snapshot.has_own and _snapshot.ack_seq > 0:
		_pending_state.copy_from(_snapshot.own)
		_pending_ack = _snapshot.ack_seq
	for i: int in _snapshot.record_count:
		var record: NetSnapshotCodec.PlayerRecord = _snapshot.records[i]
		var interpolator: RemotePlayerInterpolator = _proxies.get(record.peer_id)
		if interpolator != null:
			interpolator.push(_snapshot.server_tick, record)


func _on_pong(pong: NetMessages.Pong) -> void:
	var now_ms: int = Time.get_ticks_msec() & 0xFFFFFFFF
	var rtt_ms: int = (now_ms - pong.client_time_ms) & 0xFFFFFFFF
	var now: float = _now()
	clock.on_pong(now - rtt_ms / 1000.0, pong.server_tick, now)
	_session.stats.rtt_ms = clock.rtt * 1000.0


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## Bot test runs: own and seen positions plus network stats.
func report() -> PackedStringArray:
	var lines: PackedStringArray = []
	if local_player != null:
		var p: Vector3 = local_player.global_position
		lines.append("own %d %s %s %s" % [_session.local_peer_id, String.num(p.x, 4), String.num(p.y, 4), String.num(p.z, 4)])
	for peer_id: int in _proxies:
		var q: Vector3 = (_proxies[peer_id] as RemotePlayerInterpolator).player.global_position
		lines.append("seen %d %s %s %s" % [peer_id, String.num(q.x, 4), String.num(q.y, 4), String.num(q.z, 4)])
	for peer_id: int in _departed: # left before this report; finite routes end standing still
		var d: Vector3 = _departed[peer_id]
		lines.append("seen %d %s %s %s left" % [peer_id, String.num(d.x, 4), String.num(d.y, 4), String.num(d.z, 4)])
	lines.append("stats %s snapshots_total=%d" % [_session.stats.summary(), _session.stats.snapshots_total])
	if prediction != null:
		lines.append("prediction corrections %d snaps %d compared %d max_error %s replayed %d pending %d" % [
			prediction.corrections, prediction.snaps, prediction.compared, String.num(prediction.max_error, 5),
			prediction.replayed_ticks, prediction.pending()])
	return lines
