extends "res://tests/test_case.gd"
## Phase 4B: NetSession over real ENet on localhost, server and clients in one
## process (each session has its own SceneMultiplayer). Accept, join/leave
## announcements, server full, version mismatch, mid-handshake disconnect,
## handshake timeout, and clients noticing a dead server.

const PORT: int = 27811

var _tree: SceneTree
var _cfg: NetworkConfig
var _joined: Array[int] = []
var _left: Array[int] = []


func run(tree: SceneTree) -> void:
	_tree = tree
	await tree.process_frame # the root enters the tree after _initialize
	_cfg = (load("res://resources/configuration/network_config.tres") as NetworkConfig).duplicate()
	_cfg.max_players = 2
	_cfg.handshake_timeout = 1.0
	_cfg.server_timeout = 1.0
	var server: NetSession = _session("Server", _cfg)
	server.spawn_provider = func(slot: int) -> Transform3D: return Transform3D(Basis(), Vector3(slot * 2.0, 0, 3))
	server.player_joined.connect(func(id: int, _slot: int, _name: String) -> void: _joined.append(id))
	server.player_left.connect(func(id: int) -> void: _left.append(id))
	check(server.host(PORT) == OK and server.role == NetRole.Role.SERVER, "dedicated server listens on %d" % PORT)

	var a: Dictionary = _client("A", _cfg)
	var b: Dictionary = _client("B", _cfg)
	await _until(func() -> bool: return a.welcome != null and b.welcome != null and b.seen.size() == 2 and a.seen.size() == 2)
	check(a.welcome != null and b.welcome != null, "two clients welcomed")
	if a.welcome == null or b.welcome == null:
		await _cleanup([server, a.session, b.session])
		return
	check(_joined.size() == 2 and a.welcome.spawn_slot != b.welcome.spawn_slot
			and a.welcome.spawn_position != b.welcome.spawn_position,
			"server admitted both with distinct slots and spawn points (%d, %d)" % [a.welcome.spawn_slot, b.welcome.spawn_slot])
	check(a.welcome.tick_rate == 30 and a.welcome.peer_id == a.session.unique_id(), "Welcome carries tick rate and the assigned peer id")
	check(a.seen.has(b.welcome.peer_id) and b.seen.has(a.welcome.peer_id), "each client was told about the other (PlayerJoined)")

	var c: Dictionary = _client("C", _cfg)
	await _until(func() -> bool: return c.reason != "")
	check(c.reason == "Server full.", "third client rejected: server full (got '%s')" % c.reason)
	var old: NetworkConfig = _cfg.duplicate()
	old.protocol_version = 99
	var d: Dictionary = _client("D", old)
	await _until(func() -> bool: return d.reason != "")
	check(d.reason.begins_with("Version mismatch"), "other protocol version rejected with a clear message (got '%s')" % d.reason)
	check(_joined.size() == 2, "rejected clients never became players")

	# Mid-handshake: connect and vanish before Hello; and connect and stay silent.
	var vanish: ENetMultiplayerPeer = _raw_peer("Vanish")
	await _until(func() -> bool: return server.server.peers.pending.size() >= 1, 60)
	vanish.close()
	var silent: ENetMultiplayerPeer = _raw_peer("Silent")
	await _until(func() -> bool: return server.server.peers.pending.size() == 1, 60)
	await _until(func() -> bool: return server.server.peers.pending.is_empty(), 90)
	check(server.server.peers.pending.is_empty() and _joined.size() == 2,
			"mid-handshake disconnect and a silent connection (dropped after the 1 s handshake timeout) leave no player")
	silent.close()

	a.session.close()
	await _until(func() -> bool: return _left.size() == 1 and b.gone.size() == 1)
	check(_left == [a.welcome.peer_id] and b.gone == [a.welcome.peer_id], "a leaving client is despawned and announced (PlayerLeft)")

	server.close()
	await _until(func() -> bool: return b.reason != "", 120)
	check(b.reason != "", "a client notices the server is gone and ends with a reason (got '%s')" % b.reason)
	await _cleanup([server, a.session, b.session, c.session, d.session])


func _session(node_name: String, cfg: NetworkConfig) -> NetSession:
	var session: NetSession = NetSession.new()
	session.name = node_name
	session.config = cfg
	_tree.root.add_child(session)
	return session


## A client and what it observed: welcome, peers announced/left, failure reason.
func _client(node_name: String, cfg: NetworkConfig) -> Dictionary:
	var state: Dictionary = {session = _session(node_name, cfg), welcome = null, seen = [], gone = [], reason = ""}
	var session: NetSession = state.session
	session.connected.connect(func(w: NetMessages.Welcome) -> void: state.welcome = w)
	session.player_joined.connect(func(id: int, _s: int, _n: String) -> void: state.seen.append(id))
	session.player_left.connect(func(id: int) -> void: state.gone.append(id))
	session.disconnected.connect(func(reason: String) -> void: state.reason = reason)
	session.join("127.0.0.1", PORT, node_name)
	return state


## A bare ENet client in its own SceneMultiplayer branch (no handshake at all).
func _raw_peer(node_name: String) -> ENetMultiplayerPeer:
	var holder: Node = Node.new()
	holder.name = node_name
	_tree.root.add_child(holder)
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	peer.create_client("127.0.0.1", PORT, 2)
	var mp: SceneMultiplayer = SceneMultiplayer.new()
	_tree.set_multiplayer(mp, holder.get_path())
	mp.multiplayer_peer = peer
	return peer


func _until(condition: Callable, max_frames: int = 150) -> void:
	for i: int in max_frames:
		if condition.call():
			return
		await _tree.physics_frame


func _cleanup(sessions: Array) -> void:
	for session: NetSession in sessions:
		session.close()
		session.queue_free()
	for holder_name: String in ["Vanish", "Silent"]:
		var holder: Node = _tree.root.get_node_or_null(holder_name)
		if holder != null:
			_tree.set_multiplayer(null, holder.get_path())
			holder.queue_free()
	await _tree.physics_frame
	await _tree.physics_frame
