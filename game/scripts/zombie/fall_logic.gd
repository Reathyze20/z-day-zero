extends RefCounted
## Pád o zeď nebo roh (docs/design/zivy_svet.md, pravidla 1 až 5). Jen `static func`, ať jde testovat
## bez scény. Stav (historie směru, cooldowny) drží `scenes/zombie/zombie_live_body.gd`.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Zatáčka ostřejší než tohle dá příležitost k pádu i bez doteku zdi (pravidlo 1).
const SHARP_TURN_DEG: float = 60.0
## Jedna zombie dostane příležitost nejvýš jednou za tolik s (pravidlo 2).
const OPPORTUNITY_GAP: float = 1.0


## Šance na pád (pravidlo 3): `min(max_chance, base × s × t × c)`. `params` má klíče `base`,
## `max_chance`, `min_speed`, `burst_speed`, `turn_weight`, `crowd_weight`.
static func chance(v: float, turn_deg: float, crowd: int, params: Dictionary) -> float:
	var min_speed: float = params["min_speed"]
	var burst_speed: float = params["burst_speed"]
	var span := burst_speed - min_speed
	var s := clampf((v - min_speed) / span, 0.0, 1.0) if span > 0.0 else (1.0 if v >= min_speed else 0.0)
	var t := 1.0 + float(params["turn_weight"]) * minf(maxf(turn_deg, 0.0) / 90.0, 1.0)
	var c := 1.0 + float(params["crowd_weight"]) * float(clampi(crowd, 0, 3)) / 3.0
	return minf(float(params["max_chance"]), float(params["base"]) * s * t * c)


## Příležitost k pádu (pravidlo 1): rychlost aspoň `min_speed` a dotek zdi, nebo zatáčka ostřejší než
## 60° do `tune_wall_fall_wall_margin` od zdi (`near_wall`).
static func is_opportunity(v: float, min_speed: float, touching_wall: bool, turn_deg: float,
		near_wall: bool) -> bool:
	if v < min_speed:
		return false
	return touching_wall or (turn_deg > SHARP_TURN_DEG and near_wall)


## Smí se zombie vůbec vyhodnotit (pravidla 1 a 5)? Jen v CHASE nebo podrážděném INVESTIGATE, ne ve
## výpadu před chycením, při přelézání, s tělem mimo FREE a dál než `radius` od všech hráčů.
## ATTACK a FEEDING vylučuje už stav.
static func eligible(state: int, irritated: bool, lunging: bool, climbing: bool, body_free: bool,
		player_dist: float, radius: float) -> bool:
	var hunting := state == Brain.State.CHASE or (state == Brain.State.INVESTIGATE and irritated)
	return hunting and not lunging and not climbing and body_free and player_dist <= radius


## Hod na pád (pravidlo 4) v [0, 1): deterministický ze seedu RNG zombie (bot ho nastavuje ze seedu
## běhu) a pořadí příležitosti, takže stejný seed a průběh dají stejný pád a jiné použití `_rng`
## zombie (chyba sluchu, bloudění) hody neposune.
static func roll(seed: int, index: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, index, &"wall_fall"])
	return rng.randf()


## Padá zombie při hodu `r` a šanci `p`?
static func falls(r: float, p: float) -> bool:
	return r < p


## Je příležitost k pádu otevřená v čase `now` (pravidla 2 a 4)? `gap_until` = minulá příležitost
## + 1 s, `own_until` = vlastní cooldown po pádu, `global_until` = globální cooldown po jakémkoli pádu.
static func can_try(now: float, gap_until: float, own_until: float, global_until: float) -> bool:
	return now >= gap_until and now >= own_until and now >= global_until


## Historie směru pohybu pro úhel zatáčky: vzorky (x, z směru, čas). Přidá `dir` v čase `now`
## a zahodí vzorky starší než `window` s. Nulový směr (stojí) se nepřidá.
static func record(history: PackedVector3Array, dir: Vector2, now: float, window: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in history:
		if s.z >= now - window:
			out.append(s)
	if dir.length_squared() > 0.0001:
		var d := dir.normalized()
		out.append(Vector3(d.x, d.y, now))
	return out


## Úhel zatáčky (°): největší odchylka směru `dir` od směrů v historii (pravidlo 3).
static func turn_deg(history: PackedVector3Array, dir: Vector2) -> float:
	if dir.length_squared() <= 0.0001:
		return 0.0
	var d := dir.normalized()
	var best := 0.0
	for s in history:
		best = maxf(best, rad_to_deg(absf(d.angle_to(Vector2(s.x, s.y)))))
	return best
