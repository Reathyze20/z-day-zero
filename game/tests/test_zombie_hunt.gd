extends "res://tests/test_case.gd"
## Chytřejší honička a hledání (docs/design/zombie_honicka.md, sekce 9): předpověď, krátká stopa,
## strana u překážky, body hledání, naslouchání, dohledávání a testy pilíře 2.

const Hunt := preload("res://scripts/zombie/hunt_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
## Krok mřížky simulace úkrytů (m).
const GRID_CELL: float = 0.25


func _rng(seed_value: int = 4242) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_predict_target_leads_moving_player_and_caps_lead() -> void:
	var p := Vector3(10.0, 0.0, 0.0)
	var v := Vector3(0.0, 0.0, 3.5)
	assert_vec_almost_eq(Hunt.predict_target(p, Vector3.ZERO, Vector3.ZERO, 4.5, 0.5), p, 0.0001,
		"stojící hráč = jeho pozice")
	assert_vec_almost_eq(Hunt.predict_target(p, v, Vector3.ZERO, 4.5, 0.5), p + v * 0.5, 0.0001,
		"zdálky plný předstih 0,5 s")
	var near := Vector3(9.0, 0.0, 0.0)
	assert_vec_almost_eq(Hunt.predict_target(p, v, near, 4.5, 0.5), p + v * (1.0 / 4.5), 0.0001,
		"zblízka t = d / rychlost")
	assert_vec_almost_eq(Hunt.predict_target(p, Vector3(0.0, 2.0, 3.5), Vector3.ZERO, 4.5, 0.5), p + v * 0.5,
		0.0001, "jen vodorovná rychlost")
	assert_vec_almost_eq(Hunt.predict_target(p, v, Vector3.ZERO, 4.5, 0.0), p, 0.0001, "předstih 0 = pozice")


func test_track_not_allowed_at_barrier_without_sight() -> void:
	assert_true(not Hunt.track_allowed_at_barrier(true, false), "u otvoru bez zraku se nesleduje")
	assert_true(Hunt.track_allowed_at_barrier(true, true), "vidí hráče oknem: běžná honička")
	assert_true(Hunt.track_allowed_at_barrier(false, false), "venku stopa platí dál")
	assert_true(Hunt.track_allowed_at_barrier(false, true), "venku vidí")


func test_can_track_only_shortly_and_close_by_navmesh() -> void:
	assert_true(Hunt.can_track(0.0, 2.0, 1.5, 5.0, false), "hned po ztrátě zblízka")
	assert_true(Hunt.can_track(1.4, 5.0, 1.5, 5.0, false), "na hraně času i poloměru")
	assert_true(not Hunt.can_track(1.6, 2.0, 1.5, 5.0, false), "po track_time konec")
	assert_true(not Hunt.can_track(0.2, 5.1, 1.5, 5.0, false), "nad poloměrem po navmesh")
	assert_true(not Hunt.can_track(0.2, INF, 1.5, 5.0, false), "cesta neexistuje")
	assert_true(not Hunt.can_track(0.2, -1.0, 1.5, 5.0, false), "prázdná cesta (-1) neexistuje")
	assert_true(not Hunt.can_track(0.2, 2.0, 1.5, 5.0, true), "omámená po chycení")
	assert_true(not Hunt.can_track(0.0, 2.0, 0.0, 5.0, false), "track_time 0 = chování jako dřív")


## Pilíř 2 (pravidla 24 a 26): hráč za zdí vzdušně 1 m, ale cesta po navmesh 12 m, sledovaný není.
func test_pillar_no_track_behind_wall_with_long_detour() -> void:
	var air := 1.0
	var path := 12.0
	assert_true(air < 5.0, "vzdušně by byl v poloměru")
	assert_true(not Hunt.can_track(0.1, path, 1.5, 5.0, false), "rozhoduje cesta po navmesh")


func test_search_dir_from_escape_then_from_zombie_then_none() -> void:
	var center := Vector3(5.0, 0.0, 0.0)
	assert_vec_almost_eq(Hunt.search_dir(Vector3(0.0, 0.3, 2.0), Vector3.ZERO, center, 1.0), Vector3(0.0, 0.0, 1.0),
		0.0001, "směr útěku, vodorovně a normalizovaný")
	assert_vec_almost_eq(Hunt.search_dir(Vector3.ZERO, Vector3.ZERO, center, 1.0), Vector3(1.0, 0.0, 0.0), 0.0001,
		"jen slyšela: od zombie ke středu")
	assert_vec_almost_eq(Hunt.search_dir(Vector3.ZERO, Vector3(4.5, 0.0, 0.0), center, 1.0), Vector3.ZERO, 0.0001,
		"stojí ve středu (po chycení): směr není")


func test_search_candidates_are_eight_within_radius_first_in_direction() -> void:
	var center := Vector3(2.0, 0.1, -3.0)
	var dir := Vector3(1.0, 0.0, 0.0)
	var c := Hunt.search_candidates(center, dir, 5.0, 4.0, _rng())
	assert_eq(c.size(), 8, "8 směrů")
	assert_vec_almost_eq(c[0], center + dir * 4.0, 0.0001, "první 4 m ve směru útěku")
	for p in c:
		assert_true(Hunt.flat_distance(p, center) <= 5.0 + 0.0001, "do poloměru: %s" % p)
		assert_almost_eq(p.y, center.y, 0.0001, "výška středu")
	var far := Hunt.search_candidates(center, dir, 5.0, 8.0, _rng())
	assert_true(Hunt.flat_distance(far[0], center) <= 5.0 + 0.0001, "extrapolace delší než poloměr se zkrátí")
	var again := Hunt.search_candidates(center, dir, 5.0, 4.0, _rng())
	assert_eq(again, c, "stejné semínko = stejné body")
	# Úhly kolem směru: ±45°, ±90°, ±135°, 180° (s malou odchylkou), takže pokrývají celé okolí.
	var octants := {}
	for p in c:
		var a := atan2(p.z - center.z, p.x - center.x)
		octants[posmod(roundi(a / (PI / 4.0)), 8)] = true
	assert_eq(octants.size(), 8, "každý z 8 směrů jednou")


func test_search_candidates_without_direction_are_even_around_center() -> void:
	var center := Vector3.ZERO
	var c := Hunt.search_candidates(center, Vector3.ZERO, 5.0, 4.0, _rng(7))
	assert_eq(c.size(), 8, "8 směrů")
	var angles: Array[float] = []
	for p in c:
		assert_true(Hunt.flat_distance(p, center) <= 5.0 + 0.0001, "do poloměru")
		angles.append(fposmod(atan2(p.z, p.x), TAU))
	angles.sort()
	for i in angles.size():
		var gap := fposmod(angles[(i + 1) % angles.size()] - angles[i], TAU)
		assert_true(gap > deg_to_rad(20.0) and gap < deg_to_rad(70.0), "rovnoměrně, mezera %.0f°" % rad_to_deg(gap))


func _lengths(n: int, value: float = 4.0) -> Array[float]:
	var result: Array[float] = []
	for i in n:
		result.append(value)
	return result


func _in_cone(center: Vector3, p: Vector3, dir: Vector3, cone_deg: float) -> bool:
	var to := Vector2(p.x - center.x, p.z - center.z)
	return absf(Vector2(dir.x, dir.z).angle_to(to)) <= deg_to_rad(cone_deg) + 0.0001


func test_pick_search_points_prefers_escape_direction_and_keeps_spacing() -> void:
	var center := Vector3.ZERO
	var dir := Vector3(1.0, 0.0, 0.0)
	var c := Hunt.search_candidates(center, dir, 5.0, 4.0, _rng())
	var picked := Hunt.pick_search_points(center, c, _lengths(c.size()), 8.0, 4, dir, 60.0)
	assert_eq(picked.size(), 4, "4 body")
	assert_eq(picked[0], 0, "první bod ve směru útěku")
	var in_cone := 0
	for i in picked:
		if _in_cone(center, c[i], dir, 60.0):
			in_cone += 1
	assert_true(in_cone >= 2, "aspoň polovina do ±60°, bylo %d" % in_cone)
	for a in picked.size():
		for b in range(a + 1, picked.size()):
			assert_true(Hunt.flat_distance(c[picked[a]], c[picked[b]]) >= 2.0, "body aspoň 2 m od sebe")
	# Pořadí: vždy nejbližší nenavštívený.
	for k in range(1, picked.size() - 1):
		var prev := c[picked[k - 1]]
		for later in range(k + 1, picked.size()):
			assert_true(Hunt.flat_distance(prev, c[picked[k]]) <= Hunt.flat_distance(prev, c[picked[later]]) + 0.0001,
				"pořadí nejbližší další")


func test_pick_search_points_drops_unreachable_and_long_detours() -> void:
	var center := Vector3.ZERO
	var dir := Vector3(1.0, 0.0, 0.0)
	var c := Hunt.search_candidates(center, dir, 5.0, 4.0, _rng())
	var lengths := _lengths(c.size())
	lengths[0] = -1.0  # ve směru útěku je zeď
	lengths[1] = 12.0  # za zdí s dlouhou obchůzkou
	lengths[5] = -1.0
	var picked := Hunt.pick_search_points(center, c, lengths, 8.0, 4, dir, 60.0)
	assert_true(not picked.has(0) and not picked.has(1) and not picked.has(5), "nedosažitelné a nad path_max vypadnou")
	assert_eq(picked[0], 2, "první = nejbližší dosažitelný do ±cone místo ve směru")
	var few := _lengths(c.size(), -1.0)
	few[3] = 3.0
	assert_eq(Hunt.pick_search_points(center, c, few, 8.0, 4, dir, 60.0), [3] as Array[int],
		"když je dosažitelný jen jeden, je jen jeden")
	assert_eq(Hunt.pick_search_points(center, c, _lengths(c.size(), -1.0), 8.0, 4, dir, 60.0), [] as Array[int],
		"nic dosažitelného = žádné body")


func test_pick_search_points_without_direction_spread_evenly() -> void:
	var center := Vector3.ZERO
	var c := Hunt.search_candidates(center, Vector3.ZERO, 5.0, 4.0, _rng(7))
	var picked := Hunt.pick_search_points(center, c, _lengths(c.size()), 8.0, 4, Vector3.ZERO, 60.0)
	assert_eq(picked.size(), 4, "4 body")
	var angles: Array[float] = []
	for i in picked:
		angles.append(fposmod(atan2(c[i].z, c[i].x), TAU))
	angles.sort()
	for i in angles.size():
		var gap := fposmod(angles[(i + 1) % angles.size()] - angles[i], TAU)
		assert_true(gap > deg_to_rad(55.0), "rovnoměrně kolem středu, mezera %.0f°" % rad_to_deg(gap))


func test_pick_search_points_close_candidates_not_both() -> void:
	var center := Vector3.ZERO
	var c: Array[Vector3] = [Vector3(4.0, 0.0, 0.0), Vector3(4.0, 0.0, 1.0), Vector3(-4.0, 0.0, 0.0)]
	var picked := Hunt.pick_search_points(center, c, _lengths(3), 8.0, 3, Vector3(1.0, 0.0, 0.0), 60.0)
	assert_eq(picked, [0, 2] as Array[int], "bod 1 m od prvního vypadne")


func test_hearing_factor_boosted_only_while_listening_and_not_dazed() -> void:
	assert_almost_eq(Hunt.hearing_factor(1.0, false, 1.5, false), 1.0, 0.0001, "bez naslouchání beze změny")
	assert_almost_eq(Hunt.hearing_factor(1.0, true, 1.5, false), 1.5, 0.0001, "naslouchání ×1,5")
	assert_almost_eq(Hunt.hearing_factor(1.2, true, 1.5, false), 1.8, 0.0001, "násobí základ")
	assert_almost_eq(Hunt.hearing_factor(1.0, true, 1.5, true), 1.0, 0.0001, "omámená: bez zesílení")


## Pilíř 2 (pravidla 17 a 25): stání (hluk 0) neuslyší nikdy, ani při naslouchání; plížení za zdí
## při naslouchání jen do 2 × 1,5 × 0,5 = 1,5 m (výchozí hodnoty).
func test_pillar_listening_never_hears_standing_and_sneak_behind_wall_only_close() -> void:
	const Footsteps := preload("res://scripts/player/footsteps.gd")
	const Stamina := preload("res://scripts/player/stamina.gd")
	var ear := Vector3.ZERO
	var listening := Hunt.hearing_factor(1.0, true, 1.5, false)
	var stand := Footsteps.radius(Stamina.Mode.IDLE)
	assert_almost_eq(stand, 0.0, 0.0001, "stání nedělá hluk")
	assert_true(not Brain.can_hear(ear, Vector3(0.1, 0.0, 0.0), stand, listening, false, 0.5),
		"stojícího neuslyší ani 0,1 m od sebe")
	var sneak := Footsteps.radius(Stamina.Mode.SNEAK)
	assert_true(Brain.can_hear(ear, Vector3(1.5, 0.0, 0.0), sneak, listening, true, 0.5), "plížení za zdí 1,5 m ano")
	assert_true(not Brain.can_hear(ear, Vector3(1.6, 0.0, 0.0), sneak, listening, true, 0.5), "plížení za zdí 1,6 m ne")


func test_home_radius_lingers_then_returns_to_wander_radius() -> void:
	assert_almost_eq(Hunt.home_radius(30.0, 10.0, 20.0), 10.0, 0.0001, "dohledávání: menší oblast")
	assert_almost_eq(Hunt.home_radius(0.1, 10.0, 20.0), 10.0, 0.0001, "do posledního okamžiku")
	assert_almost_eq(Hunt.home_radius(0.0, 10.0, 20.0), 20.0, 0.0001, "pak běžné procházení")


func test_listen_looks_start_in_escape_direction() -> void:
	var offsets: Array[float] = [0.8, -1.0]
	var looks := Hunt.listen_looks(1.0, true, 3.0, offsets)
	assert_eq(looks.size(), 2, "1–2 pohledy (tady 2)")
	assert_almost_eq(looks[0], 1.0, 0.0001, "první pohled ve směru útěku")
	assert_almost_eq(looks[1], 0.0, 0.0001, "další od směru útěku o odchylku")
	var no_dir := Hunt.listen_looks(0.0, false, 3.0, offsets)
	assert_almost_eq(no_dir[0], 3.8, 0.0001, "bez směru od natočení těla")
	assert_almost_eq(no_dir[1], 2.0, 0.0001, "bez směru od natočení těla")
	assert_eq(Hunt.listen_looks(1.0, true, 3.0, [] as Array[float]), [1.0] as Array[float], "aspoň pohled ve směru")


## BUG-23: bez směru útěku se zombie na bodě aspoň jednou podívá zpět ke středu hledání.
func test_center_look_added_without_escape_direction() -> void:
	var looks: Array[float] = [3.8]
	# Bod 3 m na +X od středu: ke středu je směr −X, tedy yaw atan2(1, 0) = PI/2.
	var out := Hunt.with_center_look(looks, Vector3(3, 0, 0), Vector3.ZERO, 3.8, 0.5)
	assert_eq(out.size(), 2, "pohled ke středu navíc")
	assert_almost_eq(out[0], 3.8, 0.0001, "původní pohled zůstává první")
	assert_almost_eq(out[1], PI / 2.0, 0.0001, "poslední pohled ke středu")
	var at_center := Hunt.with_center_look(looks, Vector3(0.2, 0, 0), Vector3.ZERO, 1.0, 0.5)
	assert_almost_eq(at_center[1], 1.0 + PI, 0.0001, "ve středu se otočí zpět (za záda)")
	assert_eq(looks.size(), 1, "vstup se nemění")


func test_noise_velocity_from_two_steps_capped_and_only_close_in_time() -> void:
	var v := Hunt.noise_velocity(Vector3(0.0, 0.0, 0.0), 1.0, Vector3(3.0, 0.5, 4.0), 2.0, 1.0, 7.0)
	assert_vec_almost_eq(v, Vector3(3.0, 0.0, 4.0), 0.0001, "rychlost z posunu kroků (vodorovně)")
	var fast := Hunt.noise_velocity(Vector3.ZERO, 0.0, Vector3(5.0, 0.0, 0.0), 0.5, 1.0, 7.0)
	assert_vec_almost_eq(fast, Vector3(7.0, 0.0, 0.0), 0.0001, "nejvýš 7 m/s")
	assert_vec_almost_eq(Hunt.noise_velocity(Vector3.ZERO, 0.0, Vector3(1.0, 0.0, 0.0), 1.5, 1.0, 7.0),
		Vector3.ZERO, 0.0001, "kroky s odstupem nad 1 s neplatí")
	assert_vec_almost_eq(Hunt.noise_velocity(Vector3.ZERO, 2.0, Vector3(1.0, 0.0, 0.0), 2.0, 1.0, 7.0),
		Vector3.ZERO, 0.0001, "stejný čas = bez odhadu")


## Nález z playtestu 2026-12-16 15:55: zombie po chycení stojí u hráče a hluk úderů a kroků ji
## přepíná SEARCH ↔ INVESTIGATE až 6× za sekundu. Hluk v každém druhém kroku po 0,05 s a „došla“ hned:
## během 1 s nejvýš 2 přechody (minimální doba ve stavu `tune_state_min_time` 0,5 s).
func test_search_investigate_do_not_flicker_on_close_noise() -> void:
	var state: int = Brain.State.SEARCH
	var in_state := 0.0
	var changes := 0
	var dt := 0.05
	for i in 20:
		var inputs := Hunt.settle_inputs(state, in_state, 0.5, i % 2 == 0, true)
		var next: int = Brain.next_state(state, {
			"sees_target": false, "heard_noise": inputs["heard"], "notice_progress": 0.0, "notice_time": 0.35,
			"lost_time": 0.0, "lose_sight_time": 2.5, "search_time_left": 10.0, "arrived": inputs["arrived"],
			"distance_to_target": INF, "attack_distance": 1.0, "attack_time_left": 0.0})["state"]
		in_state += dt
		if next != state:
			changes += 1
			in_state = 0.0
			state = next
	assert_true(changes <= 2, "přechodů za 1 s: %d" % changes)
	var passed := Hunt.settle_inputs(Brain.State.SEARCH, 0.5, 0.5, true, true)
	assert_true(bool(passed["heard"]), "po minimální době hluk platí")
	var chase := Hunt.settle_inputs(Brain.State.CHASE, 0.0, 0.5, true, true)
	assert_true(bool(chase["heard"]) and bool(chase["arrived"]), "jiné stavy beze změny")
	var investigating := Hunt.settle_inputs(Brain.State.INVESTIGATE, 0.1, 0.5, true, true)
	assert_true(bool(investigating["heard"]), "při vyšetřování nový hluk dál přesměruje cíl")
	assert_true(not bool(investigating["arrived"]), "příchod platí až po minimální době")


## Nález z playtestu: zasažená zombie ví, kde je útočník, a přechází do CHASE hned (zapotácení ji
## dál drží na místě). Výjimky: chycení (ATTACK), vstávání po proměně (obrana 60) a smrt.
func test_hit_starts_chase_immediately() -> void:
	assert_true(Hunt.chase_on_hit(Brain.State.SEARCH, false, false), "omámená v SEARCH")
	assert_true(Hunt.chase_on_hit(Brain.State.INVESTIGATE, false, false), "vyšetřuje")
	assert_true(Hunt.chase_on_hit(Brain.State.WANDER, false, false), "nic netušící")
	assert_true(not Hunt.chase_on_hit(Brain.State.ATTACK, false, false), "drží hráče")
	assert_true(not Hunt.chase_on_hit(Brain.State.SEARCH, true, false), "vstává")
	assert_true(not Hunt.chase_on_hit(Brain.State.SEARCH, false, true), "mrtvá")


## Simulace úkrytů (spec sekce 9, P2): geometrie z `ZombieArena.WALLS`, délky cest po mřížce 0,25 m
## kolem zdí nafouknutých o 0,5 m (náhrada navmesh). Pro 3 středy hledání a 3 dobré úkryty u každého,
## 3 směry útěku a 10 semínek: z žádného bodu hledání (ani ze středu) nevede na úkryt přímá
## viditelnost do dosahu zraku a stojící hráč (hluk 0) není slyšet. Stojící hráč tak není nalezen.
func test_search_never_sees_good_hiding_spots() -> void:
	var zombie: Node = load("res://scenes/zombie/zombie.tscn").instantiate()
	var radius: float = zombie.tune_search_radius
	var first_dist: float = zombie.tune_search_extrapolate
	var path_max: float = zombie.tune_search_path_max
	var count: int = zombie.tune_search_points
	var cone: float = zombie.tune_search_cone
	var sight: float = Brain.sight_range(zombie.tune_sight_range, false, zombie.tune_sight_sneak_factor)
	var hearing: float = zombie.tune_hearing_factor * zombie.tune_listen_hearing
	var muffle: float = zombie.tune_wall_muffle
	zombie.free()
	var grid := _arena_grid()
	var cases := [
		# Za příčkou z = -4 západně od průchodu (cesta průchodem je delší než `path_max`).
		[Vector3(-2.0, 0.0, 0.0), [Vector3(-10.0, 0.0, -8.0), Vector3(-6.0, 0.0, -12.0), Vector3(-13.0, 0.0, -6.0)]],
		# Kout místnosti za východní stěnou, za autem (výška 2 m kryje zrak z 1 m) a za příčkou. Kout
		# (-5,6; 8,4) z S3 dobrý úkryt není: z bodu těsně u vnější stěny (-4,3; 3,7) je vidět otvorem.
		[Vector3(0.0, 0.0, 6.0), [Vector3(-6.0, 0.0, 3.0), Vector3(-0.5, 0.0, 12.3), Vector3(0.0, 0.0, -7.0)]],
		# Za příčkou z = -4 východně od průchodu, zombie hledá na jihu.
		[Vector3(10.0, 0.0, -8.0), [Vector3(12.0, 0.0, 0.0), Vector3(6.0, 0.0, 2.0), Vector3(14.0, 0.0, -2.0)]],
	]
	var checked := 0
	for case: Array in cases:
		var center: Vector3 = case[0]
		for hide: Vector3 in case[1]:
			var away := Vector3(hide.x - center.x, 0.0, hide.z - center.z).normalized()
			for dir: Vector3 in [Vector3.ZERO, away, -away]:
				for seed_value in range(1, 11):
					var rng := RandomNumberGenerator.new()
					rng.seed = seed_value
					var candidates := Hunt.search_candidates(center, dir, radius, first_dist, rng)
					var lengths: Array[float] = []
					for c in candidates:
						lengths.append(_grid_path_length(grid, center, c, radius))
					var points: Array[Vector3] = [center]
					for i in Hunt.pick_search_points(center, candidates, lengths, path_max, count, dir, cone):
						points.append(candidates[i])
					for p in points:
						checked += 1
						var seen := Hunt.flat_distance(p, hide) <= sight and _clear_line(p, hide)
						assert_true(not seen, "střed %s, úkryt %s, směr %s, semínko %d: vidí z %s" % [
							center, hide, dir, seed_value, p])
						assert_true(not Brain.can_hear(p, hide, 0.0, hearing, false, muffle),
							"stojící hráč (hluk 0) není slyšet ani při naslouchání")
	# Střed + v průměru aspoň 3 body hledání na pokus (ne jen středy).
	assert_true(checked >= 9 * 3 * 10 * 4, "zkontrolováno bodů: %d" % checked)


## Mřížka arény pro délky cest (vzor `test_zombie_wander._arena_path_lengths`).
func _arena_grid() -> AStarGrid2D:
	var arena := preload("res://scenes/level/zombie_arena.gd")
	var half: float = arena.HALF
	var cells := int(2.0 * half / GRID_CELL)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, cells + 1, cells + 1)
	grid.cell_size = Vector2(GRID_CELL, GRID_CELL)
	grid.offset = Vector2(-half, -half)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for gx in cells + 1:
		for gz in cells + 1:
			var x := -half + gx * GRID_CELL
			var z := -half + gz * GRID_CELL
			for w: Array in arena.WALLS:
				if absf(x - float(w[0])) < float(w[2]) * 0.5 + 0.5 and absf(z - float(w[1])) < float(w[3]) * 0.5 + 0.5:
					grid.set_point_solid(Vector2i(gx, gz))
					break
	return grid


