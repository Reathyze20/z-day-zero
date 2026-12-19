extends RefCounted
## Čistá logika procházení zombie (WANDER, milník 0.0.3b): výběr úseků mezi body zájmu (POI),
## paměť navštívených míst, tempo, rozhlížení, vyrušení vzdáleným hlukem a zaseknutí.
## Jen `static func` (náhoda přes předaný `RandomNumberGenerator`), ať jde testovat bez scény.
## Pravidla jsou v docs/design/zombie_prochazeni.md (čísla v komentářích = pravidla spec).


const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Typ POI „průchod nebo otvor“ (úzké místo); ostatní typy (`corner`, `open`) mají váhu 1.
const POI_GATE: String = "gate"
## Váha POI na okraji domácí oblasti (pravidlo 6).
const HOME_EDGE_WEIGHT: float = 0.3
## Krátkodobá paměť: kolik posledních POI si zombie pamatuje (pravidlo 5).
const MEMORY_SIZE: int = 8
## Po vyrušení mají váhu × noise_bias POI do tohoto úhlu od směru ke zdroji (pravidlo 23).
const NOISE_BIAS_HALF_ANGLE_DEG: float = 45.0
## Nejmenší úhel pohledu při rozhlížení (pravidlo 17) a jak dlouho se na pohled čeká (s).
const LOOK_MIN_ANGLE_DEG: float = 20.0
const LOOK_HOLD_MIN: float = 0.4
const LOOK_HOLD_MAX: float = 1.0
## Nad tímto úhlem ke směru cesty zombie stojí a otáčí se (pravidlo 14).
const TURN_IN_PLACE_DEG: float = 60.0
## Pauza smí přetáhnout plánovaný konec, aby dokončila pohled, nejvýš o tolik s nad
## `tune_wander_pause_max` (pravidlo 19: souvislé stání ≤ max + 2 s).
const PAUSE_OVERRUN: float = 0.5
## Pravidlo 19: souvislé stání smí být nejvýš `pause_max` + tolik s.
const STAND_RESERVE: float = 2.0
## Pod touto rychlostí (m/s) zombie „stojí“ (statistika stání, kritérium 2).
const STAND_SPEED: float = 0.2
## Rezerva na snímkování a zaokrouhlení otáčení (s).
const STAND_MARGIN: float = 0.1
## Kritérium 4 (BUG-12): v libovolných REPEAT_WINDOW po sobě jdoucích úsecích nejvýš REPEAT_MAX
## návštěv téhož POI. Zombie si proto pamatuje cíle posledních REPEAT_WINDOW - 1 úseků.
const REPEAT_WINDOW: int = 6
const REPEAT_MAX: int = 2
## Pokusů o náhradní cíl s dostatečnou délkou úseku (pravidlo 9).
const FALLBACK_TRIES: int = 12


## Novost (pravidlo 5): POI navštívený před `age` s má váhu
## floor + (1 - floor) × min(age / decay, 1). Nenavštívený (`INF`) má 1.
static func memory_factor(age: float, decay: float, floor_weight: float) -> float:
	if decay <= 0.0:
		return 1.0
	return floor_weight + (1.0 - floor_weight) * minf(age / decay, 1.0)


## Domov (pravidlo 6): lerp(1, 0,3, d / radius), za okrajem zůstává 0,3.
static func home_factor(dist_from_home: float, radius: float) -> float:
	if radius <= 0.0:
		return HOME_EDGE_WEIGHT
	return lerpf(1.0, HOME_EDGE_WEIGHT, clampf(dist_from_home / radius, 0.0, 1.0))


## Váha POI pro vážený los (pravidla 4, 5, 6, 23): typ × novost × domov × směr hluku.
## `params`: gate_bonus, memory_decay, memory_floor, wander_radius, volitelně bias (násobek, výchozí 1).
## `age_since_visit` = s od návštěvy, `INF` když v paměti není.
static func poi_weight(poi_type: String, age_since_visit: float, dist_from_home: float, params: Dictionary) -> float:
	var type_w: float = float(params["gate_bonus"]) if poi_type == POI_GATE else 1.0
	var novelty := memory_factor(age_since_visit, float(params["memory_decay"]), float(params["memory_floor"]))
	var home := home_factor(dist_from_home, float(params["wander_radius"]))
	var bias: float = float(params.get("bias", 1.0))
	return type_w * novelty * home * bias


