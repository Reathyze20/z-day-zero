extends RefCounted
## Obloučky slyšených, neviděných zvuků (docs/design/smysly.md, pravidla 42–49): síla, rozmazání směru, čas,
## kuličky oblouku a limit s prioritou. Čistá logika bez scény; vykreslení je v `sound_cues.gd`.
## Úhly jsou ve světě jako `view_yaw`: směr `a` míří na `Vector2(-sin a, -cos a)` v rovině (x, z).

enum Kind { STEP, GROWL, ROAR }

## Základní síla, počet kuliček, délka oblouku (°), násobek doby života a velikosti kuličky podle druhu (44, 46).
const BASE: Array[float] = [0.35, 0.65, 1.0]
const DOTS: Array[int] = [3, 5, 9]
const ARC_DEG: Array[float] = [12.0, 22.0, 40.0]
const LIFE_MUL: Array[float] = [1.0, 1.0, 1.5]
const DOT_SCALE: Array[float] = [1.0, 1.0, 1.5]
## Za akustickou zdí, nejmenší síla slyšeného zvuku, náběh (s), strop obloučků (44, 46, 47).
const MUFFLED_FACTOR: float = 0.6
const MIN_STRENGTH: float = 0.15
const RISE: float = 0.08
const MAX_CUES: int = 8


## Síla obloučku: základ druhu × √(1 − d/dosah), za zdí × 0,6, nejméně 0,15 (pravidlo 44).
static func strength(kind: int, distance: float, range_m: float, muffled: bool) -> float:
	var near := 1.0 - clampf(distance / maxf(range_m, 0.001), 0.0, 1.0)
	var s := BASE[kind] * sqrt(near)
	if muffled:
		s *= MUFFLED_FACTOR
	return maxf(s, MIN_STRENGTH)


## Posun směru (°) v rozmezí ± spread × (0,5 + 0,5 × d/dosah), každý zvuk jiný, deterministický ze seedu (45).
static func jitter_deg(seed_value: int, spread_deg: float, distance: float, range_m: float) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value)
	var width := spread_deg * (0.5 + 0.5 * clampf(distance / maxf(range_m, 0.001), 0.0, 1.0))
	return rng.randf_range(-1.0, 1.0) * width


## Doba života obloučku podle druhu (řev 1,5×), s (pravidlo 46).
static func life(kind: int, time: float) -> float:
	return time * LIFE_MUL[kind]


## Síla v čase `t` od vzniku: náběh `RISE`, pak lineárně k nule na konci života (pravidlo 46).
static func fade(t: float, life_s: float) -> float:
	if t <= 0.0 or t >= life_s:
		return 0.0
	if t < RISE:
		return t / RISE
	return clampf(1.0 - (t - RISE) / maxf(life_s - RISE, 0.001), 0.0, 1.0)


## Úhly kuliček oblouku kolem směru `center`: počet podle druhu, délka × (0,6 + 0,4 × síla) (pravidlo 44).
static func dot_angles(kind: int, center: float, strength_value: float) -> PackedFloat64Array:
	var n := DOTS[kind]
	var arc := deg_to_rad(ARC_DEG[kind]) * (0.6 + 0.4 * clampf(strength_value, 0.0, 1.0))
	var out := PackedFloat64Array()
	for i in n:
		var u := 0.5 if n == 1 else float(i) / float(n - 1)
		out.append(center + (u - 0.5) * arc)
	return out


## Ukázat oblouček? Zvuk je slyšet, zombie není vidět a obloučky nejsou vypnuté (pravidla 42 a 48).
static func wants(heard: bool, seen: bool, alpha: float) -> bool:
	return heard and not seen and alpha > 0.0


## Nový oblouček: druh, zdroj (id zombie), světový směr, síla, doba života.
static func make(kind: int, source: int, angle: float, strength_value: float, life_s: float) -> Dictionary:
	return {"kind": kind, "source": source, "angle": angle, "strength": strength_value, "t": 0.0, "life": life_s}


## Přidá oblouček do seznamu podle pravidel 46–47; vrací false, když se nový zahodil.
static func add(cues: Array, cue: Dictionary) -> bool:
	var kind := int(cue["kind"])
	if kind == Kind.STEP:
		for i in cues.size():
			if int(cues[i]["kind"]) == Kind.STEP and int(cues[i]["source"]) == int(cue["source"]):
				cues[i] = cue
				return true
	if cues.size() < MAX_CUES:
		cues.append(cue)
		return true
	# Priorita = pořadí druhu (řev > zachrčení > krok); nahradí se nejslabší ze stejné nebo nižší priority.
	var weakest := -1
	for i in cues.size():
		if int(cues[i]["kind"]) > kind:
			continue
		if weakest < 0 or float(cues[i]["strength"]) < float(cues[weakest]["strength"]):
			weakest = i
	if weakest < 0:
		return false
	cues[weakest] = cue
	return true


## Posune čas všech obloučků a odstraní dožité.
static func advance(cues: Array, delta: float) -> void:
	for i in range(cues.size() - 1, -1, -1):
		cues[i]["t"] = float(cues[i]["t"]) + delta
		if float(cues[i]["t"]) >= float(cues[i]["life"]):
			cues.remove_at(i)
