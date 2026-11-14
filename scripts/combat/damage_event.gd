class_name DamageEvent
extends RefCounted
## What one application of damage did. Created by Damageable, emitted through
## DamageSystem. Plain data for HUD, hit markers and the kill feed.

var victim_id: int = 0
var victim_name: String = ""
var attacker_id: int = 0
var attacker_name: String = ""
var amount_requested: float = 0.0
## Clamped to the victim's remaining health; 0 when the victim was already dead.
var amount_applied: float = 0.0
var zone: HitZone.Zone = HitZone.Zone.NONE
## Empty for zone-less (hazard) damage.
var weapon_id: StringName = &""
var shot_index: int = -1
var health_after: float = 0.0
## True only on the event that took the victim to 0 (once per life).
var eliminated: bool = false
var was_already_dead: bool = false
