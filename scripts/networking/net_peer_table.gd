class_name NetPeerTable
extends RefCounted
## Server-side peer bookkeeping (pure): connections awaiting their Hello,
## welcomed players with their spawn slot and name, and per-peer abuse limits
## (packets per second and invalid packets turn into strikes; enough strikes
## mean a kick). Times are session seconds.

## Per-peer limits.
class Limits:
	var window_start: float = 0.0
	var packets: int = 0
	var flagged: bool = false
	var strikes: int = 0
	var last_log: float = -10.0

## peer id -> connect time, for connections that have not sent a valid Hello.
var pending: Dictionary = {}
## peer id -> spawn slot, for welcomed players (a host's own player included).
var slots: Dictionary = {}
var names: Dictionary = {}
var _limits: Dictionary = {}
var _max_players: int


func _init(max_players: int) -> void:
	_max_players = max_players


func on_connected(peer_id: int, now: float) -> void:
	pending[peer_id] = now
	_limits[peer_id] = Limits.new()


func is_full() -> bool:
	return slots.size() >= _max_players


## Moves a pending peer to the players with the lowest free slot; returns it.
func admit(peer_id: int, player_name: String) -> int:
	pending.erase(peer_id)
	var slot: int = 0
	while slots.values().has(slot):
		slot += 1
	slots[peer_id] = slot
	names[peer_id] = player_name if not player_name.is_empty() else "Player %d" % (slot + 1)
	return slot


## Forgets a peer entirely; returns true when it was a welcomed player.
func remove(peer_id: int) -> bool:
	pending.erase(peer_id)
	_limits.erase(peer_id)
	names.erase(peer_id)
	return slots.erase(peer_id)


## Counts one received packet; false when over the per-second limit (dropped).
## Each second spent over the limit is one strike.
func allow_packet(peer_id: int, now: float, max_per_second: int) -> bool:
	var limits: Limits = _limits.get(peer_id)
	if limits == null:
		return false
	if now - limits.window_start >= 1.0:
		limits.window_start = now
		limits.packets = 0
		limits.flagged = false
	limits.packets += 1
	if limits.packets <= max_per_second:
		return true
	if not limits.flagged:
		limits.flagged = true
		limits.strikes += 1
	return false


## One invalid packet is one strike.
func add_strike(peer_id: int) -> void:
	var limits: Limits = _limits.get(peer_id)
	if limits != null:
		limits.strikes += 1


func strikes(peer_id: int) -> int:
	var limits: Limits = _limits.get(peer_id)
	return limits.strikes if limits != null else 0


## Rate-limited logging: true at most once per second per peer.
func may_log(peer_id: int, now: float) -> bool:
	var limits: Limits = _limits.get(peer_id)
	if limits == null or now - limits.last_log < 1.0:
		return false
	limits.last_log = now
	return true


## Pending peers whose handshake took longer than `timeout`.
func expired_pending(now: float, timeout: float) -> Array[int]:
	var expired: Array[int] = []
	for peer_id: int in pending:
		if now - float(pending[peer_id]) > timeout:
			expired.append(peer_id)
	return expired
