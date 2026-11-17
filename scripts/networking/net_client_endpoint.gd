class_name NetClientEndpoint
extends RefCounted
## Client side of a NetSession: sends Hello once connected, accepts the
## Welcome, routes server messages out as signals, and ends the session with a
## reason on Reject, connection loss, or server silence (watchdog).

var welcomed: bool = false

var _session: NetSession
var _player_name: String
var _last_heard: float = 0.0


func _init(session: NetSession, player_name: String) -> void:
	_session = session
	_player_name = player_name


func on_connected_to_server() -> void:
	var hello: NetMessages.Hello = NetMessages.Hello.new()
	hello.protocol_version = _session.config.protocol_version
	hello.name = _player_name
	_session.send_to_server(NetMessages.encode_hello(hello), true)


func upkeep() -> void:
	var now: float = _session.session_time
	var config: NetworkConfig = _session.config
	if not welcomed and now > config.handshake_timeout + 2.0:
		fail("Could not connect to the server (no answer).")
	elif welcomed and now - _last_heard > config.server_timeout:
		fail("Server not responding.")


func receive(bytes: PackedByteArray) -> void:
	_last_heard = _session.session_time
	var kind: int = NetMessages.peek_id(bytes)
	if bytes.size() > _session.config.max_packet_bytes or not NetMessages.is_server_to_client(kind):
		_session.stats.invalid_packets += 1
	elif kind == NetMessages.Id.REJECT:
		var reject: NetMessages.Reject = NetMessages.decode_reject(bytes)
		fail(NetMessages.reject_text(reject.reason) if reject != null else "Connection refused.")
	elif kind == NetMessages.Id.WELCOME:
		_welcome(NetMessages.decode_welcome(bytes))
	elif not welcomed:
		return
	elif kind == NetMessages.Id.SNAPSHOT:
		_session.stats.on_snapshot()
		_session.snapshot_received.emit(bytes)
	elif kind == NetMessages.Id.PLAYER_JOINED:
		var joined: NetMessages.PlayerJoined = NetMessages.decode_player_joined(bytes)
		if joined != null:
			_session.player_joined.emit(joined.peer_id, joined.spawn_slot, joined.name)
	elif kind == NetMessages.Id.PLAYER_LEFT:
		var left: int = NetMessages.decode_player_left(bytes)
		if left != 0:
			_session.player_left.emit(left)
	elif kind == NetMessages.Id.PONG:
		var pong: NetMessages.Pong = NetMessages.decode_pong(bytes)
		if pong != null:
			_session.pong_received.emit(pong)


func _welcome(welcome: NetMessages.Welcome) -> void:
	if welcomed:
		return
	if welcome == null or welcome.peer_id != _session.unique_id():
		fail("Invalid Welcome from the server.")
		return
	welcomed = true
	_session.local_peer_id = welcome.peer_id
	_session.connected.emit(welcome)


## Ends the session once with a reason for the menu.
func fail(reason: String) -> void:
	if _session.is_closed():
		return
	_session.close()
	_session.disconnected.emit(reason)
