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


## Domov (rozhodnutí režiséra 2026-12-18): zombie u otvoru (bouchá nebo čeká na slot), která hráče nevidí,
## ho nesleduje stopou po navmesh; řídí ji zvuk. Vrací, jestli smí stopa běžet.
static func track_allowed_at_barrier(at_barrier: bool, sees: bool) -> bool:
	return sees or not at_barrier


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


## Setrvačnost (Tělo a útěk, pravidla 16–18): vodorovná rychlost se k požadované blíží nejvýš
## o `accel × delta` (move_toward na vektoru), takže zombie v obratu přestřelí. Svislá složka
## `current` (gravitace) zůstává.
static func steer_velocity(current: Vector3, desired: Vector3, accel: float, delta: float) -> Vector3:
	var flat := Vector3(current.x, 0.0, current.z).move_toward(Vector3(desired.x, 0.0, desired.z), accel * delta)
	return Vector3(flat.x, current.y, flat.z)


## Zrychlení v CHASE (Tělo a útěk, pravidlo 80): zombie, která hráče nevidí přímo (zná ho z hluku nebo
## doteku, nebo je mezi nimi překážka a cesta k němu není přímá) a je od něj do `close_range`, se otáčí
## ostře (`close_accel`), kolem sloupu neobíhá v kruhu. Když vidí přímo (`sees`), platí `chase_accel`
## (přestřelení podle pravidel 17 a 18). Nikdy pomaleji než CHASE.
static func chase_accel_now(dist: float, sees: bool, close_range: float, close_accel: float,
		chase_accel: float) -> float:
	if sees or close_range <= 0.0 or dist > close_range:
		return chase_accel
	return maxf(close_accel, chase_accel)


## Nadbíhání (Tělo a útěk, pravidlo 81): předpověď platí, jen když paprsek k předpovězenému bodu
## nenarazí do překážky a hráč je dál než `close_range`. Jinak míří přímo na hráče nebo poslední místo.
static func lead_allowed(dist: float, close_range: float, ray_hit: bool) -> bool:
	return not ray_hit and not (close_range > 0.0 and dist <= close_range)


## Úhel mezi rychlostí a požadovaným směrem, od kterého se počítá přestřelení (rad, 15°).
const OVERRUN_ANGLE: float = 0.2618


## Měření přestřelení pro F3 (pravidla 17 a 57): dokud rychlost míří víc než `OVERRUN_ANGLE`
## mimo požadovaný směr, sčítá se dráha napříč ním (`acc`, m). Když se srovná, vrátí dokončené
## přestřelení ve `finished` (m), jinak `finished` = -1.
static func overrun_step(acc: float, velocity: Vector3, desired: Vector3, delta: float) -> Dictionary:
	var v := Vector2(velocity.x, velocity.z)
	var d := Vector2(desired.x, desired.z)
	if v.length_squared() < 0.0001 or d.length_squared() < 0.0001:
		return {"acc": 0.0, "finished": acc if acc > 0.0 else -1.0}
	if absf(v.angle_to(d)) > OVERRUN_ANGLE:
		var dn := d.normalized()
		var across := v - dn * v.dot(dn)
		return {"acc": acc + across.length() * delta, "finished": -1.0}
	return {"acc": 0.0, "finished": acc if acc > 0.0 else -1.0}


## Kroužení (Tělo a útěk, pravidlo 83): jeden krok detektoru. `acc` = stav okna (prázdný = nové okno),
## `pos` vodorovně, `yaw` natočení zombie, `p` = {"detect_time", "radius"}. Okno začíná na místě zombie
## a končí po `detect_time` s nebo když zombie odejde dál než `radius` od jeho začátku. Když se
## v okně otočí o víc než 360° (znaménkový součet, kmitání se ruší), vrátí `looped` a střed kroužení
## (průměr poloh v okně) a okno vynuluje. Vrací {"acc", "looped", "center": Vector2}.
static func loop_step(acc: Dictionary, pos: Vector2, yaw: float, delta: float, p: Dictionary) -> Dictionary:
	var a := acc.duplicate()
	if not a.has("anchor") or float(a["time"]) >= float(p["detect_time"]) \
			or pos.distance_to(a["anchor"]) > float(p["radius"]):
		a = {"anchor": pos, "turn": 0.0, "time": 0.0, "yaw": yaw, "sum": Vector2.ZERO, "n": 0}
	else:
		a["turn"] = float(a["turn"]) + wrapf(yaw - float(a["yaw"]), -PI, PI)
		a["yaw"] = yaw
		a["time"] = float(a["time"]) + delta
	a["sum"] = (a["sum"] as Vector2) + pos
	a["n"] = int(a["n"]) + 1
	var center: Vector2 = (a["sum"] as Vector2) / float(a["n"])
	var looped := absf(float(a["turn"])) > TAU
	return {"acc": {} if looped else a, "looped": looped, "center": center}


