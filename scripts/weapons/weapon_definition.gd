class_name WeaponDefinition
extends Resource
## Static data for one weapon. Instances live in resources/weapons/*.tres.
## Distances in metres, times in seconds, angles in degrees (cone half-angle).

enum FireMode { SEMI, AUTO }

## Highest supported fire rate: one shot per 30 Hz simulation step.
const MAX_SUPPORTED_RPM: float = 1800.0

@export var weapon_id: StringName = &""
@export var display_name: String = ""
@export var fire_mode: FireMode = FireMode.SEMI
@export var rounds_per_minute: float = 300.0
@export var magazine_size: int = 12
@export var reserve_ammo_start: int = 48
@export var reload_time: float = 1.4
@export var switch_time: float = 0.4
@export var max_range: float = 60.0
## A dry-fire press on an empty magazine also starts a reload (only if reserve > 0).
@export var auto_reload_on_dry_fire: bool = true

@export_group("Spread")
@export var base_spread_degrees: float = 1.0
@export var aim_spread_degrees: float = 0.3
@export var moving_spread_bonus_degrees: float = 0.75
## Horizontal speed (m/s) above which the moving bonus applies.
@export var moving_spread_speed_threshold: float = 0.5

@export_group("Hooks and presentation")
## Base damage per hit, carried in ShotResult and applied (x zone multiplier) by DamageSystem.
@export var damage_per_shot: float = 20.0
## Muzzle position in the player body's local space (standing height; feet at 0).
@export var muzzle_offset: Vector3 = Vector3(0.25, 1.4, -0.45)
## Length of the placeholder box mesh (presentation only).
@export var visual_length: float = 0.3
## Width and height of the placeholder box mesh (presentation only).
@export var visual_width: float = 0.08
## Extra placement of the placeholder box relative to its muzzle-aligned spot, in
## body space (presentation only: never used for the muzzle or any ray).
@export var visual_offset: Vector3 = Vector3.ZERO
## Rotation of the placeholder box in degrees (presentation only).
@export var visual_rotation_degrees: Vector3 = Vector3.ZERO


func shot_interval() -> float:
	return 60.0 / rounds_per_minute


## Returns human-readable problems; empty when the definition is usable.
func get_validation_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if weapon_id == &"":
		errors.append("weapon_id is empty")
	if rounds_per_minute <= 0.0 or rounds_per_minute > MAX_SUPPORTED_RPM:
		errors.append("rounds_per_minute must be in (0, %d] (one shot per step max)" % MAX_SUPPORTED_RPM)
	if magazine_size <= 0 or reserve_ammo_start < 0:
		errors.append("magazine_size must be > 0 and reserve_ammo_start >= 0")
	if reload_time <= 0.0 or switch_time <= 0.0 or max_range <= 0.0:
		errors.append("reload_time, switch_time and max_range must be positive")
	if aim_spread_degrees < 0.0 or aim_spread_degrees > base_spread_degrees or moving_spread_bonus_degrees < 0.0:
		errors.append("spread must satisfy 0 <= aim <= base and moving bonus >= 0")
	return errors