## Délka cesty ze středu ke kandidátovi po mřížce; -1 = mimo arénu, ve zdi (navmesh by bod posunul
## dál než o toleranci), dál než `radius` nebo bez cesty (stejná pravidla jako `_begin_search_points`).
func _grid_path_length(grid: AStarGrid2D, from: Vector3, to: Vector3, radius: float) -> float:
	var half := float(grid.region.size.x - 1) * GRID_CELL * 0.5
	var a := Vector2i(roundi((from.x + half) / GRID_CELL), roundi((from.z + half) / GRID_CELL))
	var b := Vector2i(roundi((to.x + half) / GRID_CELL), roundi((to.z + half) / GRID_CELL))
	if not grid.is_in_boundsv(b) or grid.is_point_solid(b) or Hunt.flat_distance(from, to) > radius + 0.01:
		return -1.0
	var path := grid.get_point_path(a, b)
	if path.is_empty():
		return -1.0
	var length := 0.0
	for k in range(1, path.size()):
		length += path[k - 1].distance_to(path[k])
	return length


## Přímá viditelnost ve 2D: úsečka neprotne žádnou zeď arény (auta jsou 2 m vysoká, zrak je v 1 m,
## takže kryjí i ona).
func _clear_line(a: Vector3, b: Vector3) -> bool:
	var arena := preload("res://scenes/level/zombie_arena.gd")
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	for w: Array in arena.WALLS:
		var hx := float(w[2]) * 0.5
		var hz := float(w[3]) * 0.5
		var c := Vector2(float(w[0]), float(w[1]))
		var corners := [c + Vector2(-hx, -hz), c + Vector2(hx, -hz), c + Vector2(hx, hz), c + Vector2(-hx, hz)]
		if Rect2(c - Vector2(hx, hz), Vector2(2.0 * hx, 2.0 * hz)).has_point(p):
			return false
		for i in 4:
			if Geometry2D.segment_intersects_segment(p, q, corners[i], corners[(i + 1) % 4]) != null:
				return false
	return true


