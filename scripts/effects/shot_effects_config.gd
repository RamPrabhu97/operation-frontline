class_name ShotEffectsConfig
extends Resource
## Tunables for tracer and impact presentation (client-only, never gameplay).

@export var tracer_pool_size: int = 16
@export var impact_pool_size: int = 16
## Seconds a tracer stays visible.
@export var tracer_duration: float = 0.05
## Cross-section of the tracer box in metres.
@export var tracer_width: float = 0.025
## Seconds an impact marker stays visible (the oldest is reused when the pool is full).
@export var impact_duration: float = 1.5
## Edge length of the square impact marker in metres.
@export var impact_size: float = 0.12
## Offset along the surface normal so the marker does not z-fight the surface.
@export var impact_surface_offset: float = 0.01
