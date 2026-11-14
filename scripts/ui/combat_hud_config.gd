class_name CombatHudConfig
extends Resource
## Presentation tunables for combat feedback (never gameplay).
## Instance: resources/configuration/combat_hud_config.tres.

## Damage flash: full-screen red whose alpha decays to 0 over flash_duration.
@export var flash_duration: float = 0.3
@export_range(0.0, 1.0) var flash_max_alpha: float = 0.4
## Hit marker at the crosshair.
@export var hit_marker_duration: float = 0.15
@export var hit_color: Color = Color(1, 1, 1, 1)
@export var head_hit_color: Color = Color(1, 0.25, 0.2, 1)
@export var elimination_color: Color = Color(1, 0.85, 0.1, 1)
## "TARGET DOWN" message after the local player eliminates something.
@export var target_down_duration: float = 1.5
## Kill feed (top-right).
@export var kill_feed_max_entries: int = 5
@export var kill_feed_lifetime: float = 5.0
