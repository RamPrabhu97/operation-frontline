extends "res://tests/scene_test_case.gd"
## Phase 3.1 task 1: inputs held across death and respawn. After respawn no held
## action acts until it is released and pressed again: fire, jump, reload, weapon
## switch and crouch (hold, and the local toggle state). Movement and run keep
## applying. Each group is held through a death in two styles: pressed once while
## dead (edges, like the local keyboard) and re-sent every tick (a source that
## repeats held actions). Groups are chosen so no action masks another (a switch
## blocks fire and reload; crouch blocks jump).

const GRACE_TICKS: int = 10
const GROUPS: Array[Array] = [["fire", "jump"], ["reload", "crouch"], ["switch"]]

var _source: Object
var _counts: Dictionary = {}


func run(tree: SceneTree) -> void:
	var quick: HealthConfig = (load("res://resources/configuration/health_config.tres") as HealthConfig).duplicate()
	quick.respawn_delay = 0.2
	await start(tree, quick)
	_source = player.get_children().filter(func(n: Node) -> bool: return n.get("keep_edges") != null)[0]
	player.weapon_event.connect(func(e: WeaponEvent) -> void: _bump(WeaponEvent.Type.keys()[e.type]))
	player.jumped.connect(func() -> void: _bump("JUMP"))
	player.respawned.connect(_on_respawned)
	for held_stream: bool in [false, true]:
		for group: Array in GROUPS:
			await _scenario(held_stream, group)
	await finish()
	_test_local_source_reset()


func _bump(key: String) -> void:
	_counts[key] = int(_counts.get(key, 0)) + 1


func _count(key: String) -> int:
	return int(_counts.get(key, 0))


## Counting starts at respawn, so the first live tick is included. The magazine
## is made non-full so a reload would be allowed.
func _on_respawned() -> void:
	_counts.clear()
	player.get_weapon_inventory().ammo_in_magazine[0] = 20


## Sets (or clears) the intent fields for the given actions.
func _hold(actions: Array, on: bool) -> void:
	for action: String in actions:
		match action:
			"fire": next.wants_fire = on
			"jump": next.wants_jump = on
			"reload": next.wants_reload = on
			"switch": next.requested_weapon_slot = 1 if on else -1
			"crouch": next.wants_crouch = on


func _acted(action: String) -> bool:
	match action:
		"fire": return _count("FIRED") > 0
		"jump": return _count("JUMP") > 0
		"reload": return _count("RELOAD_STARTED") > 0
		"switch": return _count("SWITCH_STARTED") > 0
		"crouch": return player.is_crouched()
	return false


func _scenario(held_stream: bool, actions: Array) -> void:
	var label: String = "%s (%s)" % ["+".join(actions), "re-sent every tick" if held_stream else "pressed while dead"]
	_source.set("keep_edges", held_stream)
	await place(Vector3(0, 0.02, 0), 0.0)
	# Held (non-edge) actions and movement are held from before death.
	next.wants_fire = actions.has("fire")
	next.wants_crouch = actions.has("crouch")
	next.wants_run = true
	next.move = Vector2(0, -1)
	await ticks(2)
	main.damage_system.apply_flat(player.get_damageable(), 1000.0, DamageSystem.ENVIRONMENT_ID, DamageSystem.ENVIRONMENT_NAME)
	check(not player.is_alive(), "%s: eliminated" % label)
	await ticks(2)
	_hold(actions, true) # edges pressed while dead (and kept if re-sent)
	await ticks(6 + GRACE_TICKS) # respawn after 0.2 s, then the first live ticks
	check(player.is_alive(), "%s: respawned" % label)
	for action: String in actions:
		check(not _acted(action), "%s: held %s does not act after respawn" % [label, action])
	check(player.get_horizontal_speed() > 1.0, "%s: held movement and run still apply (speed %.2f)" % [label, player.get_horizontal_speed()])

	# Release for one tick, then press again: each action works.
	_hold(actions, false)
	next.move = Vector2.ZERO
	next.wants_run = false
	await ticks(1)
	_hold(actions, true)
	await ticks(2)
	_hold(actions, false)
	for action: String in actions:
		check(_acted(action), "%s: a new %s press acts" % [label, action])
	# Back to a neutral, grounded, rifle-equipped state for the next scenario.
	next.requested_weapon_slot = 0
	await ticks(1)
	next.requested_weapon_slot = -1
	await ticks(30)


## The local source keeps its own crouch-toggle and fire latch: respawn resets them.
func _test_local_source_reset() -> void:
	var source: LocalInputSource = LocalInputSource.new()
	var cfg: PlayerMovementConfig = (load("res://resources/configuration/player_movement_config.tres") as PlayerMovementConfig).duplicate()
	cfg.crouch_is_toggle = true
	source.movement_config = cfg
	var intent: PlayerIntent = PlayerIntent.new()
	source.set("_crouch_toggled", true)
	source.fill_intent(intent)
	check(intent.wants_crouch, "toggle crouch on before death keeps crouching (setup)")
	source.reset_held_state()
	source.fill_intent(intent)
	check(not intent.wants_crouch, "respawn clears the local crouch toggle")
	check(source.get("_fire_blocked") == true, "respawn blocks local fire until the button is released")
	source.free()
