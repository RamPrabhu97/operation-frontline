class_name KillFeed
extends VBoxContainer
## Basic kill feed (top-right): one line per elimination, newest at the bottom,
## at most kill_feed_max_entries lines, each removed after kill_feed_lifetime.
## Format "<attacker> [<weapon>] <victim>", with " (HS)" for a headshot; kills
## without a weapon (environment) read "<attacker> eliminated <victim>". The
## local player shows as "You". Driven only by DamageSystem.entity_eliminated.
## The labels are created once; entries only change text/visibility. Lifetimes
## advance through advance(delta) (from _process; tests call it directly).

const LOCAL_NAME: String = "You"
const HEADSHOT_MARK: String = " (HS)"
## Kills without a weapon (environment): "Environment eliminated You".
const NO_WEAPON_FORMAT: String = "%s eliminated %s"

var _config: CombatHudConfig
var _local_id: int = 0
## Lines currently shown, oldest first: [text, seconds left].
var _texts: PackedStringArray = []
var _left: PackedFloat32Array = []
var _labels: Array[Label] = []


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(local_id: int, damage_system: DamageSystem, config: CombatHudConfig) -> void:
	_local_id = local_id
	_config = config
	for i: int in config.kill_feed_max_entries:
		var label: Label = Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override(&"font_size", 18)
		label.add_theme_constant_override(&"outline_size", 4)
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		label.visible = false
		add_child(label)
		_labels.append(label)
	damage_system.entity_eliminated.connect(add_event)


## The line for an elimination event.
func format_line(event: DamageEvent) -> String:
	var attacker: String = LOCAL_NAME if event.attacker_id == _local_id else event.attacker_name
	var victim: String = LOCAL_NAME if event.victim_id == _local_id else event.victim_name
	if event.weapon_id == &"":
		return NO_WEAPON_FORMAT % [attacker, victim]
	var line: String = "%s [%s] %s" % [attacker, String(event.weapon_id), victim]
	return line + HEADSHOT_MARK if event.zone == HitZone.Zone.HEAD else line


func add_event(event: DamageEvent) -> void:
	if _texts.size() >= _labels.size():
		_texts.remove_at(0)
		_left.remove_at(0)
	_texts.append(format_line(event))
	_left.append(_config.kill_feed_lifetime)
	_refresh()
	set_process(true)


## Lines currently shown, oldest first (for tests and debugging).
func get_lines() -> PackedStringArray:
	return _texts


func advance(delta: float) -> void:
	var expired: bool = false
	for i: int in range(_left.size() - 1, -1, -1):
		_left[i] -= delta
		if _left[i] <= 0.0:
			_texts.remove_at(i)
			_left.remove_at(i)
			expired = true
	if expired:
		_refresh()
	if _texts.is_empty():
		set_process(false)


func _process(delta: float) -> void:
	advance(delta)


func _refresh() -> void:
	for i: int in _labels.size():
		_labels[i].visible = i < _texts.size()
		if i < _texts.size():
			_labels[i].text = _texts[i]
