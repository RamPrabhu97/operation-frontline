extends "res://tests/test_case.gd"
## Phase 4B/4D: a crafted malicious client against a real server game (the
## SERVER role of main.tscn, in process). The server never accepts a client
## position: a fake Snapshot carrying one, oversize/garbage packets and an
## absurd sequence number are dropped and counted, the player stays where the
## server simulated it, and further abuse disconnects the client. A packet
## flood is rate-limited and kicked.

const PORT: int = 27951

var _tree: SceneTree
var _game: GameManager


func run(tree: SceneTree) -> void:
	_tree = tree
	await tree.process_frame
	var launch: NetLaunchOptions = NetLaunchOptions.new()
	launch.role = NetRole.Role.SERVER
	launch.port = PORT
	_game = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	_game.launch = launch
	(_game.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(_game)
	await _frames(2)
	var server: NetSession = _game.network.session
	check(server.role == NetRole.Role.SERVER and _game.local_player == null, "dedicated server role: no local player")

	var evil: Dictionary = _client("Evil")
	await _until(func() -> bool: return evil.welcome != null)
	check(evil.welcome != null, "malicious client completes the handshake")
	if evil.welcome == null:
		await _cleanup([evil.session])
		return
	var victim: Player = _game.network.server_simulation.get_player(evil.welcome.peer_id)
	await _frames(10)
	var spawn: Vector3 = victim.global_position
	var invalid_before: int = server.stats.invalid_packets
	var session: NetSession = evil.session
	# 1. A "snapshot" claiming the player is 50 m away (wrong direction: dropped).
	var fake: NetSnapshotCodec.PlayerRecord = NetSnapshotCodec.PlayerRecord.new()
	fake.peer_id = evil.welcome.peer_id
	fake.position = Vector3(50, 10, 50)
	var forged_own: PlayerSimState = PlayerSimState.new()
	forged_own.position = Vector3(50, 10, 50)
	session.send_to_server(NetSnapshotCodec.encode(1, 1, forged_own, NetSnapshotCodec.encode_records([fake], 1)), true)
	# 2. Oversize, 3. garbage, 4. an intent 1000 sequences ahead.
	var oversize: PackedByteArray = NetIntentCodec.encode(1, [PlayerIntent.new()], 1)
	oversize.resize(2000)
	session.send_to_server(oversize, true)
	session.send_to_server(PackedByteArray([NetMessages.Id.INTENT, 1, 2, 3]), true)
	var far: PlayerIntent = PlayerIntent.new()
	far.move = Vector2(0, -1)
	session.send_to_server(NetIntentCodec.encode(1000, [far], 1), true)
	await _frames(30)
	check(server.stats.invalid_packets - invalid_before == 4, "all four crafted packets counted invalid (%d)" % (server.stats.invalid_packets - invalid_before))
	check(is_instance_valid(victim) and victim.global_position.distance_to(spawn) < 0.001,
			"the server never used the client's position: the player stayed at its simulated spot")
	check(evil.reason == "", "four strikes: still connected (kick at %d)" % server.config.abuse_strikes_to_kick)
	session.send_to_server(PackedByteArray([0xFF]), true)
	await _until(func() -> bool: return evil.reason != "", 60)
	check(evil.reason.contains("invalid packets"), "the fifth invalid packet kicks the client with a reason (got '%s')" % evil.reason)
	check(_game.network.server_simulation.player_count() == 0, "the kicked player is despawned")

	var flood: Dictionary = _client("Flood")
	await _until(func() -> bool: return flood.welcome != null)
	var limited_before: int = server.stats.rate_limited_packets
	for second: int in 8:
		if flood.reason != "":
			break
		for burst: int in 30:
			for k: int in 8:
				(flood.session as NetSession).send_to_server(NetMessages.encode_ping(k), false)
			await _tree.physics_frame
	await _until(func() -> bool: return flood.reason != "", 60)
	check(server.stats.rate_limited_packets > limited_before, "flood: excess packets dropped and counted (%d)" % (server.stats.rate_limited_packets - limited_before))
	check(flood.reason.contains("invalid packets") and _game.network.server_simulation.player_count() == 0,
			"flood: kicked after %d seconds over the limit, player despawned (got '%s')" % [server.config.abuse_strikes_to_kick, flood.reason])
	check(server.role == NetRole.Role.SERVER and not server.is_closed(), "server still running after the abuse")
	await _cleanup([evil.session, flood.session])


func _client(node_name: String) -> Dictionary:
	var session: NetSession = NetSession.new()
	session.name = node_name
	session.config = _game.network.session.config
	_tree.root.add_child(session)
	var state: Dictionary = {session = session, welcome = null, reason = ""}
	session.connected.connect(func(w: NetMessages.Welcome) -> void: state.welcome = w)
	session.disconnected.connect(func(reason: String) -> void: state.reason = reason)
	session.join("127.0.0.1", PORT, node_name)
	return state


func _until(condition: Callable, max_frames: int = 150) -> void:
	for i: int in max_frames:
		if condition.call():
			return
		await _tree.physics_frame


func _frames(count: int) -> void:
	for i: int in count:
		await _tree.physics_frame


func _cleanup(sessions: Array) -> void:
	for session: NetSession in sessions:
		session.close()
		session.queue_free()
	_game.queue_free()
	await _frames(3)