## Tělo a útěk, pravidlo 16: rychlost se mění nejvýš o `accel × delta` (move_toward na vektoru).
func test_steer_velocity_changes_at_most_accel_per_second() -> void:
	var v := Hunt.steer_velocity(Vector3(4.5, 0.0, 0.0), Vector3(0.0, 0.0, 4.5), 8.0, 0.1)
	assert_almost_eq((v - Vector3(4.5, 0.0, 0.0)).length(), 0.8, 0.0001)
	assert_vec_almost_eq(Hunt.steer_velocity(Vector3(4.4, 0.0, 0.0), Vector3(4.5, 0.0, 0.0), 8.0, 0.1),
		Vector3(4.5, 0.0, 0.0), 0.0001, "blízko cíle ho nepřestřelí")
	var y := Hunt.steer_velocity(Vector3(1.0, -3.0, 0.0), Vector3(2.0, 0.0, 0.0), 8.0, 1.0)
	assert_almost_eq(y.y, -3.0, 0.0001, "svislá složka (gravitace) se nemění")


## Pravidla 17 a 18: při obratu požadovaného směru o 90° zombie přestřelí v původním směru
## v² / (√2 · a): CHASE 4,5 m/s při 8 m/s² asi 1,8 m, výpad 6 m/s skoro dvakrát tolik.
func test_steer_velocity_overruns_on_90_degree_turn() -> void:
	var chase := _overrun_x(4.5, 8.0)
	assert_almost_eq(chase, 4.5 * 4.5 / (sqrt(2.0) * 8.0), 0.05)
	assert_true(chase > 1.0 and chase < 2.0, "CHASE %.2f m" % chase)
	var burst := _overrun_x(6.0, 8.0)
	assert_true(burst > chase * 1.6, "výpad přestřelí víc (%.2f m)" % burst)
	assert_true(_overrun_x(4.5, 14.0) < chase, "vyšší zrychlení = menší přestřelení")


