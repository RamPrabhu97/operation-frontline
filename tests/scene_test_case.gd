extends "res://tests/test_case.gd"
## Base for tests that drive the real main scene: loads main.tscn (mouse not
## captured), swaps the local player's input for a scripted source, records
## shots and every DamageSystem event, and offers aiming/placement helpers.
## Time advances only by physics ticks.

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")

var tree_ref: SceneTree
var main: GameManager
var player: Player
var next: PlayerIntent
var last_shot: ShotResult
var fired: int = 0
var damage_events: Array[DamageEvent] = []
var eliminations: Array[DamageEvent] = []


## health_override replaces the session HealthConfig (e.g. a short respawn delay).
func start(tree: SceneTree, health_override: HealthConfig = null) -> void:
	tree_ref = tree
	damage_events.clear()
	eliminations.clear()
	main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	if health_override != null:
		main.health_config = health_override
	tree.root.add_child(main)
	await ticks(1)
	player = main.local_player
	var source: IntentSource = ScriptedIntentSource.new()
	player.add_child(source)
	player.set_intent_source(source)
	next = source.get("next")
	player.shot_resolved.connect(func(result: ShotResult) -> void: last_shot = result)
	player.weapon_event.connect(func(event: WeaponEvent) -> void:
		if event.type == WeaponEvent.Type.FIRED:
			fired += 1)
	main.damage_system.damage_applied.connect(func(event: DamageEvent) -> void: damage_events.append(event))
	main.damage_system.entity_eliminated.connect(func(event: DamageEvent) -> void: eliminations.append(event))
	await ticks(5)


func finish() -> void:
	main.queue_free()
	await ticks(1)


func ticks(count: int) -> void:
	for _i: int in count:
		await tree_ref.physics_frame


## Teleports the player (standing still) and lets it settle.
func place(position: Vector3, yaw: float) -> void:
	next.move = Vector2.ZERO
	next.look_yaw = yaw
	player.velocity = Vector3.ZERO
	player.global_position = position
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	await ticks(5)


func eye() -> Vector3:
	return player.global_position + Vector3.UP * 1.6


## A camera-like origin: behind and right of the eye along the aim direction.
func camera_origin(direction: Vector3) -> Vector3:
	var right: Vector3 = direction.cross(Vector3.UP).normalized() if absf(direction.y) < 0.99 else Vector3.RIGHT
	return eye() - direction * 3.5 + right * 0.6


## Fires one shot from a camera-like origin at a world point; returns the result.
func shoot_at(point: Vector3, aiming: bool = true) -> ShotResult:
	var origin: Vector3 = camera_origin((point - eye()).normalized())
	return await shoot_from(origin, (point - origin).normalized(), aiming)


func shoot_from(origin: Vector3, direction: Vector3, aiming: bool = true) -> ShotResult:
	next.aim_origin = origin
	next.aim_direction = direction
	next.wants_aim = aiming
	next.look_yaw = MovementMath.yaw_for_direction(Vector3(direction.x, 0, direction.z)) \
			if absf(direction.x) + absf(direction.z) > 0.001 else player.rotation.y
	await ticks(8 if aiming else 1) # let the body turn to the camera yaw while aiming
	last_shot = null
	next.wants_fire = true
	await ticks(1)
	next.wants_fire = false
	await ticks(7) # past the pistol's 6-tick cooldown, so back-to-back shots never drop
	next.wants_aim = false
	if last_shot == null:
		check(false, "expected a shot to resolve")
		return ShotResult.new()
	return last_shot


## Damage events for one victim since index `from`.
func events_for(victim_id: int, from: int = 0) -> Array[DamageEvent]:
	var found: Array[DamageEvent] = []
	for i: int in range(from, damage_events.size()):
		if damage_events[i].victim_id == victim_id:
			found.append(damage_events[i])
	return found
