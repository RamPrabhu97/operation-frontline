class_name NetworkConfig
extends Resource
## Networking tunables (Phase 4). Instance: resources/configuration/network_config.tres.
## Timing decisions are documented in docs/PROJECT_ARCHITECTURE.md §13.3.

@export_group("Session")
@export var default_port: int = 7777
## Players including a host's own player. A full server rejects with a reason.
@export var max_players: int = 20
## Bumped whenever a message layout changes; mismatches are rejected.
@export var protocol_version: int = 1
## Unwelcomed connections are dropped after this many seconds.
@export var handshake_timeout: float = 5.0
## A client with no packet from the server for this long returns to the menu.
@export var server_timeout: float = 5.0
@export var ping_interval: float = 0.5

@export_group("Ticks")
## Must equal physics/common/physics_ticks_per_second (checked by a test).
@export var tick_rate: int = 30
## Snapshots go out every snapshot_divisor ticks (1 = 30 Hz, 2 = 15 Hz).
@export_range(1, 6) var snapshot_divisor: int = 1
## Intents per IntentPacket (the newest N), so a lost packet is covered.
@export_range(1, 8) var intent_redundancy: int = 4

@export_group("Server input buffer")
## Intents buffered before a peer's simulation starts (jitter absorption).
@export var input_buffer_ticks: int = 2
## More buffered than this: the oldest are dropped (bounds the added latency).
@export var input_buffer_max: int = 8
## Missing intent: the last one is repeated at most this many ticks, then neutral.
@export var max_repeat_ticks: int = 3


## The longest gap (ms) between a clients intents that the server absorbs
## without starving: the buffered ticks plus the repeated ones. A process that
## stalls longer than this (NetStats.stalls) causes neutral ticks and corrections.
func absorbable_gap_ms() -> float:
	return (input_buffer_ticks + max_repeat_ticks) * 1000.0 / tick_rate

@export_group("Client")
## Remote players are drawn this many ticks behind the snapshot timeline.
@export var interpolation_delay_ticks: float = 3.0
@export var max_extrapolation_ticks: float = 3.0
## Prediction error (m) above which the client restores and replays.
@export var correction_epsilon: float = 0.001
## Visual correction (m) above which the client snaps instead of smoothing.
@export var snap_threshold: float = 1.0
## Exponential decay rate (1/s) of the smoothed visual correction.
@export var smoothing_rate: float = 15.0
## Unacknowledged intents kept for replay (2 s at 30 Hz).
@export var prediction_buffer: int = 64

@export_group("Limits")
@export var max_packet_bytes: int = 1200
## Packets per second per peer above which the excess is dropped.
@export var max_packets_per_second: int = 90
## Seconds over the packet-rate limit (or with invalid packets) before a kick.
@export var abuse_strikes_to_kick: int = 5
@export var max_name_bytes: int = 16

@export_group("Timed test runs")
## Seconds skipped by NetPerfSampler (level load, joins) before sampling.
@export var perf_warmup_seconds: float = 3.0


## Returns human-readable problems; empty when the config is usable.
func get_validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if default_port < 1024 or default_port > 65535:
		errors.append("default_port must be 1024..65535")
	if max_players < 2 or max_players > 64:
		errors.append("max_players must be 2..64")
	if tick_rate != int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")):
		errors.append("tick_rate must equal the physics tick rate")
	if input_buffer_ticks < 1 or input_buffer_max <= input_buffer_ticks or max_repeat_ticks < 0:
		errors.append("input buffer: 1 <= input_buffer_ticks < input_buffer_max, max_repeat_ticks >= 0")
	if correction_epsilon <= 0.0 or snap_threshold <= correction_epsilon:
		errors.append("prediction thresholds: 0 < correction_epsilon < snap_threshold")
	if prediction_buffer < 8 or max_packet_bytes < 700 or max_packets_per_second < tick_rate * 2:
		errors.append("limits too small (prediction_buffer >= 8, max_packet_bytes >= 700, packets/s >= 2x tick rate)")
	return errors
