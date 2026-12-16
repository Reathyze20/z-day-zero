extends RefCounted
## Čistá logika chytřejší honičky a hledání (docs/design/zombie_honicka.md). Jen `static func`,
## náhoda přes předaný `RandomNumberGenerator`, ať jde testovat bez scény. `ZombieBrain.next_state`
## se nemění: stopa, předpověď a body hledání jsou podstavy uvnitř CHASE a SEARCH.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Úhly kandidátů hledání od směru útěku (stupně): nejdřív ve směru, pak střídavě do stran.
const SEARCH_OFFSETS: Array[float] = [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]
## Náhodná odchylka úhlu kandidátů kromě prvního (stupně) a nejmenší vzdálenost (× poloměr).
const SEARCH_JITTER_DEG: float = 10.0
const SEARCH_MIN_FRACTION: float = 0.6
## Nejmenší vzdálenost mezi body hledání (pravidlo 14), m.
const SEARCH_MIN_SPACING: float = 2.0
## Finta (pravidlo 9): obíhání = cesta o víc než 30 % delší než vzdušná vzdálenost,
## postup = vzdálenost k hráči klesla aspoň o 1 m.
const DETOUR_RATIO: float = 1.3
const CIRCLE_PROGRESS: float = 1.0


## Předpověď cíle (pravidlo 3): bod `P + v × t`, kde `t = min(max_lead, d / own_speed)`.
## Rychlost se bere jen vodorovně, stojící hráč dává P.
static func predict_target(target_pos: Vector3, target_vel: Vector3, from_pos: Vector3, own_speed: float,
		max_lead: float) -> Vector3:
	var flat_vel := Vector3(target_vel.x, 0.0, target_vel.z)
	if flat_vel.length_squared() < 0.0001 or max_lead <= 0.0:
		return target_pos
	var d := flat_distance(from_pos, target_pos)
	var t := minf(max_lead, d / own_speed) if own_speed > 0.0 else max_lead
	return target_pos + flat_vel * t


## Vodorovná vzdálenost (výška se ignoruje).
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Krátká stopa (pravidla 4, 5, 24, 26): zombie zná skutečnou pozici ztraceného hráče, jen když od
## ztráty zraku uplynulo méně než `track_time` s, cesta po navmesh k němu existuje a je nejvýš
## `track_radius` m a zombie není omámená. `path_distance` < 0 nebo INF = cesta neexistuje.
static func can_track(time_since_lost: float, path_distance: float, track_time: float, track_radius: float,
		dazed: bool) -> bool:
	if dazed or time_since_lost >= track_time:
		return false
	if path_distance < 0.0 or path_distance == INF:
		return false
	return path_distance <= track_radius


## Přehození strany u překážky (pravidlo 8): první úsek nové cesty míří o víc než 90° jinam než
## první úsek dosavadní. Nulový směr (žádná cesta) přehození není.
static func side_flipped(old_first_dir: Vector3, new_first_dir: Vector3) -> bool:
	var a := Vector2(old_first_dir.x, old_first_dir.z)
	var b := Vector2(new_first_dir.x, new_first_dir.z)
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return false
	return a.normalized().dot(b.normalized()) < -0.0001


## Přijme zombie novou cestu (pravidlo 8)? Přehození jen `commit` s po posledním přehození.
static func accept_path(flipped: bool, since_last_flip: float, commit: float) -> bool:
	return not flipped or since_last_flip >= commit


## Směr hledání (pravidlo 13): směr útěku `last_dir`; když chybí, od zombie ke středu; když zombie
## stojí ve středu (blíž než `at_center`, třeba po chycení), nulový vektor = směr není.
static func search_dir(last_dir: Vector3, zombie_pos: Vector3, center: Vector3, at_center: float) -> Vector3:
	var flat := Vector3(last_dir.x, 0.0, last_dir.z)
	if flat.length_squared() > 0.0001:
		return flat.normalized()
	var to_center := Vector3(center.x - zombie_pos.x, 0.0, center.z - zombie_pos.z)
	if to_center.length() <= maxf(at_center, 0.01):
		return Vector3.ZERO
	return to_center.normalized()


## Kandidáti bodů hledání (pravidla 14, 15): 8 směrů kolem `dir` po 45° (první přesně ve směru útěku,
## `first_dist` m, nejvýš `radius`), pak ±45°, ±90°, ±135° a 180° s odchylkou do ±SEARCH_JITTER_DEG
## ve vzdálenosti 0,6–1,0 × `radius`. Bez směru začíná náhodným úhlem a všech 8 je stejně daleko
## od sebe. Výška = výška středu. Na navmesh je přichytí a profiltruje scéna (`pick_search_points`).
static func search_candidates(center: Vector3, dir: Vector3, radius: float, first_dist: float,
		rng: RandomNumberGenerator) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var flat := Vector2(dir.x, dir.z)
	var has_dir := flat.length_squared() > 0.0001
	var base := atan2(flat.y, flat.x) if has_dir else rng.randf() * TAU
	for i in SEARCH_OFFSETS.size():
		var angle := base + deg_to_rad(SEARCH_OFFSETS[i])
		var dist := radius * rng.randf_range(SEARCH_MIN_FRACTION, 1.0)
		if i == 0 and has_dir:
			dist = minf(first_dist, radius)
		elif has_dir:
			angle += deg_to_rad(rng.randf_range(-SEARCH_JITTER_DEG, SEARCH_JITTER_DEG))
		result.append(center + Vector3(cos(angle), 0.0, sin(angle)) * dist)
	return result


