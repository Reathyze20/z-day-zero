extends RefCounted
## Náraz ve tmě (0.0.9b, docs/design/proud_a_voda.md pravidla 42–45): čistá rozhodnutí bez scény.
## „Potmě vrazíš, když běžíš, nebo když jdeš, kam se nedíváš.“ Plížení je vždy bezpečné.

const Stamina := preload("res://scripts/player/stamina.gd")


## Tma pro náraz (42): interiér, dost hluboká noc a mimo osvětlenou oblast.
static func is_dark(indoors: bool, night: float, min_night: float, lit: bool) -> bool:
	return indoors and night >= min_night and not lit


## Narazí hráč? `normal_speed` = rychlost do věci (m/s), `angle_to_view_deg` = úhel mezi pohledem a věcí.
static func should_bump(dark: bool, mode: int, normal_speed: float, angle_to_view_deg: float,
		min_speed: float, feel_angle_deg: float) -> bool:
	if not dark or normal_speed < min_speed:
		return false
	if mode == Stamina.Mode.RUN or mode == Stamina.Mode.SPRINT or mode == Stamina.Mode.TIRED_RUN:
		return true
	return mode == Stamina.Mode.WALK and angle_to_view_deg > feel_angle_deg


## Úhel (°, 0–180) mezi pohledem (`view_yaw`, 0 = do −Z) a směrem z hráče k věci, jen vodorovně.
static func angle_to_view_deg(view_yaw: float, from: Vector3, to: Vector3) -> float:
	var d := to - from
	var to_yaw := atan2(-d.x, -d.z)
	return absf(rad_to_deg(angle_difference(view_yaw, to_yaw)))


## Odstup nárazů na tutéž věc (`tune_dark_bump_cooldown_s`): klíč = id věci, hodnota = zbývající s.
static func tick_cooldowns(cooldowns: Dictionary, delta: float) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in cooldowns:
		var left: float = float(cooldowns[key]) - delta
		if left > 0.0:
			out[key] = left
	return out