## Jak daleko v +X dojede zombie, která běží `speed` v +X a chce náhle stejně rychle v +Z.
func _overrun_x(speed: float, accel: float) -> float:
	var dt := 1.0 / 60.0
	var v := Vector3(speed, 0.0, 0.0)
	var x := 0.0
	for i in 600:
		v = Hunt.steer_velocity(v, Vector3(0.0, 0.0, speed), accel, dt)
		if v.x <= 0.0:
			break
		x += v.x * dt
	return x


## F3 (pravidla 17 a 57): přestřelení = dráha napříč požadovaným směrem, dokud se rychlost nesrovná
## pod `Hunt.OVERRUN_ANGLE`. Při 90° obratu odpovídá dráze v původním směru.
func test_overrun_step_measures_distance_across_desired_direction() -> void:
	var dt := 1.0 / 60.0
	var v := Vector3(4.5, 0.0, 0.0)
	var desired := Vector3(0.0, 0.0, 4.5)
	var acc := 0.0
	var finished := -1.0
	for i in 600:
		v = Hunt.steer_velocity(v, desired, 8.0, dt)
		var r := Hunt.overrun_step(acc, v, desired, dt)
		acc = float(r["acc"])
		if float(r["finished"]) >= 0.0:
			finished = float(r["finished"])
			break
	assert_true(finished > 1.5 and finished < 1.85, "přestřelení %.2f m" % finished)
	var straight := Hunt.overrun_step(0.0, Vector3(4.5, 0.0, 0.0), Vector3(4.5, 0.0, 0.3), dt)
	assert_almost_eq(float(straight["acc"]), 0.0, 0.0001, "malá odchylka se nepočítá")
	assert_almost_eq(float(straight["finished"]), -1.0, 0.0001, "nic neskončilo")


