extends RefCounted
## Čistá logika civilistů startovní zóny (docs/design/start_a_finale.md, pravidla 6–11): fáze eskalace,
## rychlost, body na chodnících, směr od zdroje, nejbližší dveře. Bez scény, jen `static func`.

## Fáze startovní zóny: Klid → Nervozita → Chaos (stav zóny, ne skript).
enum Phase { CALM, NERVOUS, CHAOS }

## Nervozita zrychlí chůzi na tolik násobků (pravidlo 8).
const NERVOUS_FACTOR: float = 1.5
## Kdy zmizí civilista, kterého hráč nevidí (s, pravidlo 9).
const UNSEEN_VANISH_S: float = 5.0
## Vzdálenost od dveří, na které civilista zmizí (m).
const DOOR_REACH: float = 1.2
## Rozestup vzorků podél osy ulice (m).
const STREET_STEP: float = 4.0


## Stav zóny šíření (0 klid, 1 nervozita, 2 chaos, 3 padlá) na fázi civilistů.
static func phase_for_state(state: int) -> Phase:
	if state <= 0:
		return Phase.CALM
	if state == 1:
		return Phase.NERVOUS
	return Phase.CHAOS


## Fáze se jen stupňuje; návrat stavu zóny dolů civilisty neuklidní.
static func escalate(current: Phase, state: int) -> Phase:
	return maxi(current, phase_for_state(state)) as Phase


static func speed_for(phase: Phase, walk: float, flee: float) -> float:
	match phase:
		Phase.NERVOUS:
			return walk * NERVOUS_FACTOR
		Phase.CHAOS:
			return flee
	return walk


## Body podél os ulic (polyline z, x) v okruhu `r_min`–`r_max` od `center`.
static func street_points(streets: Array, center: Vector2, r_min: float, r_max: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: PackedVector2Array in streets:
		for i in range(s.size() - 1):
			var a: Vector2 = s[i]
			var b: Vector2 = s[i + 1]
			var steps: int = maxi(1, ceili(a.distance_to(b) / STREET_STEP))
			for k in range(steps + 1):
				var p: Vector2 = a.lerp(b, float(k) / float(steps))
				var d: float = p.distance_to(center)
				if d >= r_min and d <= r_max:
					out.append(p)
	return out


## Další cíl chůze v klidu: bod ze seznamu podle `roll` (0..1), ne ten, na kterém civilista stojí.
static func pick_waypoint(points: Array[Vector2], from: Vector2, roll: float) -> Vector2:
	if points.is_empty():
		return from
	var n: int = points.size()
	var start: int = clampi(floori(roll * float(n)), 0, n - 1)
	for k in n:
		var p: Vector2 = points[(start + k) % n]
		if p.distance_to(from) > 3.0:
			return p
	return from


## Směr od zdroje (jednotkový); při shodě pevný (1, 0).
static func away_dir(pos: Vector2, source: Vector2) -> Vector2:
	var d: Vector2 = pos - source
	if d.length_squared() < 0.0001:
		return Vector2.RIGHT
	return d.normalized()


## Cíl v nervozitě: bod, který je nejdál od zdroje a zároveň ne příliš daleko od civilisty.
static func away_waypoint(points: Array[Vector2], pos: Vector2, source: Vector2) -> Vector2:
	var best: Vector2 = pos + away_dir(pos, source) * 10.0
	var best_score: float = -INF
	for p in points:
		var score: float = p.distance_to(source) - 0.5 * p.distance_to(pos)
		if score > best_score:
			best_score = score
			best = p
	return best


## Nejbližší dveře (prvek {pos: Vector2, building: int}) mimo budovu `exclude_building`; Vector2.INF bez dveří.
static func nearest_door(doors: Array, pos: Vector2, exclude_building: int) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_d: float = INF
	for d: Dictionary in doors:
		if int(d["building"]) == exclude_building:
			continue
		var p: Vector2 = d["pos"]
		var dist: float = p.distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = p
	return best


## Civilista, kterého hráč nevidí `unseen_s` sekund, zmizí kdekoli (pravidlo 9).
static func should_vanish(unseen_s: float) -> bool:
	return unseen_s >= UNSEEN_VANISH_S
