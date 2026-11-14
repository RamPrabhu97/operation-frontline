class_name HitZone
extends RefCounted
## Body zones a shot can hit. NONE is used for zone-less damage (hazards).

enum Zone { NONE, LEGS, BODY, HEAD }


static func display_name(zone: Zone) -> String:
	match zone:
		Zone.LEGS:
			return "legs"
		Zone.BODY:
			return "body"
		Zone.HEAD:
			return "head"
	return "none"
