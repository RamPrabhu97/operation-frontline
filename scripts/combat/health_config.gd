class_name HealthConfig
extends Resource
## Health, hit-zone and respawn tunables. Instance: resources/configuration/health_config.tres.

@export var max_health: float = 100.0
## Simulation seconds between elimination and respawn.
@export var respawn_delay: float = 3.0

@export_group("Hit zones")
## Zone boundaries as fractions of the CURRENT capsule height, measured from the feet:
## legs below legs_top, body from legs_top up to body_top, head from body_top up.
@export_range(0.0, 1.0) var legs_top: float = 0.35
@export_range(0.0, 1.0) var body_top: float = 0.8
@export var head_multiplier: float = 2.0
@export var body_multiplier: float = 1.0
@export var legs_multiplier: float = 0.75

@export_group("Hazards")
## Flat damage a DamageVolume applies every hazard_interval to each body inside it.
@export var hazard_damage: float = 20.0
@export var hazard_interval: float = 0.5


## Returns human-readable problems; empty when the config is usable.
func get_validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if max_health <= 0.0 or respawn_delay <= 0.0:
		errors.append("max_health and respawn_delay must be positive")
	if not (legs_top > 0.0 and legs_top < body_top and body_top < 1.0):
		errors.append("zone boundaries must satisfy 0 < legs_top < body_top < 1")
	if head_multiplier <= 0.0 or body_multiplier <= 0.0 or legs_multiplier <= 0.0:
		errors.append("zone multipliers must be positive")
	if hazard_damage <= 0.0 or hazard_interval <= 0.0:
		errors.append("hazard_damage and hazard_interval must be positive")
	return errors