## Zapíše návštěvu POI `poi` v čase `now` (s) do paměti; vrací novou paměť (nejnovější na konci,
## nejvýš MEMORY_SIZE záznamů {"id", "t"}). Opakovaná návštěva záznam přesune, nezdvojí.
static func memory_visit(memory: Array[Dictionary], poi: int, now: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in memory:
		if int(entry["id"]) != poi:
			result.append(entry)
	result.append({"id": poi, "t": now})
	while result.size() > MEMORY_SIZE:
		result.pop_front()
	return result


## Kolik s uplynulo od návštěvy POI; `INF`, když v paměti není.
static func memory_age(memory: Array[Dictionary], poi: int, now: float) -> float:
	for entry in memory:
		if int(entry["id"]) == poi:
			return now - float(entry["t"])
	return INF


## Vážený los (pravidlo 4): index podle vah, -1 když žádná váha není kladná.
static func pick_poi(weights: Array[float], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for w in weights:
		total += maxf(w, 0.0)
	if total <= 0.0:
		return -1
	var roll := rng.randf() * total
	var last_positive := -1
	for i in weights.size():
		var w := maxf(weights[i], 0.0)
		if w <= 0.0:
			continue
		last_positive = i
		if roll < w:
			return i
		roll -= w
	return last_positive


## Je POI kandidátem úseku (pravidla 2, 3)? `leg_length` (délka cesty) < 0 = nedosažitelný.
## `params`: leg_min, leg_max, wander_radius, arrive_distance.
static func is_candidate(leg_length: float, dist_from_home: float, dist_from_zombie: float,
		blocked: bool, params: Dictionary) -> bool:
	if blocked or leg_length < 0.0:
		return false
	if dist_from_zombie <= float(params["arrive_distance"]):
		return false
	if leg_length < float(params["leg_min"]) or leg_length > float(params["leg_max"]):
		return false
	return dist_from_home <= float(params["wander_radius"])


## Leží `poi` (při pohledu z `from`) do `half_angle_rad` od směru k `toward`? Vodorovně (pravidlo 23).
static func in_direction(from: Vector3, poi: Vector3, toward: Vector3, half_angle_rad: float) -> bool:
	var a := Vector2(poi.x - from.x, poi.z - from.z)
	var b := Vector2(toward.x - from.x, toward.z - from.z)
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return false
	return absf(a.angle_to(b)) <= half_angle_rad


## Výběr dalšího úseku (pravidla 2-7, 23). Vrací {"index": int (-1 = žádný kandidát), "backtrack": bool}.
## `ctx`: positions (Array[Vector3]), types (Array[String]), path_lengths (Array[float], < 0 = nedosažitelný),
## blocked (Array[bool]), zombie_pos, home, memory, now, prev_poi, last_backtrack, bias_active, bias_toward,
## volitelně recent (Array[int], cíle posledních úseků, viz `recent_after_visit`).
## `params`: leg_min, leg_max, wander_radius, arrive_distance, gate_bonus, memory_decay, memory_floor,
## backtrack_chance, noise_bias.
static func choose_leg(ctx: Dictionary, params: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var positions: Array[Vector3] = ctx["positions"]
	var types: Array[String] = ctx["types"]
	var lengths: Array[float] = ctx["path_lengths"]
	var blocked: Array[bool] = ctx["blocked"]
	var memory: Array[Dictionary] = ctx["memory"]
	var zombie_pos: Vector3 = ctx["zombie_pos"]
	var home: Vector3 = ctx["home"]
	var now: float = ctx["now"]
	var candidates: Array[int] = []
	for i in positions.size():
		if is_candidate(lengths[i], flat_distance(home, positions[i]), flat_distance(zombie_pos, positions[i]),
				blocked[i], params):
			candidates.append(i)
	if candidates.is_empty():
		return {"index": -1, "backtrack": false}
	# Kritérium 4: bez třetí návštěvy v okně 6 úseků; když by nezbyl nikdo, pravidlo se vynechá.
	var recent: Array[int] = []
	recent.assign(ctx.get("recent", []))
	var fresh: Array[int] = []
	for i in candidates:
		if recent.count(i) < REPEAT_MAX:
			fresh.append(i)
	if not fresh.is_empty():
		candidates = fresh
	# Návrat (pravidlo 7): na předchozí POI, novost se ignoruje, ne dvakrát po sobě.
	var prev: int = ctx["prev_poi"]
	if not bool(ctx["last_backtrack"]) and prev in candidates \
			and rng.randf() < float(params["backtrack_chance"]):
		return {"index": prev, "backtrack": true}
	var weights: Array[float] = []
	var half := deg_to_rad(NOISE_BIAS_HALF_ANGLE_DEG)
	for i in candidates:
		var p := params.duplicate()
		var biased: bool = bool(ctx["bias_active"]) and in_direction(zombie_pos, positions[i], ctx["bias_toward"], half)
		p["bias"] = float(params["noise_bias"]) if biased else 1.0
		weights.append(poi_weight(types[i], memory_age(memory, i, now), flat_distance(home, positions[i]), p))
	var picked := pick_poi(weights, rng)
	if picked < 0:
		return {"index": -1, "backtrack": false}
	return {"index": candidates[picked], "backtrack": false}


## Cíle posledních REPEAT_WINDOW - 1 úseků po návštěvě `poi` (kritérium 4).
static func recent_after_visit(recent: Array[int], poi: int) -> Array[int]:
	var out: Array[int] = recent.duplicate()
	out.append(poi)
	while out.size() > REPEAT_WINDOW - 1:
		out.pop_front()
	return out


## Rychlost úseku (pravidlo 11): base × (1 + náhoda z ±variation), losuje se na začátku úseku.
static func leg_speed(base: float, variation: float, rng: RandomNumberGenerator) -> float:
	return base * (1.0 + rng.randf_range(-variation, variation))


## Nejvyšší možná rychlost procházení (pravidlo 12); musí být pod rychlostí šetření.
static func max_leg_speed(base: float, variation: float) -> float:
	return base * (1.0 + variation)


## Kolik pohledů má pauza (pravidlo 17): 1-3, u průchodu a otvoru 2-3.
static func look_count(is_gate: bool, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(2 if is_gate else 1, 3)


## Pohledy pauzy (pravidlo 17): odchylky od směru těla na začátku pauzy (rad), každá náhodně
## LOOK_MIN_ANGLE_DEG až `max_angle_deg`, strany se střídají (první strana náhodná).
static func look_sequence(rng: RandomNumberGenerator, count: int, max_angle_deg: float) -> Array[float]:
	var result: Array[float] = []
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var top := maxf(max_angle_deg, LOOK_MIN_ANGLE_DEG)
	for i in count:
		result.append(deg_to_rad(rng.randf_range(LOOK_MIN_ANGLE_DEG, top)) * side)
		side = -side
	return result


## Zaseknutí (pravidlo 25): za okno `tune_stuck_time` urazila méně než `min_move` m.
## Měří se posun, ne rychlost (při kolizi se zdí zůstává rychlost nenulová).
static func is_stuck(window_displacement: float, min_move: float) -> bool:
	return window_displacement < min_move


## Je hluk dost silný na vzdálené otočení (BUG-16 kolo 2, 0.0.3d)? Rozhoduje původní poloměr
## hluku, ne vzdálenost: krok plížení (2 m) zombii mimo slyšení neotočí, chůze a sprint ano.
## `min_radius` 0 = každý hluk jako v 0.0.3b.
static func glance_noise(noise_radius: float, min_radius: float) -> bool:
	return noise_radius >= min_radius


## Vzdálený hluk (pravidlo 20): zombie ho neslyší (vzdálenost > efektivní poloměr po tlumení),
## ale je do efektivní poloměr × `factor`. Faktor 1 funkci vypne.
static func distant_noise(distance: float, effective_radius: float, factor: float) -> bool:
	if effective_radius <= 0.0 or factor <= 1.0:
		return false
	return distance > effective_radius and distance <= effective_radius * factor


## Je úhel ke směru cesty tak velký, že má zombie stát a otočit se (pravidlo 14)?
static func must_turn_in_place(angle_diff: float) -> bool:
	return absf(angle_diff) > deg_to_rad(TURN_IN_PLACE_DEG)


## Kam má mířit hlava vůči tělu (pravidlo 18): k pohledu, nejvýš ±`head_max`; zbytek dotočí tělo.
static func head_target(body_yaw: float, look_yaw: float, head_max: float) -> float:
	return clampf(angle_difference(body_yaw, look_yaw), -head_max, head_max)


## Domov procházení po startu nebo aktivaci (BUG-8): pevný domov úrovně (střed arény, později zóna
## města), jinak místo, kde zombie začíná.
static func wander_home(start: Vector3, fixed: bool, fixed_home: Vector3) -> Vector3:
	return fixed_home if fixed else start


## Je pauza u cíle hotová (pravidla 16, 17, 19)? Po plánovaném čase skončí, až dokončí rozběhnutý
## pohled; nejpozději v `hard_cap` s (viz `pause_hard_cap`).
static func pause_done(elapsed: float, planned: float, look_in_progress: bool, hard_cap: float) -> bool:
	if elapsed >= hard_cap:
		return true
	return elapsed >= planned and not look_in_progress


## Nejhorší stání, které po pauze ještě přijde (BUG-11): otočení na místě ze 180° pod práh
## TURN_IN_PLACE_DEG rychlostí `turn_speed` (rad/s) a rozjezd nad STAND_SPEED se zrychlením `accel`.
static func stand_overhead(turn_speed: float, accel: float) -> float:
	var turn := (PI - deg_to_rad(TURN_IN_PLACE_DEG)) / maxf(turn_speed, 0.01)
	return turn + STAND_SPEED / maxf(accel, 0.01) + STAND_MARGIN


## Tvrdý strop pauzy (pravidlo 19): nejvýš `pause_max` + PAUSE_OVERRUN a tak, aby pauza i s otočením
## a rozjezdem nepřesáhla `pause_max` + STAND_RESERVE. Při pomalém otáčení se pauza zkrátí.
static func pause_hard_cap(pause_max: float, turn_speed: float, accel: float) -> float:
	var budget := pause_max + STAND_RESERVE - stand_overhead(turn_speed, accel)
	return maxf(minf(pause_max + PAUSE_OVERRUN, budget), 0.0)


## Vodorovná délka cesty po navmesh (pravidlo 2); prázdná cesta = -1 (nedosažitelný cíl).
static func path_length(path: PackedVector3Array) -> float:
	if path.is_empty():
		return -1.0
	var total := 0.0
	for i in range(1, path.size()):
		total += flat_distance(path[i - 1], path[i])
	return total


## Kde na cestě zombie je: nejbližší bod na segmentech `from_seg` .. `from_seg` + 2 (jen dopředu,
## aby seříznutý roh posunul zombie na další segment). Vrací {"seg", "t", "remaining"} (remaining =
## vodorovné metry po cestě od tohoto bodu do konce).
static func path_progress(path: PackedVector3Array, from_seg: int, pos: Vector3) -> Dictionary:
	if path.size() < 2:
		var rest := flat_distance(pos, path[0]) if path.size() == 1 else 0.0
		return {"seg": 0, "t": 1.0, "remaining": rest}
	var last_seg := path.size() - 2
	var first := clampi(from_seg, 0, last_seg)
	var best_seg := first
	var best_t := 0.0
	var best_d := INF
	for k in range(first, mini(first + 2, last_seg) + 1):
		var t := _segment_t(path[k], path[k + 1], pos)
		var a := Vector2(path[k].x, path[k].z)
		var b := Vector2(path[k + 1].x, path[k + 1].z)
		var d := a.lerp(b, t).distance_to(Vector2(pos.x, pos.z))
		if d <= best_d:
			best_d = d
			best_seg = k
			best_t = t
	var remaining := (1.0 - best_t) * flat_distance(path[best_seg], path[best_seg + 1])
	for k in range(best_seg + 1, last_seg + 1):
		remaining += flat_distance(path[k], path[k + 1])
	return {"seg": best_seg, "t": best_t, "remaining": remaining}


## Předhled (pravidlo 14): bod `distance` m dál po cestě od místa z `path_progress`. Zombie míří
## na něj, ne na další roh, takže rohy cesty se zaoblí. Za koncem cesty vrací její konec.
static func path_carrot(path: PackedVector3Array, progress: Dictionary, distance: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	if path.size() == 1:
		return path[0]
	var seg: int = progress["seg"]
	var t: float = progress["t"]
	var left := distance
	var from := path[seg].lerp(path[seg + 1], t)
	for k in range(seg, path.size() - 1):
		var to := path[k + 1]
		var seg_len := flat_distance(from, to)
		if seg_len >= left and seg_len > 0.0:
			return from.lerp(to, left / seg_len)
		left -= seg_len
		from = to
	return path[path.size() - 1]


## Fronta cest (sireni.md Výkon, `tune_paths_per_frame`, BUG-37): `map_get_path` na navmeshi města stojí ~0,7 ms,
## úsek bloudění se ptá na cestu ke každému POI zóny. Všechny zombie dohromady smí za fyzikální snímek nejvýš
## `budget` dotazů; `slot_frame`/`used` = snímek a počet dotazů, které v něm už padly. Vrátí {granted, frame, used};
## zbytek se dopočítá v dalších snímcích. `budget` <= 0 = bez omezení (scény bez šíření).
static func take_path_slots(frame: int, slot_frame: int, used: int, budget: int, want: int) -> Dictionary:
	if frame != slot_frame:
		used = 0
	var granted: int = want if budget <= 0 else clampi(budget - used, 0, want)
	return {"granted": granted, "frame": frame, "used": used + granted}


## Náhradní cíl bez POI (pravidlo 9): bod v kruhu `radius` kolem `home` (původní
## `pick_wander_target`), aspoň `min_leg` m od `from`. Když se to nepovede na FALLBACK_TRIES pokusů,
## vrátí nejvzdálenější nalezený bod (zombie se nikdy nezasekne bez cíle).
static func pick_fallback_target(home: Vector3, radius: float, from: Vector3, min_leg: float,
		rng: RandomNumberGenerator) -> Vector3:
	var best := home
	var best_d := -1.0
	for i in FALLBACK_TRIES:
		var p := Brain.pick_wander_target(home, radius, rng)
		var d := flat_distance(from, p)
		if d >= min_leg:
			return p
		if d > best_d:
			best_d = d
			best = p
	return best


## Nejbližší POI po cestě (pravidlo 10, první úsek po SEARCH): dosažitelný, nezablokovaný a zombie
## u něj nestojí; délka úseku a domov se neřeší. -1, když žádný není.
static func nearest_poi(path_lengths: Array[float], here_dists: Array[float], blocked: Array[bool],
		arrive_distance: float) -> int:
	var best := -1
	var best_len := INF
	for i in path_lengths.size():
		if blocked[i] or path_lengths[i] < 0.0 or here_dists[i] <= arrive_distance:
			continue
		if path_lengths[i] < best_len:
			best_len = path_lengths[i]
			best = i
	return best


## Oktant směru pro statistiku (kritérium 4): 0 = -Z (sever), 2 = +X, 4 = +Z, 6 = -X.
static func octant(dir: Vector3) -> int:
	var angle := atan2(dir.x, -dir.z)  # 0 = -Z, kladně po směru hodinových ručiček shora
	return posmod(int(round(angle / (TAU / 8.0))), 8)


## Sektor arény 3 × 3 pro statistiku pokrytí (kritérium 1): 0 = SZ roh (-X, -Z), 8 = JV roh.
static func sector(pos: Vector3, arena_half: float) -> int:
	var cell := arena_half * 2.0 / 3.0
	var col := clampi(int(floor((pos.x + arena_half) / cell)), 0, 2)
	var row := clampi(int(floor((pos.z + arena_half) / cell)), 0, 2)
	return row * 3 + col


## Parametr t (0..1) nejbližšího bodu úsečky a-b k `pos`, vodorovně.
static func _segment_t(a: Vector3, b: Vector3, pos: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return 1.0
	return clampf(Vector2(pos.x - a.x, pos.z - a.z).dot(ab) / len_sq, 0.0, 1.0)


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Město 0.0.4b, pravidlo 31: patří POI se zónou `poi_zone` do domova zombie `home_zone`?
## Prázdná zóna domova (aréna, hřiště) bere všechna POI.
static func poi_in_home_zone(poi_zone: StringName, home_zone: StringName) -> bool:
	return home_zone == &"" or poi_zone == home_zone
