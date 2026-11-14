class_name HitZoneMath
extends RefCounted
## Pure hit-zone rules. Heights are relative to the entity's feet and scaled by
## its CURRENT capsule height, so a crouched player's zones shrink with the capsule.


## Zone for a hit at world height hit_y on an entity whose feet are at body_origin_y.
## A boundary height belongs to the zone above it.
static func classify(hit_y: float, body_origin_y: float, capsule_height: float,
		config: HealthConfig) -> HitZone.Zone:
	var fraction: float = (hit_y - body_origin_y) / maxf(capsule_height, 0.001)
	if fraction >= config.body_top:
		return HitZone.Zone.HEAD
	if fraction >= config.legs_top:
		return HitZone.Zone.BODY
	return HitZone.Zone.LEGS


static func multiplier(zone: HitZone.Zone, config: HealthConfig) -> float:
	match zone:
		HitZone.Zone.HEAD:
			return config.head_multiplier
		HitZone.Zone.LEGS:
			return config.legs_multiplier
		HitZone.Zone.BODY:
			return config.body_multiplier
	return 1.0