## Směr obcházení kolem `center`: +1 = úhel atan2(y, x) roste, −1 klesá, 0 = stojí nebo míří ke středu.
static func orbit_dir(center: Vector2, pos: Vector2, vel: Vector2) -> int:
	var c := (pos - center).cross(vel)
	return 0 if absf(c) < 0.0001 else (1 if c > 0.0 else -1)


## Bod obcházení: na kruhu kolem `center` o `step` rad ve směru `dir` od zombie, poloměr aspoň `min_r`.
static func orbit_point(center: Vector2, pos: Vector2, dir: int, step: float, min_r: float) -> Vector2:
	var rel := pos - center
	var r := maxf(rel.length(), min_r)
	var angle := rel.angle() + float(dir) * step
	return center + Vector2(cos(angle), sin(angle)) * r


## Dojití (Tělo a útěk, pravidlo 84): násobek rychlosti podle vzdálenosti k cíli. Od `slow_r` m lineárně
## klesá k `min_f` na `stop_r` m (vzdálenost dojití), blíž zůstává `min_f`. `slow_r` ≤ `stop_r` = vypnuto.
static func arrive_factor(dist: float, slow_r: float, stop_r: float, min_f: float) -> float:
	if slow_r <= stop_r:
		return 1.0
	var t := clampf((dist - stop_r) / (slow_r - stop_r), 0.0, 1.0)
	return lerpf(min_f, 1.0, t)


## Cesta k hráči není přímá (pravidlo 80, upřesnění 2026-12-17): některý z bodů cesty od `from_i` do
## předposledního leží vodorovně dál než `min_offset` m od úsečky `pos` → konec cesty. Navmesh cestu
## zakřiví kolem rohu překážky i tehdy, když paprsek pohledu roh těsně mine.
static func path_bends(pos: Vector3, path: PackedVector3Array, from_i: int, min_offset: float) -> bool:
	if path.size() - from_i < 2:
		return false
	var a := Vector2(pos.x, pos.z)
	var end := path[path.size() - 1]
	var b := Vector2(end.x, end.z)
	for i in range(maxi(from_i, 0), path.size() - 1):
		var p := Vector2(path[i].x, path[i].z)
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(closest) > min_offset:
			return true
	return false


## Smí zombie obrátit kroužení (pravidlo 83, upřesnění 2026-12-17)? Ne v CHASE, když je poslední známé
## místo hráče do `close_range` (`dist`): kolem sloupu by obrácení jen zahodilo náskok a hráč by ho
## zrcadlil. Obrací v SEARCH a v CHASE s cílem dál (zombie bloudí kolem překážky).
static func loop_reverse_allowed(chasing: bool, dist: float, close_range: float) -> bool:
	return not (chasing and close_range > 0.0 and dist <= close_range)


## Pravidlo 93: je bod cesty `corner` splněný? Zombie na `pos` je od něj vodorovně blíž než `reach`,
## nebo je roh „za ní“: překročila přímku rohem kolmou na osu úhlu mezi příchozím úsekem `prev` → `corner`
## a dalším `corner` → `next` (normála = součet obou směrů). U mírné zatáčky je to skoro kolmice na další
## úsek; u obratu o 90° a víc kolmice na další úsek splývá s příchozím úsekem, osa úhlu ne. Poslední bod
## cesty (`next` = `corner`) jen v okruhu, cíl se nepřeskakuje. Výška se nepočítá.
static func waypoint_passed(pos: Vector3, prev: Vector3, corner: Vector3, next: Vector3, reach: float) -> bool:
	var p := Vector2(pos.x, pos.z)
	var c := Vector2(corner.x, corner.z)
	if p.distance_to(c) < reach:
		return true
	var d_out := Vector2(next.x, next.z) - c
	var d_in := c - Vector2(prev.x, prev.z)
	if d_out.length() < 0.01 or d_in.length() < 0.01:
		return false
	var normal := d_in.normalized() + d_out.normalized()
	if normal.length() < 0.001:
		# Obrat přesně o 180°: osa je kolmice na úsek, za rohem = dál než roh ve směru příchodu.
		normal = d_in.normalized()
	return (p - c).dot(normal) > 0.0