## Výběr bodů hledání (pravidla 14, 15). `path_lengths[i]` = délka cesty ze středu (< 0 = nedosažitelný).
## Platí jen body s cestou do `path_max` a aspoň SEARCH_MIN_SPACING m od ostatních. Se směrem: první
## bod je kandidát 0 (ve směru), jinak nejbližší dosažitelný do ±`cone_deg`; aspoň polovina bodů do
## ±`cone_deg`, zbytek co nejdál od vybraných (pokryje okolí). Bez směru jen co nejdál od sebe.
## Vrací indexy kandidátů v pořadí návštěv: první, pak vždy nejbližší nenavštívený.
static func pick_search_points(center: Vector3, candidates: Array[Vector3], path_lengths: Array[float],
		path_max: float, count: int, dir: Vector3, cone_deg: float) -> Array[int]:
	var valid: Array[bool] = []
	var in_cone: Array[bool] = []
	var flat_dir := Vector2(dir.x, dir.z)
	var has_dir := flat_dir.length_squared() > 0.0001
	for i in candidates.size():
		var length := path_lengths[i] if i < path_lengths.size() else -1.0
		valid.append(length >= 0.0 and length <= path_max)
		var to := Vector2(candidates[i].x - center.x, candidates[i].z - center.z)
		in_cone.append(has_dir and to.length_squared() > 0.0001
			and absf(flat_dir.angle_to(to)) <= deg_to_rad(cone_deg) + 0.0001)
	var chosen: Array[int] = []
	if has_dir:
		# První bod: ve směru útěku, jinak nejbližší dosažitelný do ±cone k místu ve směru.
		var first := -1
		if not candidates.is_empty() and valid[0]:
			first = 0
		else:
			var best := INF
			for i in candidates.size():
				if valid[i] and in_cone[i]:
					var d := flat_distance(candidates[i], candidates[0])
					if d < best:
						best = d
						first = i
		if first >= 0:
			chosen.append(first)
		# Aspoň polovina do ±cone (kandidáti jsou seřazení od směru útěku do stran).
		var need := ceili(count / 2.0)
		for i in candidates.size():
			if chosen.size() >= count or _count_in(chosen, in_cone) >= need:
				break
			if valid[i] and in_cone[i] and not chosen.has(i) and _spaced(candidates, chosen, i):
				chosen.append(i)
	elif not candidates.is_empty():
		for i in candidates.size():
			if valid[i]:
				chosen.append(i)
				break
	# Zbytek pokryje okolí: vždy kandidát nejdál od už vybraných.
	while chosen.size() < count:
		var pick := -1
		var best_gap := -1.0
		for i in candidates.size():
			if not valid[i] or chosen.has(i) or not _spaced(candidates, chosen, i):
				continue
			var gap := INF
			for j in chosen:
				gap = minf(gap, flat_distance(candidates[i], candidates[j]))
			if gap > best_gap:
				best_gap = gap
				pick = i
		if pick < 0:
			break
		chosen.append(pick)
	return _visit_order(candidates, chosen)


static func _spaced(candidates: Array[Vector3], chosen: Array[int], i: int) -> bool:
	for j in chosen:
		if flat_distance(candidates[i], candidates[j]) < SEARCH_MIN_SPACING:
			return false
	return true


static func _count_in(chosen: Array[int], flags: Array[bool]) -> int:
	var n := 0
	for i in chosen:
		if flags[i]:
			n += 1
	return n


## Pořadí návštěv (pravidlo 15): první zůstává, pak vždy nejbližší nenavštívený.
static func _visit_order(candidates: Array[Vector3], chosen: Array[int]) -> Array[int]:
	if chosen.size() <= 2:
		return chosen
	var order: Array[int] = [chosen[0]]
	var left: Array[int] = chosen.slice(1)
	while not left.is_empty():
		var prev := candidates[order[order.size() - 1]]
		var best := 0
		for k in range(1, left.size()):
			if flat_distance(prev, candidates[left[k]]) < flat_distance(prev, candidates[left[best]]):
				best = k
		order.append(left[best])
		left.remove_at(best)
	return order


## Násobič sluchu (pravidlo 17): při naslouchání na bodu hledání `base × listen_mult`, jinak `base`.
## Během omámení po chycení se zesílení nepoužije (BUG-4, `min_post_grab_daze`).
static func hearing_factor(base: float, listening: bool, listen_mult: float, dazed: bool) -> float:
	if listening and not dazed:
		return base * listen_mult
	return base