## Pravidlo 87: obsluha hluku vlastní hluk zahodí hned (bez paprsku), hluk jiné zombie v CHASE taky.
## Zombie je mimo strom: kdyby obsluha došla k dosahu nebo paprsku, sáhla by na `global_position`.
func test_noise_handler_drops_own_and_zombie_noise_in_chase() -> void:
	var zombie: Node = load("res://scenes/zombie/zombie.tscn").instantiate()
	var other: Node = load("res://scenes/zombie/zombie.tscn").instantiate()
	other.add_to_group("zombie")
	zombie.call("_on_noise", Vector3(1.0, 0.0, 0.0), 10.0, zombie)
	assert_true(not zombie.get("_pending_noise_valid"), "vlastní hluk neslyší")
	zombie.set("state", Brain.State.CHASE)
	zombie.call("_on_noise", Vector3(1.0, 0.0, 0.0), 10.0, other)
	assert_true(not zombie.get("_pending_noise_valid"), "hluk zombie CHASE neudrží")
	zombie.free()
	other.free()


## Pravidlo 80: zblízka a bez zraku ostré otáčení, jinak setrvačnost CHASE (přestřelení beze změny).
func test_chase_accel_sharp_only_close_and_blind() -> void:
	assert_almost_eq(Hunt.chase_accel_now(2.0, false, 2.5, 30.0, 8.0), 30.0, 0.0001, "blízko, nevidí")
	assert_almost_eq(Hunt.chase_accel_now(2.0, true, 2.5, 30.0, 8.0), 8.0, 0.0001, "blízko, vidí")
	assert_almost_eq(Hunt.chase_accel_now(3.0, false, 2.5, 30.0, 8.0), 8.0, 0.0001, "daleko, nevidí")
	assert_almost_eq(Hunt.chase_accel_now(INF, false, 2.5, 30.0, 8.0), 8.0, 0.0001, "neví kde")
	assert_almost_eq(Hunt.chase_accel_now(1.0, false, 0.0, 30.0, 8.0), 8.0, 0.0001, "dosah 0 = vypnuto")
	assert_almost_eq(Hunt.chase_accel_now(1.0, false, 2.5, 5.0, 8.0), 8.0, 0.0001, "nikdy pomalejší než CHASE")


