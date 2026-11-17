extends "res://tests/scene_test_case.gd"
## Basic kill feed (Phase 3 addendum C) in the real main scene. Real
## eliminations: by the player's shots, again after a dummy respawn cycle
## (headshot), and by the damage-volume FIXTURE. Then the 5-entry cap, expiry
## through advance(), and a flat object count over 30 events.

var _feed: KillFeed
var _cfg: CombatHudConfig


func run(tree: SceneTree) -> void:
	await start(tree)
	var hud: Hud = main.get_node("HUD") as Hud
	hud.process_mode = Node.PROCESS_MODE_DISABLED # feed time advances only via advance()
	_feed = hud.get_node("KillFeed") as KillFeed
	_cfg = hud.config
	check(_feed.get_lines().is_empty() and _feed.get_child_count() == _cfg.kill_feed_max_entries,
			"feed starts empty with %d pre-created labels" % _cfg.kill_feed_max_entries)
	await _test_real_eliminations()
	_test_cap_and_expiry()
	_test_objects_flat()
	await finish()


func _test_real_eliminations() -> void:
	var lane: Node3D = main.level.get_node("ShootingLane")
	var start_marker: Marker3D = lane.get_node("LaneStart")
	await place(start_marker.global_position, start_marker.rotation.y)
	var dummy: TrainingDummy = lane.get_node("Dummy25")
	for i: int in 4:
		await shoot_at(dummy.global_position + Vector3(0, 1.0, 0))
	check(_last_line() == "You [rifle] Dummy 2", "player elimination line (got '%s')" % _last_line())

	await ticks(90) # dummy respawn cycle
	check(dummy.get_damageable().is_alive(), "Dummy 2 respawned")
	for i: int in 2:
		await shoot_at(dummy.global_position + Vector3(0, 1.62, 0))
	check(_last_line() == "You [rifle] Dummy 2 (HS)" and _feed.get_lines().size() == 2,
			"after its respawn, a headshot elimination adds a marked line (got %s)" % [_feed.get_lines()])

	var volume: Node3D = main.level.get_node("DamageVolume")
	await place(volume.global_position + Vector3(0, 0.02, 0), 0.0)
	await ticks(80)
	check(_last_line() == "Environment eliminated You", "damage-volume elimination line: no weapon brackets (got '%s')" % _last_line())
	check(_visible_label_texts() == _feed.get_lines(), "visible labels show exactly the feed lines, oldest first")


func _test_cap_and_expiry() -> void:
	_feed.advance(_cfg.kill_feed_lifetime + 1.0)
	check(_feed.get_lines().is_empty() and _visible_label_texts().is_empty(), "all entries expire after their lifetime")
	for i: int in 7:
		_feed.add_event(_event(i))
	var lines: PackedStringArray = _feed.get_lines()
	check(lines.size() == 5 and lines[0] == "Dummy 2 [rifle] Dummy 9" and lines[4] == "Dummy 6 [rifle] Dummy 9",
			"7 events keep only the newest 5, newest at the bottom (got %s)" % [lines])
	_feed.advance(_cfg.kill_feed_lifetime - 0.1)
	check(_feed.get_lines().size() == 5, "entries still shown just before their lifetime ends")
	_feed.add_event(_event(7))
	_feed.advance(0.2)
	check(_feed.get_lines().size() == 1 and _feed.get_lines()[0] == "Dummy 7 [rifle] Dummy 9",
			"older entries expire at their own time; the newer one stays")
	_feed.advance(_cfg.kill_feed_lifetime)


func _test_objects_flat() -> void:
	var counts: Array[int] = []
	for i: int in 30:
		_feed.add_event(_event(i))
		if i == 4 or i == 29:
			counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	check(counts[1] <= counts[0], "object count flat over 30 feed events (%s)" % [counts])
	check(_feed.get_child_count() == _cfg.kill_feed_max_entries, "no labels created per event")
	_feed.advance(_cfg.kill_feed_lifetime + 1.0)


func _event(attacker: int) -> DamageEvent:
	var event: DamageEvent = DamageEvent.new()
	event.attacker_id = -100 - attacker
	event.attacker_name = "Dummy %d" % attacker
	event.victim_id = -200
	event.victim_name = "Dummy 9"
	event.weapon_id = &"rifle"
	event.zone = HitZone.Zone.BODY
	event.eliminated = true
	return event


func _last_line() -> String:
	var lines: PackedStringArray = _feed.get_lines()
	return lines[lines.size() - 1] if not lines.is_empty() else ""


func _visible_label_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for child: Node in _feed.get_children():
		var label: Label = child as Label
		if label.visible:
			texts.append(label.text)
	return texts