## Poloměr domácí oblasti (pravidlo 21): během dohledávání `linger_radius`, pak `base_radius`.
static func home_radius(linger_left: float, linger_radius: float, base_radius: float) -> float:
	return linger_radius if linger_left > 0.0 else base_radius


## Pohledy při naslouchání (pravidlo 16), absolutní yaw. Se směrem útěku míří první pohled do něj
## a další se od něj odchylují o `offsets[1..]` (z `Wander.look_sequence`; první odchylku nahradí
## směr útěku). Bez směru jsou to odchylky od natočení těla jako pohledy procházení.
static func listen_looks(dir_yaw: float, has_dir: bool, body_yaw: float, offsets: Array[float]) -> Array[float]:
	var result: Array[float] = []
	if not has_dir:
		for o in offsets:
			result.append(body_yaw + o)
		return result
	result.append(dir_yaw)
	for i in range(1, offsets.size()):
		result.append(dir_yaw + offsets[i])
	return result


## BUG-23 (zombie_honicka 16a): hledání bez směru útěku přidá na konec pohledů jeden pohled
## z `from` ke středu hledání. Když zombie stojí blíž než `min_dist` od středu (směr nejde určit),
## otočí se zpět (`body_yaw + PI`). Ke středu se dívá jen podle `last_known`, ne podle hráče.
static func with_center_look(looks: Array[float], from: Vector3, center: Vector3, body_yaw: float,
		min_dist: float) -> Array[float]:
	var result: Array[float] = looks.duplicate()
	var to_center := Vector3(center.x - from.x, 0.0, center.z - from.z)
	if to_center.length() < min_dist:
		result.append(body_yaw + PI)
	else:
		result.append(atan2(-to_center.x, -to_center.z))
	return result


## Předpověď z kroků (pravidlo 10, P2): vodorovná rychlost hráče ze dvou posledních slyšených
## kroků. Kroky s odstupem nad `max_gap` s (nebo se stejným časem) odhad nedávají, rychlost
## se omezí na `cap` m/s.
static func noise_velocity(prev_pos: Vector3, prev_t: float, pos: Vector3, t: float, max_gap: float,
		cap: float) -> Vector3:
	var dt := t - prev_t
	if dt <= 0.0 or dt > max_gap:
		return Vector3.ZERO
	var v := Vector3(pos.x - prev_pos.x, 0.0, pos.z - prev_pos.z) / dt
	return v.limit_length(cap)


## Finta (pravidlo 9, P2): první zatáčka cesty zrcadlená přes spojnici zombie → hráč (vodorovně,
## výška zůstane ze zatáčky). Bez spojnice (zombie stojí na hráči) se bod nezmění.
static func mirror_waypoint(zombie: Vector3, player: Vector3, corner: Vector3) -> Vector3:
	var line := Vector2(player.x - zombie.x, player.z - zombie.z)
	if line.length_squared() < 0.000001:
		return corner
	var rel := Vector2(corner.x - zombie.x, corner.z - zombie.z)
	var mirrored := rel.reflect(line.normalized())
	return Vector3(zombie.x + mirrored.x, corner.y, zombie.z + mirrored.y)


## Obíhá zombie překážku? Cesta (po navmesh) delší než `DETOUR_RATIO` × vzdušná vzdálenost.
static func is_detour(path_len: float, air_dist: float) -> bool:
	return path_len < INF and path_len > air_dist * DETOUR_RATIO


## Časovač obíhání (pravidlo 9): roste, dokud zombie obíhá a vzdálenost k hráči od začátku
## (`ref_dist`) neklesla o `CIRCLE_PROGRESS`. Jinak se nuluje a výchozí vzdálenost je aktuální.
## Vrací {elapsed, ref}.
static func circle_tick(elapsed: float, ref_dist: float, dist: float, detour: bool, delta: float) -> Dictionary:
	if not detour or dist <= ref_dist - CIRCLE_PROGRESS:
		return {"elapsed": 0.0, "ref": dist}
	return {"elapsed": elapsed + delta, "ref": ref_dist}


## Hystereze SEARCH ↔ INVESTIGATE (nález z playtestu): vstupy pro `ZombieBrain.next_state`. Dokud je
## zombie ve stavu kratší dobu než `min_time`, hluk ji z hledání nevytrhne a příchod k hluku vyšetřování
## neukončí. Při vyšetřování nový hluk dál přesměruje cíl. Ostatní stavy beze změny.
static func settle_inputs(state: int, time_in_state: float, min_time: float, heard: bool,
		arrived: bool) -> Dictionary:
	var settling := time_in_state < min_time
	if settling and state == Brain.State.SEARCH:
		heard = false
	elif settling and state == Brain.State.INVESTIGATE:
		arrived = false
	return {"heard": heard, "arrived": arrived}


## Zásah (nález z playtestu): zasažená zombie ví, kde je útočník, a přejde do CHASE hned, i když je
## zapotácená (stojí dál). Ne při chycení (ATTACK), při vstávání (obrana 60) a mrtvá.
static func chase_on_hit(state: int, rising: bool, dead: bool) -> bool:
	return not dead and not rising and state != Brain.State.ATTACK
