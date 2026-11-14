class_name HealthHud
extends Control
## Bottom-left health readout: "ceil(current) / max" and a two-ColorRect bar.
## Updated only on Damageable.health_changed; reads, never changes, health.

@onready var _label: Label = $Value
@onready var _fill: ColorRect = $BarBack/Fill


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	visible = false


func bind(damageable: Damageable) -> void:
	visible = true
	damageable.health_changed.connect(show_health)
	show_health(damageable.health.current, damageable.health.max_health)


func show_health(current: float, maximum: float) -> void:
	_label.text = "%d / %d" % [ceili(current), ceili(maximum)]
	_fill.anchor_right = clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0


func get_text() -> String:
	return _label.text


func get_fill_ratio() -> float:
	return _fill.anchor_right
