class_name Hud
extends CanvasLayer
## Local player's HUD root. GameManager calls bind_player() once for the local
## player; each piece then updates from signals only and never changes state.

@export var config: CombatHudConfig

@onready var _ammo: AmmoHud = $AmmoHud
@onready var _health: HealthHud = $HealthHud
@onready var _flash: DamageFlash = $DamageFlash
@onready var _hit_marker: HitMarker = $HitMarker
@onready var _message: CombatMessage = $CombatMessage
@onready var _kill_feed: KillFeed = $KillFeed


func bind_player(player: Player, damage_system: DamageSystem, respawn: RespawnController) -> void:
	_ammo.set_player(player)
	player.respawned.connect(_ammo.refresh)
	var damageable: Damageable = player.get_damageable()
	if damageable == null or config == null:
		return
	_health.bind(damageable)
	_flash.bind(damageable, config)
	_hit_marker.bind(player.peer_id, damage_system, config)
	_message.bind(player, damage_system, respawn, config)
	_kill_feed.bind(player.peer_id, damage_system, config)


## Network sessions (Phase 4): the combat HUD is hidden (combat is not
## replicated until Phase 6) and a note says so. Crosshair stays for aiming.
func show_network_mode(note: String) -> void:
	for piece: CanvasItem in [_ammo, _health, _flash, _hit_marker, _message, _kill_feed]:
		piece.visible = false
		piece.process_mode = Node.PROCESS_MODE_DISABLED
	var label: Label = Label.new()
	label.name = "NetworkNote"
	label.text = note
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override(&"font_size", 18)
	label.add_theme_constant_override(&"outline_size", 4)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	add_child(label)
