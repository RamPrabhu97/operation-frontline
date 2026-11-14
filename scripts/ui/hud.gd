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
