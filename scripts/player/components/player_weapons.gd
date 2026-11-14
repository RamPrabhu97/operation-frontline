class_name PlayerWeapons
extends RefCounted
## Player weapon component. Runs the weapon rules each simulation step, turns
## FIRED events into ShotRequests and resolves them against the world. All
## positions come from the body (never the camera), except the aim ray carried
## in the intent. Presentation listens to the signals only.

signal weapon_event(event: WeaponEvent)
signal shot_resolved(result: ShotResult)

var inventory: WeaponInventory

var _body: CharacterBody3D
var _peer_id: int
var _controller: WeaponController
var _resolver: ShotResolver
var _movement_config: PlayerMovementConfig
var _camera_config: CameraConfig


func _init(body: CharacterBody3D, peer_id: int, definitions: Array[WeaponDefinition],
		movement_config: PlayerMovementConfig, camera_config: CameraConfig) -> void:
	_body = body
	_peer_id = peer_id
	_movement_config = movement_config
	_camera_config = camera_config
	inventory = WeaponInventory.new(definitions)
	_controller = WeaponController.new(inventory)
	_resolver = ShotResolver.new(body.get_rid())


## Builds the component from the player's weapon slots (nulls skipped), warning
## about invalid definitions. Returns null when there are no weapons or no
## camera config (needed for shot validation).
static func create(body: CharacterBody3D, peer_id: int, slots: Array, movement_config: PlayerMovementConfig,
		camera_config: CameraConfig) -> PlayerWeapons:
	var definitions: Array[WeaponDefinition] = []
	for definition: WeaponDefinition in slots:
		if definition != null:
			for problem: String in definition.get_validation_errors():
				push_warning("Player: weapon %s: %s" % [definition.weapon_id, problem])
			definitions.append(definition)
	if definitions.is_empty():
		return null
	if camera_config == null:
		push_error("Player: camera_config is required for shot validation; weapons disabled.")
		return null
	return PlayerWeapons.new(body, peer_id, definitions, movement_config, camera_config)


## One simulation step. collision_height is the current capsule height (crouch-aware).
func step(intent: PlayerIntent, delta: float, collision_height: float) -> void:
	for event: WeaponEvent in _controller.step(intent, delta):
		weapon_event.emit(event)
		if event.type == WeaponEvent.Type.FIRED:
			shot_resolved.emit(resolve(_make_request(intent, event), collision_height))


## The authoritative entry point: what a server calls with a received request.
func resolve(request: ShotRequest, collision_height: float) -> ShotResult:
	var muzzle: Vector3 = muzzle_position(request.weapon_id, collision_height)
	var axis_point: Vector3 = Vector3(_body.global_position.x, muzzle.y, _body.global_position.z)
	var eye: Vector3 = _body.global_position + Vector3.UP * _camera_config.normal_pivot_height
	return _resolver.resolve(request, inventory.find_by_id(request.weapon_id), eye,
			_camera_config.max_aim_origin_distance(), axis_point, muzzle,
			_body.get_world_3d().direct_space_state)


## Muzzle in world space: body transform x definition offset, with the height
## scaled by the current capsule height so it stays inside the crouched silhouette.
func muzzle_position(weapon_id: StringName, collision_height: float) -> Vector3:
	var definition: WeaponDefinition = inventory.find_by_id(weapon_id)
	if definition == null:
		return _body.global_position
	var offset: Vector3 = definition.muzzle_offset
	offset.y *= collision_height / _movement_config.standing_height
	return _body.global_transform * offset


func _make_request(intent: PlayerIntent, event: WeaponEvent) -> ShotRequest:
	var definition: WeaponDefinition = inventory.slots[event.slot]
	var request: ShotRequest = ShotRequest.new()
	request.shooter_peer_id = _peer_id
	request.weapon_id = definition.weapon_id
	request.shot_index = event.shot_index
	request.aim_origin = intent.aim_origin
	request.aim_direction = intent.aim_direction
	request.is_aiming = intent.wants_aim
	var horizontal_speed: float = Vector2(_body.velocity.x, _body.velocity.z).length()
	request.is_moving = horizontal_speed > definition.moving_spread_speed_threshold
	return request