## Pravidlo 81: nadbíhání jen bez překážky na paprsku k předpovězenému bodu a s hráčem dál než `close_range`.
func test_lead_off_at_obstacle_or_close() -> void:
	assert_true(Hunt.lead_allowed(5.0, 2.5, false), "daleko, volno")
	assert_true(not Hunt.lead_allowed(5.0, 2.5, true), "překážka")
	assert_true(not Hunt.lead_allowed(2.4, 2.5, false), "zblízka")
	assert_true(Hunt.lead_allowed(2.4, 0.0, false), "dosah 0 = jen překážka")


const LOOP_P := {"detect_time": 4.0, "radius": 3.0}


## Projde kruh o poloměru `r` kolem `c` úhlovou rychlostí `w` (rad/s) po dobu `t` s; vrací poslední výsledek.
func _orbit(acc: Dictionary, c: Vector2, r: float, w: float, t: float) -> Dictionary:
	var dt := 1.0 / 30.0
	var res := {"acc": acc, "looped": false}
	var a := 0.0
	var time := 0.0
	while time < t:
		a += w * dt
		time += dt
		var pos := c + Vector2(cos(a), sin(a)) * r
		res = Hunt.loop_step(res["acc"], pos, -a, dt, LOOP_P)
		if res["looped"]:
			return res
	return res


## Pravidlo 83: víc než 360° otočení za `detect_time` v kruhu `radius` = kroužení; střed ≈ střed kruhu.
func test_loop_detected_when_turning_full_circle_in_place() -> void:
	var res := _orbit({}, Vector2(2.0, -9.0), 1.3, 2.5, 4.0)
	assert_true(res["looped"], "kruh 1,3 m za 2,5 s")
	assert_vec_almost_eq(Vector3(res["center"].x, 0.0, res["center"].y), Vector3(2.0, 0.0, -9.0), 0.3)
	assert_true(not _orbit({}, Vector2.ZERO, 1.3, 1.2, 4.0)["looped"], "pomalý kruh: 4 s nestačí na 360°")
	assert_true(not _orbit({}, Vector2.ZERO, 4.0, 3.0, 4.0)["looped"], "velký kruh opustí poloměr 3 m")


## Rovná chůze ani kmitání tam a zpět (součet otočení se ruší) kroužení nejsou.
func test_loop_not_detected_for_straight_or_zigzag() -> void:
	var acc := {}
	var dt := 1.0 / 30.0
	var looped := false
	for i in 120:
		var yaw := 1.5 if (i / 10) % 2 == 0 else -1.5
		var res := Hunt.loop_step(acc, Vector2(0.0, 0.01 * i), yaw, dt, LOOP_P)
		acc = res["acc"]
		looped = looped or res["looped"]
	assert_true(not looped, "kmitání se ruší")


## Směr obcházení podle polohy vůči středu a rychlosti; bod obcházení na kruhu o krok dál.
func test_orbit_dir_and_point() -> void:
	assert_eq(Hunt.orbit_dir(Vector2.ZERO, Vector2(1.0, 0.0), Vector2(0.0, 1.0)), 1, "úhel roste")
	assert_eq(Hunt.orbit_dir(Vector2.ZERO, Vector2(1.0, 0.0), Vector2(0.0, -1.0)), -1, "úhel klesá")
	var p := Hunt.orbit_point(Vector2.ZERO, Vector2(2.0, 0.0), 1, PI / 2.0, 1.0)
	assert_vec_almost_eq(Vector3(p.x, 0.0, p.y), Vector3(0.0, 0.0, 2.0), 0.001)
	var q := Hunt.orbit_point(Vector2.ZERO, Vector2(0.5, 0.0), -1, PI / 2.0, 1.0)
	assert_vec_almost_eq(Vector3(q.x, 0.0, q.y), Vector3(0.0, 0.0, -1.0), 0.001, "nejmenší poloměr")


## Pravidlo 84: od `slow_r` před cílem zpomaluje úměrně vzdálenosti k `stop_r`, nejvýš na `min_f`.
func test_arrive_factor() -> void:
	assert_almost_eq(Hunt.arrive_factor(5.0, 2.0, 0.5, 0.3), 1.0, 0.001, "daleko plná rychlost")
	assert_almost_eq(Hunt.arrive_factor(2.0, 2.0, 0.5, 0.3), 1.0, 0.001, "na hraně plná")
	assert_almost_eq(Hunt.arrive_factor(1.25, 2.0, 0.5, 0.3), 0.65, 0.001, "napůl")
	assert_almost_eq(Hunt.arrive_factor(0.5, 2.0, 0.5, 0.3), 0.3, 0.001, "u cíle nejmenší")
	assert_almost_eq(Hunt.arrive_factor(0.1, 2.0, 0.5, 0.3), 0.3, 0.001, "pod zastavením nejmenší")
	assert_almost_eq(Hunt.arrive_factor(0.3, 0.0, 0.5, 0.3), 1.0, 0.001, "slow_r 0 = vypnuto")


