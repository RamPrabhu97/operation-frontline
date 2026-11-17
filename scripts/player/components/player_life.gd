class_name PlayerLife
extends RefCounted
## Life glue for one player: sets up its Damageable (id = peer_id), makes the
## body non-hittable while dead (collision_layer cleared; the mask stays so it
## still rests on the world) and restores layer and health on respawn. Health
## itself only changes inside Damageable.

var damageable: Damageable

var _body: CollisionObject3D
var _alive_layer: int


func _init(body: CollisionObject3D, health: Damageable, peer_id: int, height_provider: Callable,
		config: HealthConfig) -> void:
	_body = body
	_alive_layer = body.collision_layer
	damageable = health
	damageable.entity_id = peer_id
	damageable.display_name = "Player %d" % peer_id
	damageable.setup(body, height_provider, config)
	damageable.eliminated.connect(_on_eliminated)


## Builds the component, or returns null (with an error) when there is no health
## config: the player then cannot take damage.
static func create(body: CollisionObject3D, health: Damageable, peer_id: int, height_provider: Callable,
		config: HealthConfig) -> PlayerLife:
	if config == null:
		push_error("Player: health_config is not assigned; player cannot take damage.")
		return null
	return PlayerLife.new(body, health, peer_id, height_provider, config)


func is_alive() -> bool:
	return damageable.is_alive()


## Respawn: hittable again at full health.
func restore() -> void:
	_body.collision_layer = _alive_layer
	damageable.restore()


func _on_eliminated(_event: DamageEvent) -> void:
	_body.collision_layer = 0
