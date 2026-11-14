extends "res://tests/test_case.gd"
## Checkpoint 2C: input wiring (recapture click, aim ray), and the presentation
## layer in the real main scene: ShotEffects pools, WeaponVisual, AmmoHud.
## Fires the rifle and pistol, reloads and switches with scripted intents and
## checks the HUD always matches the simulation and the pools never grow.

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
const DT: float = 1.0 / 30.0

var _tree: SceneTree
var _main: GameManager
var _player: Player
var _rig: CameraRig
var _next: PlayerIntent
var _inventory: WeaponInventory
var _hud: AmmoHud
var _effects: ShotEffects
var _visual: WeaponVisual
var _shots: int = 0
## Most tracers visible at once (sampled every tick).
var _max_tracers: int = 0


func run(tree: SceneTree) -> void:
	_test_resolve_fire()
	_tree = tree
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(_main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(_main)
	await _ticks(2)
	_player = _main.local_player
	_rig = _player.get_node("LocalControl/CameraRig") as CameraRig
	_inventory = _player.get_weapon_inventory()
	_hud = _main.get_node("HUD/AmmoHud") as AmmoHud
	_effects = _main.get_node("World/ShotEffects") as ShotEffects
	_visual = _player.get_node("Visual/WeaponVisual") as WeaponVisual
	# Effect lifetimes are driven explicitly, one fixed step per physics tick (see _ticks).
	_effects.process_mode = Node.PROCESS_MODE_DISABLED
	_player.weapon_event.connect(func(event: WeaponEvent) -> void:
		if event.type == WeaponEvent.Type.FIRED:
			_shots += 1)

	_test_local_input_source()
	var source: IntentSource = ScriptedIntentSource.new()
	_player.add_child(source)
	_player.set_intent_source(source)
	_next = source.get("next")

	await _test_rifle_and_pools()
	await _test_reload()
	await _test_switch_and_pistol()
	await _test_effects_expire()
	_main.queue_free()
	await _ticks(1)


func _test_resolve_fire() -> void:
	# [held, captured] per tick -> wants_fire, starting blocked like a fresh source.
	var ticks: Array = [
		[false, false],  # released, idle
		[true, false],   # click while released (this is the recapture click)
		[true, true],    # captured now, button still held -> must not fire
		[true, true],
		[false, true],   # let go -> unblocked
		[true, true],    # fresh press while captured -> fires
		[true, false],   # Escape while holding -> stops
		[true, true],    # recaptured while still holding -> blocked
	]
	var expected: Array = [false, false, false, false, false, true, false, false]
	var blocked: bool = true
	var got: Array = []
	for tick: Array in ticks:
		var r: Vector2i = LocalInputSource.resolve_fire(tick[0], tick[1], blocked)
		got.append(r.x == 1)
		blocked = r.y == 1
	check(got == expected, "resolve_fire: recapture click and held-through presses never fire (got %s)" % [got])


func _test_local_input_source() -> void:
	var source: LocalInputSource = _player.get_node("LocalControl/LocalInputSource") as LocalInputSource
	var intent: PlayerIntent = PlayerIntent.new()
	Input.action_press(InputActions.FIRE)
	source.fill_intent(intent)
	Input.action_release(InputActions.FIRE)
	check(not intent.wants_fire, "fire held while the mouse is released does not set wants_fire")
	var camera: Camera3D = _rig.get_camera()
	check(intent.aim_origin.is_equal_approx(camera.global_position), "aim_origin is the camera position")
	check(intent.aim_direction.is_equal_approx(-camera.global_basis.z.normalized())
			and intent.aim_direction.is_normalized(), "aim_direction is the camera forward (crosshair), normalised")
	var look: Vector3 = Basis.from_euler(Vector3(intent.look_pitch, intent.look_yaw, 0.0)) * Vector3.FORWARD
	check(intent.aim_direction.dot(look) > 0.999, "aim ray follows the look angles")
	check(intent.requested_weapon_slot == -1 and not intent.wants_reload, "no reload/switch without input")


func _test_rifle_and_pools() -> void:
	check(_hud.visible and _hud.get_weapon_text() == "Rifle" and _hud.get_ammo_text() == "30 / 90",
			"HUD starts at Rifle 30 / 90 (got %s %s)" % [_hud.get_weapon_text(), _hud.get_ammo_text()])
	check(_visual.visible and is_equal_approx((_visual.mesh as BoxMesh).size.z, 0.7), "rifle placeholder mesh shown")
	check(not _effects.is_processing(), "effects idle before any shot")
	var children: int = _effects.get_child_count()
	_next.wants_fire = true
	await _ticks(10)
	check(_shots == 4, "rifle fires every 3 ticks while held (4 shots in 10 ticks, got %d)" % _shots)
	check(_effects.get_tracers()[3].visible and _effects.is_processing(), "tracer of the latest (4th) shot visible")
	_check_hud_matches("after 4 rifle shots")
	check(_inventory.ammo_in_magazine[0] == 26, "magazine 26 after 4 shots")
	check(_count_visible(_effects.get_impacts()) == 4, "one impact per hit (4)")
	await _ticks(20)
	# Measure steady firing only (ticks 30-75): the magazine empties at tick 87 and
	# the auto-reload's one-time HUD/event objects would land inside the window.
	var objects_before: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	await _ticks(45)
	var objects_after: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	await _ticks(15)
	_next.wants_fire = false
	await _ticks(1)
	check(_shots == 30 and _inventory.ammo_in_magazine[0] == 0, "magazine emptied by sustained fire (30 shots, got %d)" % _shots)
	_check_hud_matches("empty magazine")
	check(_effects.get_child_count() == children and _effects.get_tracers().size() == 16
			and _effects.get_impacts().size() == 16, "pools stay at 16 + 16 after 30 shots (recycled)")
	check(_count_visible(_effects.get_impacts()) <= 16, "visible impacts bounded by the pool")
	# Oldest-first reuse with equal lifetimes: if fewer than pool-size tracers are ever
	# visible at once, a still-visible tracer is never reused.
	check(_max_tracers >= 1 and _max_tracers <= 2,
			"at 600 RPM with %.2f s tracers, at most 2 alive at once (got %d of 16)" % [
			_effects.config.tracer_duration, _max_tracers])
	check(objects_after <= objects_before,
			"no object growth under sustained fire (%d -> %d)" % [objects_before, objects_after])


func _test_reload() -> void:
	_next.wants_reload = true
	await _ticks(1)
	check(_hud.is_reloading_shown(), "RELOADING shown during reload")
	_check_hud_matches("reload in progress (ammo moves only on completion)")
	await _ticks(61)
	check(not _hud.is_reloading_shown(), "RELOADING hidden after reload")
	check(_hud.get_ammo_text() == "30 / 60", "HUD 30 / 60 after reload (got %s)" % _hud.get_ammo_text())
	_check_hud_matches("after reload")


func _test_switch_and_pistol() -> void:
	_next.requested_weapon_slot = 1
	await _ticks(1)
	check(not _visual.visible, "weapon visual hidden while switching")
	check(_hud.get_weapon_text() == "Pistol" and _hud.get_ammo_text() == "12 / 48", "HUD shows the incoming pistol")
	await _ticks(13)
	check(_visual.visible and is_equal_approx((_visual.mesh as BoxMesh).size.z, 0.3), "pistol placeholder shown after switch")
	var before: int = _shots
	_next.wants_fire = true
	await _ticks(10)
	check(_shots == before + 1, "pistol (semi) fires once while held")
	for i: int in 3:
		_next.wants_fire = false
		await _ticks(3)
		_next.wants_fire = true
		await _ticks(3)
	_next.wants_fire = false
	check(_shots == before + 4 and _hud.get_ammo_text() == "8 / 48",
			"4 pistol presses -> HUD 8 / 48 (got %s)" % _hud.get_ammo_text())
	_check_hud_matches("pistol")
	_next.requested_weapon_slot = 0
	await _ticks(16)
	check(_hud.get_weapon_text() == "Rifle" and _hud.get_ammo_text() == "30 / 60", "rifle ammo persisted across switches")


func _test_effects_expire() -> void:
	await _ticks(4)
	check(_count_visible(_effects.get_tracers()) == 0, "tracers hidden once their lifetime has passed")
	await _ticks(50)
	check(_count_visible(_effects.get_impacts()) == 0 and not _effects.is_processing(),
			"impacts expire and the pool stops processing when idle")


func _check_hud_matches(label: String) -> void:
	var slot: int = _inventory.current_slot
	var expected: String = "%d / %d" % [_inventory.ammo_in_magazine[slot], _inventory.ammo_reserve[slot]]
	check(_hud.get_ammo_text() == expected, "HUD matches simulation: %s (%s vs %s)" % [label, _hud.get_ammo_text(), expected])


func _count_visible(pool: Array[MeshInstance3D]) -> int:
	var count: int = 0
	for instance: MeshInstance3D in pool:
		if instance.visible:
			count += 1
	return count


## Advances physics ticks, aiming each tick from the real camera at the ground a
## few metres ahead so every shot produces an impact. Effects age by exactly one
## physics step per tick (their own processing is disabled), so no check depends
## on wall-clock frame times. physics_frame fires before nodes run their physics,
## so a shot fired on tick k has been aged once when the test resumes on tick k+1.
func _ticks(count: int) -> void:
	for i: int in count:
		if _rig != null:
			var ahead: Vector3 = _player.global_position - _player.global_basis.z * 4.0
			_next.aim_origin = _rig.get_aim_origin()
			_next.aim_direction = (ahead - _next.aim_origin).normalized()
		await _tree.physics_frame
		if _effects != null:
			_effects.advance(DT)
			_max_tracers = maxi(_max_tracers, _count_visible(_effects.get_tracers()))