## Pravidlo 80 (upřesnění 2026-12-17): cesta k hráči není přímá, když některý další bod cesty navmeshe
## leží víc než `min_offset` od přímky zombie → konec cesty (roh sloupu). Volné prostranství = přímá.
func test_path_bends() -> void:
	var straight := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0.02), Vector3(3, 0, 0)])
	assert_true(not Hunt.path_bends(Vector3.ZERO, straight, 0, 0.15), "body na přímce")
	var corner := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 1), Vector3(2, 0, 0)])
	assert_true(Hunt.path_bends(Vector3.ZERO, corner, 0, 0.15), "roh 1 m stranou")
	assert_true(not Hunt.path_bends(Vector3(1, 0, 1), corner, 2, 0.15), "roh už prošla")
	assert_true(not Hunt.path_bends(Vector3.ZERO, PackedVector3Array(), 0, 0.15), "bez cesty")


## Pravidlo 83 (upřesnění 2026-12-17): v CHASE s cílem na dosah (`close_range` od posledního známého místa)
## kroužení neobrací, kolem sloupu by to hráči pomohlo. V SEARCH a dál od cíle obrací.
func test_loop_reverse_allowed() -> void:
	assert_true(not Hunt.loop_reverse_allowed(true, 2.0, 2.5), "CHASE na dosah")
	assert_true(Hunt.loop_reverse_allowed(true, 3.0, 2.5), "CHASE daleko")
	assert_true(Hunt.loop_reverse_allowed(false, 1.0, 2.5), "SEARCH")
	assert_true(Hunt.loop_reverse_allowed(true, 1.0, 0.0), "close_range 0 = vždy")


## Pravidlo 93: bod cesty se odškrtne v okruhu `reach`, nebo když je roh „za zombií“ (překročila
## přímku rohem kolmou na osu úhlu příchozího a dalšího úseku). Souřadnice [x, z].
func test_waypoint_passed() -> void:
	var prev := Vector3(0.0, 0.0, 0.0)
	var corner := Vector3(0.0, 0.0, 5.0)
	var east := Vector3(5.0, 0.0, 5.0)
	assert_true(Hunt.waypoint_passed(Vector3(0.0, 0.3, 4.5), prev, corner, east, 0.6), "v okruhu 0,6 (výška nehraje)")
	assert_true(not Hunt.waypoint_passed(Vector3(0.0, 0.0, 4.3), prev, corner, east, 0.6), "ještě před rohem")
	# Obrat 90°: přeběhla roh rovně o 1,8 m (pravidlo 17) = roh je za ní.
	assert_true(Hunt.waypoint_passed(Vector3(0.0, 0.0, 6.8), prev, corner, east, 0.6), "přeběhnutí rovně")
	assert_true(Hunt.waypoint_passed(Vector3(-0.5, 0.0, 6.0), prev, corner, east, 0.6), "přeběhnutí ven")
	assert_true(not Hunt.waypoint_passed(Vector3(0.1, 0.0, 2.0), prev, corner, east, 0.6), "boční odchylka na úseku")
	# Obrat skoro o 180° (kolem konce zdi): na začátku úseku roh splněný není, za rohem ano.
	var back := Vector3(-1.0, 0.0, 0.0)
	assert_true(not Hunt.waypoint_passed(Vector3(0.0, 0.0, 0.5), prev, corner, back, 0.6), "U: začátek")
	assert_true(Hunt.waypoint_passed(Vector3(0.0, 0.0, 5.9), prev, corner, back, 0.6), "U: za rohem")
	# Poslední bod (další není, `next` = roh): jen okruh, cíl se nepřeskočí.
	assert_true(not Hunt.waypoint_passed(Vector3(0.0, 0.0, 6.8), prev, corner, corner, 0.6), "cíl za zády")
	assert_true(Hunt.waypoint_passed(Vector3(0.0, 0.0, 5.5), prev, corner, corner, 0.6), "cíl v okruhu")


## Pravidlo 93: jak daleko je zombie od úseku cesty, po kterém jde (vodorovně, m). Nad
## `tune_path_max_distance` se cesta přepočítá z místa, kde je.
func test_path_deviation() -> void:
	var a := Vector3(0.0, 0.0, 0.0)
	var b := Vector3(0.0, 0.0, 5.0)
	assert_almost_eq(Hunt.path_deviation(Vector3(0.0, 0.4, 2.0), a, b), 0.0, 0.0001, "na úseku, výška nehraje")
	assert_almost_eq(Hunt.path_deviation(Vector3(1.2, 0.0, 2.0), a, b), 1.2, 0.0001, "bokem")
	assert_almost_eq(Hunt.path_deviation(Vector3(0.0, 0.0, 6.8), a, b), 1.8, 0.0001, "za koncem úseku")
	assert_almost_eq(Hunt.path_deviation(Vector3(0.0, 0.0, -0.5), a, b), 0.5, 0.0001, "před začátkem")
	assert_almost_eq(Hunt.path_deviation(Vector3(3.0, 0.0, 4.0), a, a), 5.0, 0.0001, "úsek nulové délky")


## Pravidlo 93, metrika bota H1: „návrat k odškrtnutému bodu“ = zombie míří na bod cesty, který
## do `window` s předtím odškrtla (záznam [x, z, čas odškrtnutí]), a je od něj dál než `min_dist`
## (přepočet cesty těsně u rohu, který ho vrátí na stejné místo, návrat není). Cíl 0.
func test_waypoint_return() -> void:
	var ticked := PackedVector3Array([Vector3(1.0, 5.0, 10.0)])
	var far := Vector3(1.0, 0.0, 7.0)
	assert_true(Hunt.waypoint_return(far, Vector3(1.1, 0.2, 5.0), ticked, 10.5, 1.0, 0.2, 0.65), "stejný roh za 0,5 s")
	assert_true(not Hunt.waypoint_return(far, Vector3(1.5, 0.0, 5.0), ticked, 10.5, 1.0, 0.2, 0.65), "jiný bod")
	assert_true(not Hunt.waypoint_return(far, Vector3(1.0, 0.0, 5.0), ticked, 11.5, 1.0, 0.2, 0.65),
		"po okně (celé kolo kolem sloupu)")
	assert_true(not Hunt.waypoint_return(Vector3(1.0, 0.0, 5.5), Vector3(1.0, 0.0, 5.0), ticked, 10.5, 1.0, 0.2, 0.65),
		"pořád u rohu (přepočet ho vrátil, zombie se nevrací)")
	var kept := Hunt.prune_ticked(PackedVector3Array([Vector3(0, 0, 9.0), Vector3(2, 2, 10.2)]), 10.5, 1.0)
	assert_eq(kept, PackedVector3Array([Vector3(2, 2, 10.2)]), "starší než okno se zahodí")


