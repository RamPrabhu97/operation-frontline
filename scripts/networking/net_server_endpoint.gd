class_name NetServerEndpoint
extends RefCounted
## Server side of a NetSession: per-peer limits on every received packet, the
## Hello handshake (version, capacity, slot), routing of intents and pings,
## invalid-packet strikes and kicks, handshake timeouts, and join/leave
## announcements. Malformed input is counted and dropped, never trusted.

## Kicked or rejected peers are disconnected this long after the Reject, so it arrives.
const REJECT_GRACE: float = 0.3

var peers: NetPeerTable

var _session: NetSession
var _config: NetworkConfig
var _drop_at: Dictionary = {}


func _init(session: NetSession) -> void:
	_session = session
	_config = session.config
	peers = NetPeerTable.new(_config.max_players)


## Host mode: the local player takes a slot like everyone else.
func admit_local(local_name: String) -> void:
	var slot: int = peers.admit(NetSession.SERVER_PEER_ID, local_name)
	_session.player_joined.emit(NetSession.SERVER_PEER_ID, slot, peers.names[NetSession.SERVER_PEER_ID])


## Welcomed remote peers (a host's own player excluded).
func remote_players() -> Array:
	return peers.slots.keys().filter(func(id: int) -> bool: return id != NetSession.SERVER_PEER_ID)


func on_peer_connected(peer_id: int) -> void:
	peers.on_connected(peer_id, _session.session_time)


func on_peer_disconnected(peer_id: int) -> void:
	_drop_at.erase(peer_id)
	_forget(peer_id)


## An invalid packet: counted, logged (rate-limited), and a strike.
func report_invalid(peer_id: int, what: String) -> void:
	_session.stats.invalid_packets += 1
	peers.add_strike(peer_id)
	if peers.may_log(peer_id, _session.session_time):
		print("[net] peer %d: %s (strikes %d)" % [peer_id, what, peers.strikes(peer_id)])
	if peers.strikes(peer_id) >= _config.abuse_strikes_to_kick and peers.slots.has(peer_id):
		kick(peer_id, NetMessages.RejectReason.ABUSE)


## Tells the peer why, removes its player now and disconnects it shortly after.
func kick(peer_id: int, reason: NetMessages.RejectReason) -> void:
	var reject: NetMessages.Reject = NetMessages.Reject.new()
	reject.reason = reason
	reject.server_version = _config.protocol_version
	_session.send_to(peer_id, NetMessages.encode_reject(reject), true)
	_drop_at[peer_id] = _session.session_time + REJECT_GRACE
	peers.pending.erase(peer_id)
	_forget(peer_id)


func upkeep() -> void:
	var now: float = _session.session_time
	for peer_id: int in peers.expired_pending(now, _config.handshake_timeout):
		peers.remove(peer_id)
		_session.disconnect_peer(peer_id)
	for peer_id: int in _drop_at.keys():
		if now >= float(_drop_at[peer_id]):
			_drop_at.erase(peer_id)
			_session.disconnect_peer(peer_id)


func receive(peer_id: int, bytes: PackedByteArray) -> void:
	if not peers.allow_packet(peer_id, _session.session_time, _config.max_packets_per_second):
		_session.stats.rate_limited_packets += 1
		if peers.strikes(peer_id) >= _config.abuse_strikes_to_kick and peers.slots.has(peer_id):
			kick(peer_id, NetMessages.RejectReason.ABUSE)
		return
	var kind: int = NetMessages.peek_id(bytes)
	if bytes.size() > _config.max_packet_bytes or not NetMessages.is_client_to_server(kind):
		report_invalid(peer_id, "oversize or not a client message (id %d, %d bytes)" % [kind, bytes.size()])
	elif peers.pending.has(peer_id):
		if kind == NetMessages.Id.HELLO:
			_handshake(peer_id, NetMessages.decode_hello(bytes))
		else:
			report_invalid(peer_id, "message before Hello")
	elif not peers.slots.has(peer_id):
		return # being dropped
	elif kind == NetMessages.Id.INTENT:
		_session.intent_received.emit(peer_id, bytes)
	elif kind == NetMessages.Id.PING:
		_pong(peer_id, NetMessages.decode_ping(bytes))
	else:
		report_invalid(peer_id, "second Hello")


func _pong(peer_id: int, ping: NetMessages.Ping) -> void:
	if ping == null:
		report_invalid(peer_id, "bad Ping")
		return
	var pong: NetMessages.Pong = NetMessages.Pong.new()
	pong.client_time_ms = ping.client_time_ms
	pong.server_tick = _session.server_tick
	_session.send_to(peer_id, NetMessages.encode_pong(pong), false)


func _handshake(peer_id: int, hello: NetMessages.Hello) -> void:
	var reason: NetMessages.RejectReason = NetMessages.RejectReason.NONE
	if hello == null:
		reason = NetMessages.RejectReason.BAD_HELLO
	elif hello.protocol_version != _config.protocol_version:
		reason = NetMessages.RejectReason.VERSION_MISMATCH
	elif peers.is_full():
		reason = NetMessages.RejectReason.SERVER_FULL
	if reason != NetMessages.RejectReason.NONE:
		print("[net] peer %d rejected: %s" % [peer_id, NetMessages.RejectReason.keys()[reason]])
		kick(peer_id, reason)
		return
	var slot: int = peers.admit(peer_id, hello.name)
	var spawn: Transform3D = _session.spawn_provider.call(slot)
	var welcome: NetMessages.Welcome = NetMessages.Welcome.new()
	welcome.peer_id = peer_id
	welcome.server_tick = _session.server_tick
	welcome.tick_rate = _config.tick_rate
	welcome.snapshot_divisor = _config.snapshot_divisor
	welcome.spawn_slot = slot
	welcome.spawn_position = spawn.origin
	welcome.spawn_yaw = spawn.basis.get_euler().y
	_session.send_to(peer_id, NetMessages.encode_welcome(welcome), true)
	for other: int in peers.slots:
		_session.send_to(peer_id, _joined_bytes(other), true)
		if other != peer_id and other != NetSession.SERVER_PEER_ID:
			_session.send_to(other, _joined_bytes(peer_id), true)
	print("[net] peer %d joined as '%s' (slot %d)" % [peer_id, peers.names[peer_id], slot])
	_session.player_joined.emit(peer_id, slot, peers.names[peer_id])


func _joined_bytes(peer_id: int) -> PackedByteArray:
	var joined: NetMessages.PlayerJoined = NetMessages.PlayerJoined.new()
	joined.peer_id = peer_id
	joined.spawn_slot = peers.slots[peer_id]
	joined.name = peers.names[peer_id]
	return NetMessages.encode_player_joined(joined)


## Removes a peer; if it was a player, everyone is told and it is despawned.
func _forget(peer_id: int) -> void:
	if peers.remove(peer_id):
		print("[net] peer %d left" % peer_id)
		for other: int in remote_players():
			_session.send_to(other, NetMessages.encode_player_left(peer_id), true)
		_session.player_left.emit(peer_id)
