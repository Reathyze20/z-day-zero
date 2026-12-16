extends RefCounted
## Výška rány (obrana kolo 2B, docs/design/obrana.md, pravidla 40–47, 70): značka indikátoru,
## zóny pruhu, rychlost a třes značky, strach v přesile a krok míření. Bez scény.
## Pruh má souřadnici 0 dole (nohy) až 1 nahoře (hlava).

const Logic := preload("res://scripts/player/melee_logic.gd")


## Poloha značky po `t` s při rychlosti `v` pruhů/s (pravidlo 41): start 0,5, nejdřív dolů,
## na koncích se odráží (trojúhelníková vlna s periodou 2 pruhy). Při proměnné rychlosti
## předej ujetou dráhu jako `t` a `v` = 1.
static func marker_position(t: float, v: float) -> float:
	var y := fposmod(0.5 - t * v, 2.0)
	return 2.0 - y if y > 1.0 else y


## Velikosti zón (nohy, trup, hlava) v pruzích (pravidla 41 a 44). Odkrytá hlava (kandidát leží
## nebo o hráči neví) je `zone_head_size × head_zone_exposed` a ubírá místo trupu.
static func zone_sizes(exposed: bool, params: Dictionary) -> Vector3:
	var legs := float(params["zone_legs_size"])
	var head := float(params["zone_head_size"]) * (float(params["head_zone_exposed"]) if exposed else 1.0)
	head = clampf(head, 0.0, 1.0 - legs)
	return Vector3(legs, 1.0 - legs - head, head)


## Zóna pod značkou v poloze `y` (0 dole až 1 nahoře) pro velikosti `sizes` ze `zone_sizes`.
static func zone_at(y: float, sizes: Vector3) -> int:
	if y < sizes.x:
		return Logic.Zone.LEGS
	if y >= 1.0 - sizes.z:
		return Logic.Zone.HEAD
	return Logic.Zone.TORSO


## Rychlost značky v pruzích/s (pravidlo 42): těžká věc (celková setrvačnost `i_tot`) jede pomaleji,
## strach z `n` vědomých zombie poblíž rychleji.
static func aim_speed(i_tot: float, n: int, params: Dictionary) -> float:
	return float(params["aim_speed"]) / (1.0 + float(params["aim_speed_inertia"]) * i_tot) \
		* (1.0 + float(params["aim_speed_fear"]) * n)


## Amplituda třesu značky v pruzích (pravidlo 43): setrvačnost, únava (`stamina_frac` = stamina / max)
## a strach, nejvýš `aim_jitter_max`.
static func aim_jitter(i_tot: float, stamina_frac: float, n: int, params: Dictionary) -> float:
	var j := float(params["aim_jitter_inertia"]) * i_tot \
		+ float(params["aim_jitter_tired"]) * (1.0 - clampf(stamina_frac, 0.0, 1.0)) \
		+ float(params["aim_jitter_fear"]) * n
	return minf(float(params["aim_jitter_max"]), j)


## Nejkratší příprava zóny bez třesu (pravidla 41 a 70): trup 0 (rychlý klik), jinak `aim_click_time`
## + dráha značky z 0,5 k nejbližšímu okraji zóny / `v` (nohy 0,2, hlava 1,3, odkrytá hlava 1,1).
static func zone_prep_time(zone: int, v: float, exposed: bool, params: Dictionary) -> float:
	if zone == Logic.Zone.TORSO:
		return 0.0
	var sizes := zone_sizes(exposed, params)
	var path := 0.5 - sizes.x if zone == Logic.Zone.LEGS else 0.5 + (1.0 - sizes.z)
	return float(params["aim_click_time"]) + maxf(path, 0.0) / maxf(v, 0.001)


## Počet vědomých zombie (`aware_positions`) do `radius` m od hráče, vodorovně, nejvýš `max_count`
## (pravidlo 42).
static func fear_count(player_pos: Vector3, aware_positions: Array[Vector3], radius: float, max_count: int) -> int:
	var n := 0
	for pos in aware_positions:
		if Vector2(pos.x - player_pos.x, pos.z - player_pos.z).length() <= radius:
			n += 1
	return mini(n, max_count)
