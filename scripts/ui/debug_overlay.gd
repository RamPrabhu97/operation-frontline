class_name DebugOverlay
extends CanvasLayer
## F3 overlay: FPS, locomotion state, aiming flag, speed, and in network
## sessions the role, peer id, RTT, snapshot rate, bandwidth, prediction
## corrections and dropped packets. Hidden by default and does no per-frame
## work while hidden. Text refreshes a few times per second.

const REFRESH_INTERVAL: float = 0.25

var _player: Player
var _session: NetSession
var _since_refresh: float = 0.0

@onready var _label: Label = $Panel/Label


func _ready() -> void:
	visible = false
	set_process(false)
	set_physics_process(false)


func set_player(player: Player) -> void:
	_player = player


func set_network(session: NetSession) -> void:
	_session = session


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TOGGLE_DEBUG_OVERLAY):
		visible = not visible
		set_process(visible)
		_since_refresh = REFRESH_INTERVAL
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_since_refresh += delta
	if _since_refresh < REFRESH_INTERVAL:
		return
	_since_refresh = 0.0
	if not is_instance_valid(_player):
		_label.text = "FPS: %d\n(no player)" % Engine.get_frames_per_second()
		if _session != null:
			_label.text += _network_text()
		return
	_label.text = "FPS: %d\nState: %s\nAiming: %s\nSpeed: %.2f m/s" % [
		Engine.get_frames_per_second(),
		LocomotionState.display_name(_player.get_locomotion_state()),
		"yes" if _player.is_aiming() else "no",
		_player.get_horizontal_speed(),
	]
	if _session != null:
		_label.text += _network_text()


func _network_text() -> String:
	var stats: NetStats = _session.stats
	return "\n%s (peer %d)\nRTT: %.0f ms  Snapshots: %.0f/s\nIn: %.1f KB/s  Out: %.1f KB/s\nCorrections: %d  Invalid: %d  Limited: %d" % [
		NetRole.display_name(_session.role), _session.local_peer_id, stats.rtt_ms, stats.snapshots_per_second,
		stats.bytes_in_per_second / 1024.0, stats.bytes_out_per_second / 1024.0, stats.corrections,
		stats.invalid_packets, stats.rate_limited_packets]