## Pravidlo 93: vodorovná vzdálenost zombie na `pos` od úseku cesty `a` → `b` (m).
static func path_deviation(pos: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(pos.x, pos.z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)))


## Pravidlo 93, metrika: míří zombie na `pos` na bod cesty `waypoint`, který odškrtla před méně než
## `window` s, a je od něj vodorovně dál než `min_dist`? `ticked` = odškrtnuté body jako [x, z, čas],
## `eps` = tolerance shody bodu (m). Bez `min_dist` by se počítal i přepočet cesty těsně u rohu.
static func waypoint_return(pos: Vector3, waypoint: Vector3, ticked: PackedVector3Array, now: float,
		window: float, eps: float, min_dist: float) -> bool:
	var w := Vector2(waypoint.x, waypoint.z)
	if w.distance_to(Vector2(pos.x, pos.z)) <= min_dist:
		return false
	for t in ticked:
		if now - t.z < window and w.distance_to(Vector2(t.x, t.y)) <= eps:
			return true
	return false


## Odškrtnuté body ([x, z, čas]) mladší než `window` s a odškrtnuté od `since` (BUG-33: odhoz zásahem,
## pád, přelézání nebo změna stavu zombie staré rohy zneplatní, nová cesta přes ně není návrat).
static func prune_ticked(ticked: PackedVector3Array, now: float, window: float,
		since: float = -INF) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for t in ticked:
		if now - t.z < window and t.z >= since:
			kept.append(t)
	return kept


## Délka cesty ze středu hledání ke kandidátovi (pravidlo 14), nebo -1, když kandidát neplatí (BUG-37).
## Kandidát se zvlášť nepřichytává: konec `path` (map_get_path ho přichytí na navmesh) musí ležet do
## `snap` m od kandidáta a do `radius` m od středu `center`.
static func search_path_length(candidate: Vector3, center: Vector3, path: PackedVector3Array, snap: float,
		radius: float) -> float:
	if path.is_empty():
		return -1.0
	var end := path[path.size() - 1]
	if flat_distance(end, candidate) > snap or flat_distance(end, center) > radius + 0.01:
		return -1.0
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


## Má honička přepočítat cestu k novému cíli (BUG-37, kolo 2)? Bez cíle hned; jinak až když se cíl posunul
## o víc než `min_move` m, nebo když je cesta stará `max_age` s. Reakce na hráče se tak zpozdí nejvýš o `max_age`.
static func chase_repath_due(has_target: bool, moved: float, age: float, min_move: float, max_age: float) -> bool:
	return not has_target or moved > min_move or age >= max_age - 0.0001


## Kolik cest k bodům hledání spočítat tento snímek (BUG-37): zbylé (`pending`) rovnoměrně do snímků, které
## do `max_wait` s zbývají (snímek trvá `step` s), takže v `max_wait` jsou hotové všechny a žádný snímek nenese
## špičku. Hledající zombie hráče nevidí ani neslyší, vjem a přechod stavu jdou mimo, takže reakce na hráče se
## nezpozdí vůbec, výběr bodů nejvýš o `max_wait`.
static func search_paths_now(pending: int, waited: float, max_wait: float, step: float) -> int:
	if waited >= max_wait - 0.0001 or step <= 0.0:
		return pending
	var frames_left: int = int(floorf((max_wait - waited) / step + 0.0001)) + 1
	return mini(ceili(float(pending) / float(frames_left)), pending)


## Vzdání hledání (zivost_z_knih, bod 1): odpočet podstavu `_giveup_left`, nejníž 0.
static func giveup_step(left: float, dt: float) -> float:
	return maxf(left - dt, 0.0)


## Natočení hlavy při vzdání (0 → `sweep_rad` → 0, hladce, sinus přes celou dobu).
static func giveup_head_yaw(left: float, total: float, sweep_rad: float) -> float:
	if total <= 0.0:
		return 0.0
	var p := clampf((total - left) / total, 0.0, 1.0)
	return sweep_rad * sin(PI * p)


## Vzdání se hraje jen při vypršení hledání (zrak, hluk, chycení ho nespouští).
static func giveup_allowed(reason: int) -> bool:
	return reason == Brain.Reason.SEARCH_EXPIRED