## BUG-33: rohy odškrtnuté před odhozem zásahem nebo před změnou stavu (nový druh cíle) se do návratu
## nepočítají. Zombie odhozená za minutý roh nebo hledající za sebou k němu jde legitimně novou cestou.
func test_prune_ticked_forgets_corners_before_displacement() -> void:
	var ticked := PackedVector3Array([Vector3(0, 0, 9.8), Vector3(2, 2, 10.2)])
	assert_eq(Hunt.prune_ticked(ticked, 10.5, 1.0, 10.0), PackedVector3Array([Vector3(2, 2, 10.2)]),
		"roh odškrtnutý před odhozem v 10,0 s se zapomene")
	assert_eq(Hunt.prune_ticked(ticked, 10.5, 1.0), ticked, "bez odhozu platí jen okno")


## BUG-37: cesty k bodům hledání se rozloží rovnoměrně do snímků, které do `max_wait` (0,1 s, rozhodnutí
## producenta) zbývají; v `max_wait` jsou hotové všechny a žádný snímek nenese víc, než musí.
func test_search_paths_now_spreads_until_max_wait() -> void:
	var step := 1.0 / 60.0
	assert_eq(Hunt.search_paths_now(5, 0.1, 0.1, step), 5, "po 0,1 s všechny zbylé")
	assert_eq(Hunt.search_paths_now(1, 0.0, 0.1, step), 1, "jedna zbývá, jedna se spočítá")
	assert_eq(Hunt.search_paths_now(7, 0.0, 0.1, step), 1, "7 cest, 7 snímků (6 + ten na 0,1 s)")
	assert_eq(Hunt.search_paths_now(8, 0.0, 0.1, step), 2, "8 cest, 7 snímků")
	assert_eq(Hunt.search_paths_now(6, 0.05, 0.1, step), 2, "6 cest, zbývají 4 snímky")
	var left := 8
	var waited := 0.0
	var most := 0
	while left > 0:
		var n := Hunt.search_paths_now(left, waited, 0.1, step)
		most = maxi(most, n)
		left -= n
		waited += step
	assert_true(waited <= 0.1 + step + 0.0001, "hotovo nejpozději v snímku 0,1 s")
	assert_eq(most, 2, "nejvýš 2 cesty za snímek")


## BUG-37: kandidát hledání se nepřichytává zvlášť, posoudí ho konec cesty ze středu (map_get_path konec
## přichytí na navmesh). Platí, když konec leží do `snap` m od kandidáta a do `radius` od středu.
func test_search_path_length_from_path_end() -> void:
	var center := Vector3.ZERO
	var path := PackedVector3Array([Vector3.ZERO, Vector3(3, 0, 0), Vector3(3, 0, 4)])
	assert_almost_eq(Hunt.search_path_length(Vector3(3, 0, 4.5), center, path, 1.0, 8.0), 7.0, 0.001, "dojde")
	assert_eq(Hunt.search_path_length(Vector3(3, 0, 6), center, path, 1.0, 8.0), -1.0, "konec daleko od kandidáta")
	assert_eq(Hunt.search_path_length(Vector3(3, 0, 4), center, path, 1.0, 4.5), -1.0, "konec mimo poloměr")
	assert_eq(Hunt.search_path_length(Vector3(3, 0, 4), center, PackedVector3Array(), 1.0, 8.0), -1.0, "bez cesty")


## BUG-37, kolo 2 (rozhodnutí producenta): honička přepočítá cestu, až když se cíl posune o víc než
## `min_move` (1 m), nebo když od posledního přepočtu uplynulo `max_age` (0,1 s). Bez cesty vždy.
func test_chase_repath_due_after_move_or_age() -> void:
	assert_true(Hunt.chase_repath_due(false, 0.0, 0.0, 1.0, 0.1), "bez cíle hned")
	assert_true(not Hunt.chase_repath_due(true, 0.5, 0.03, 1.0, 0.1), "malý posun a čerstvá cesta")
	assert_true(Hunt.chase_repath_due(true, 1.2, 0.0, 1.0, 0.1), "posun přes 1 m")
	assert_true(Hunt.chase_repath_due(true, 0.2, 0.1, 1.0, 0.1), "cesta stará 0,1 s")


func test_giveup_step_counts_down_and_stops_at_zero() -> void:
	assert_almost_eq(Hunt.giveup_step(1.2, 0.5), 0.7, 0.0001, "odpočet")
	assert_almost_eq(Hunt.giveup_step(0.2, 0.5), 0.0, 0.0001, "nejníž nula")


func test_giveup_head_yaw_sweeps_out_and_back_smoothly() -> void:
	var sweep := deg_to_rad(60.0)
	assert_almost_eq(Hunt.giveup_head_yaw(1.2, 1.2, sweep), 0.0, 0.0001, "začátek: hlava rovně")
	assert_almost_eq(Hunt.giveup_head_yaw(0.6, 1.2, sweep), sweep, 0.0001, "střed: plná otočka")
	assert_almost_eq(Hunt.giveup_head_yaw(0.0, 1.2, sweep), 0.0, 0.0001, "konec: zpět")
	var quarter := Hunt.giveup_head_yaw(0.9, 1.2, sweep)
	assert_true(quarter > 0.0 and quarter < sweep, "mezi tím hladce")
	assert_almost_eq(Hunt.giveup_head_yaw(0.0, 0.0, sweep), 0.0, 0.0001, "nulový čas nedělí nulou")


func test_giveup_allowed_only_for_search_expired() -> void:
	assert_true(Hunt.giveup_allowed(Brain.Reason.SEARCH_EXPIRED), "vypršelo hledání")
	assert_true(not Hunt.giveup_allowed(Brain.Reason.SAW), "zrak")
	assert_true(not Hunt.giveup_allowed(Brain.Reason.HEARD_NOISE), "hluk")
	assert_true(not Hunt.giveup_allowed(Brain.Reason.GRAB), "chycení")
