class_name NetSession
extends Node
## Owns the ENet peer and a SceneMultiplayer of its own (assigned to this node's
## subtree, so a server and clients can share one process in tests): transport
## (send_bytes / peer_packet only, no RPCs), roles, sending and the per-tick
## upkeep. Receiving and the handshake live in NetServerEndpoint and
## NetClientEndpoint. No gameplay: simulation messages leave through signals
## (architecture §13.2).

signal connected(welcome: NetMessages.Welcome)
signal disconnected(reason: String)
signal player_joined(peer_id: int, slot: int, player_name: String)
signal player_left(peer_id: int)
signal intent_received(peer_id: int, bytes: PackedByteArray)
signal snapshot_received(bytes: PackedByteArray)
signal pong_received(pong: NetMessages.Pong)

const CHANNEL_RELIABLE: int = 0
const CHANNEL_UNRELIABLE: int = 1
const SERVER_PEER_ID: int = 1

var role: NetRole.Role = NetRole.Role.OFFLINE
var config: NetworkConfig
var stats: NetStats = NetStats.new()
var local_peer_id: int = 0
## Server: the current tick (set by ServerSimulation), sent in Welcome and Pong.
var server_tick: int = 0
## Server: Callable(slot: int) -> Transform3D for the Welcome's spawn info.
var spawn_provider: Callable
## Debug only (--sim-* options): delays and drops this process's outgoing packets.
var simulator: NetworkConditionSimulator
## Session seconds, advanced by physics ticks (limits, timeouts).
var session_time: float = 0.0
## Server only.
var server: NetServerEndpoint
## Client only.
var client: NetClientEndpoint

var _mp: SceneMultiplayer
var _peer: ENetMultiplayerPeer
var _closed: bool = false


func _ready() -> void:
	set_physics_process(false)


## Starts a server; with a non-empty local_name it is a host (peer 1 plays).
func host(port: int, local_name: String = "") -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error: Error = _peer.create_server(port, config.max_players + 4, 2)
	if error != OK:
		return error
	role = NetRole.Role.HOST if not local_name.is_empty() else NetRole.Role.SERVER
	local_peer_id = SERVER_PEER_ID
	server = NetServerEndpoint.new(self)
	_register()
	if role == NetRole.Role.HOST:
		server.admit_local(local_name)
	return OK


func join(address: String, port: int, player_name: String) -> Error:
	_peer = ENetMultiplayerPeer.new()
	var error: Error = _peer.create_client(address, port, 2)
	if error != OK:
		return error
	role = NetRole.Role.CLIENT
	client = NetClientEndpoint.new(self, player_name)
	_register()
	return OK


func is_server() -> bool:
	return server != null


func unique_id() -> int:
	return _mp.get_unique_id() if _mp != null else 0


func send_to(peer_id: int, bytes: PackedByteArray, reliable: bool) -> void:
	# While closing, ENet fires disconnect callbacks synchronously; sending then
	# would touch a host that is being destroyed.
	if _closed or _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	stats.on_sent(bytes.size())
	if simulator != null:
		simulator.queue(bytes, peer_id, reliable, session_time)
	else:
		transmit(bytes, peer_id, reliable)


## Puts bytes on the wire now (the simulator calls this when a packet is due).
func transmit(bytes: PackedByteArray, peer_id: int, reliable: bool) -> void:
	# Delayed (simulated) packets may outlive their peer.
	if simulator != null and _mp != null and not _mp.get_peers().has(peer_id):
		return
	if _closed or _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_mp.send_bytes(bytes, peer_id, MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable
			else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, CHANNEL_RELIABLE if reliable else CHANNEL_UNRELIABLE)


func send_to_server(bytes: PackedByteArray, reliable: bool) -> void:
	send_to(SERVER_PEER_ID, bytes, reliable)


## Server: drops a connection (no message).
func disconnect_peer(peer_id: int) -> void:
	if _peer != null:
		_peer.disconnect_peer(peer_id)


## Ends the session. Often called from a SceneMultiplayer signal (during its
## poll), so the teardown is deferred: freeing the API mid-poll crashes Godot.
func close() -> void:
	if _closed:
		return
	_closed = true
	set_physics_process(false)
	if is_inside_tree() and _mp != null:
		_teardown.call_deferred(get_tree(), get_path(), _mp, _peer)
	elif _peer != null:
		_peer.close()
	_mp = null


static func _teardown(tree: SceneTree, path: NodePath, mp: SceneMultiplayer, peer: ENetMultiplayerPeer) -> void:
	if peer != null:
		peer.close()
	if tree.get_multiplayer(path) == mp:
		tree.set_multiplayer(null, path)


func is_closed() -> bool:
	return _closed


func _exit_tree() -> void:
	close()


func _register() -> void:
	_mp = SceneMultiplayer.new()
	_mp.server_relay = false
	get_tree().set_multiplayer(_mp, get_path())
	_mp.multiplayer_peer = _peer
	_mp.peer_packet.connect(_on_packet)
	if server != null:
		_mp.peer_connected.connect(server.on_peer_connected)
		_mp.peer_disconnected.connect(server.on_peer_disconnected)
	else:
		_mp.connected_to_server.connect(client.on_connected_to_server)
		_mp.connection_failed.connect(client.fail.bind("Could not connect to the server."))
		_mp.server_disconnected.connect(client.fail.bind("The server closed the connection."))
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var start: int = Time.get_ticks_usec()
	session_time += delta
	stats.on_tick(config.absorbable_gap_ms())
	stats.advance(delta)
	if simulator != null:
		simulator.flush(self, session_time)
		stats.simulated_drops = simulator.dropped
	if server != null:
		server.upkeep()
	else:
		client.upkeep()
	stats.add_work(Time.get_ticks_usec() - start)


func _on_packet(peer_id: int, bytes: PackedByteArray) -> void:
	var start: int = Time.get_ticks_usec()
	stats.on_received(bytes.size())
	if server != null:
		server.receive(peer_id, bytes)
	else:
		client.receive(bytes)
	stats.add_work(Time.get_ticks_usec() - start)
