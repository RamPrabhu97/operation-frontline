class_name ServerSimulation
extends Node
## Server side of a network session (SERVER or HOST): spawns and despawns
## players through GameManager/PlayerSpawner on join/leave, gives each remote
## player a NetInputBuffer + NetworkIntentSource, files received intents into
## the buffers, and after all players have simulated (process_physics_priority
## +10) advances the tick and sends each client its snapshot. Every player is
## simulated here with the same Player.simulate as offline.

class Entry:
	var player: Player
	var slot: int
	var player_name: String
	var source: NetworkIntentSource # null for a host's own player

var tick: int = 0

var _session: NetSession
var _game: GameManager
var _config: NetworkConfig
var _entries: Dictionary = {}
var _packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
var _records: Array[NetSnapshotCodec.PlayerRecord] = []
var _own: PlayerSimState = PlayerSimState.new()
var _pitch_min: float
var _pitch_max: float
var _tracing: bool = false
## Report lines for players who already left (test runs).
var _departed: PackedStringArray = []


func setup(session: NetSession, game: GameManager, camera_config: CameraConfig, tracing: bool) -> void:
	_session = session
	_game = game
	_config = session.config
	_tracing = tracing
	_pitch_min = deg_to_rad(camera_config.pitch_min_degrees)
	_pitch_max = deg_to_rad(camera_config.pitch_max_degrees)
	process_physics_priority = 10
	session.player_joined.connect(_on_player_joined)
	session.player_left.connect(_on_player_left)
	session.intent_received.connect(_on_intent)


func player_count() -> int:
	return _entries.size()


func get_player(peer_id: int) -> Player:
	var entry: Entry = _entries.get(peer_id)
	return entry.player if entry != null else null


func _on_player_joined(peer_id: int, slot: int, player_name: String) -> void:
	var entry: Entry = Entry.new()
	var is_local: bool = peer_id == NetSession.SERVER_PEER_ID
	entry.player = _game.spawn_network_player(peer_id, slot, is_local, player_name)
	entry.slot = slot
	entry.player_name = player_name
	if not is_local:
		var buffer: NetInputBuffer = NetInputBuffer.new(_config.input_buffer_ticks,
				_config.input_buffer_max, _config.max_repeat_ticks)
		entry.source = NetworkIntentSource.new(buffer)
		entry.source.tracing = _tracing
		entry.player.add_child(entry.source)
		entry.player.set_intent_source(entry.source)
	_entries[peer_id] = entry
	while _records.size() < _entries.size():
		_records.append(NetSnapshotCodec.PlayerRecord.new())


func _on_player_left(peer_id: int) -> void:
	var entry: Entry = _entries.get(peer_id)
	if entry == null:
		return
	if _tracing:
		_departed.append_array(_report_lines(peer_id, entry))
	_entries.erase(peer_id)
	entry.player.queue_free()


func _on_intent(peer_id: int, bytes: PackedByteArray) -> void:
	var entry: Entry = _entries.get(peer_id)
	if entry == null or entry.source == null:
		return
	if not NetIntentCodec.decode(bytes, _packet, _pitch_min, _pitch_max):
		_session.server.report_invalid(peer_id, "malformed IntentPacket")
		return
	for i: int in range(_packet.count - 1, -1, -1): # oldest first
		if entry.source.buffer.push(_packet.sequence_of(i), _packet.intents[i]) == NetInputBuffer.Push.TOO_FAR:
			_session.server.report_invalid(peer_id, "intent sequence too far ahead")
			return


func _physics_process(_delta: float) -> void:
	tick += 1
	_session.server_tick = tick
	if tick % _config.snapshot_divisor == 0 and not _entries.is_empty():
		_send_snapshots()


func _send_snapshots() -> void:
	var count: int = 0
	for peer_id: int in _entries:
		_fill_record(_records[count], peer_id, (_entries[peer_id] as Entry).player)
		count += 1
	var shared: PackedByteArray = NetSnapshotCodec.encode_records(_records, count)
	for peer_id: int in _entries:
		var entry: Entry = _entries[peer_id]
		if entry.source == null:
			continue
		entry.player.capture_sim_state(_own)
		_session.send_to(peer_id, NetSnapshotCodec.encode(tick, entry.source.buffer.ack, _own, shared), false)


func _fill_record(record: NetSnapshotCodec.PlayerRecord, peer_id: int, player: Player) -> void:
	record.peer_id = peer_id
	record.position = player.global_position
	record.yaw = player.rotation.y
	record.pitch = player.intent.look_pitch
	record.crouched = player.is_crouched()
	record.aiming = player.is_aiming()
	record.on_floor = player.is_on_floor()
	record.locomotion = player.get_locomotion_state()
	record.height = player.get_collision_height()
	record.velocity = player.velocity


## Test runs: per player, its slot, input-buffer outcomes, final position and
## every tick's applied intent (NetworkIntentSource.trace).
func report() -> PackedStringArray:
	var lines: PackedStringArray = _departed.duplicate()
	lines.append("stats %s" % _session.stats.summary())
	for peer_id: int in _entries:
		lines.append_array(_report_lines(peer_id, _entries[peer_id]))
	return lines


func _report_lines(peer_id: int, entry: Entry) -> PackedStringArray:
	if entry.source == null:
		return []
	var p: Vector3 = entry.player.global_position
	var pops: PackedInt32Array = entry.source.pops
	return [
		"player %d slot %d fresh %d repeated %d neutral %d waiting %d final %s %s %s" % [peer_id, entry.slot,
			pops[NetInputBuffer.Pop.FRESH], pops[NetInputBuffer.Pop.REPEATED], pops[NetInputBuffer.Pop.NEUTRAL],
			pops[NetInputBuffer.Pop.WAITING], String.num(p.x, 7), String.num(p.y, 7), String.num(p.z, 7)],
		"intents %d %s" % [peer_id, ",".join(entry.source.trace)],
	]
