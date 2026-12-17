extends "res://tests/test_case.gd"
## Kontrola seedu (0.0.4b, docs/design/mesto.md, pravidla 33–37): průchodnost, kapsy, trasa
## a její varianta, úseky bez úkrytu, otevřenost. Ruční mřížky 20 × 20, buňka 1 m:
## `.` volno, `#` nepřelezitelné, `v` přelezitelné (plot).

const SeedReport := preload("res://scripts/city/seed_report.gd")


func _rows_with_room(wall: String, inner: int) -> Array[String]:
	# Uzavřená místnost `inner` × `inner` buněk uvnitř jinak volné mřížky 20 × 20.
	var rows: Array[String] = []
	for y in 20:
		var row := ""
		for x in 20:
			var on_wall := (x == 2 or x == 3 + inner) and y >= 2 and y <= 3 + inner \
				or (y == 2 or y == 3 + inner) and x >= 2 and x <= 3 + inner
			row += wall if on_wall else "."
		rows.append(row)
	return rows


func test_closed_room_over_max_pocket_is_reported() -> void:
	var big := SeedReport.grid_from_rows(_rows_with_room("#", 6), 1.0)
	assert_eq(SeedReport.pockets(big, 25.0), [36.0], "6 × 6 m za zdí je kapsa")
	var small := SeedReport.grid_from_rows(_rows_with_room("#", 4), 1.0)
	assert_eq(SeedReport.pockets(small, 25.0), [], "16 m² je pod mezí")
	var fenced := SeedReport.grid_from_rows(_rows_with_room("v", 6), 1.0)
	assert_eq(SeedReport.pockets(fenced, 25.0), [], "plot jde přelézt, není to kapsa")


func _rows_with_block(block: Rect2i, solid_rows: Array[int] = []) -> Array[String]:
	var rows: Array[String] = []
	for y in 20:
		var row := ""
		for x in 20:
			row += "#" if block.has_point(Vector2i(x, y)) or solid_rows.has(y) else "."
		rows.append(row)
	return rows


func test_route_goes_around_block_and_second_variant_takes_other_side() -> void:
	# Blok uprostřed: z (2, 10) do (17, 10) vede cesta severem i jihem.
	var grid := SeedReport.grid_from_rows(_rows_with_block(Rect2i(5, 5, 10, 10)), 1.0)
	var routes := SeedReport.two_routes(grid, Vector2(2.5, 10.5), Vector2(17.5, 10.5), 2.0, 4.0)
	var first: PackedVector2Array = routes[0]
	var second: PackedVector2Array = routes[1]
	assert_true(first.size() > 1, "trasa existuje")
	assert_true(SeedReport.path_length(first) > 15.0, "obchází blok, delší než vzdušná čára")
	assert_true(SeedReport.overlap(grid, first, second, 2.0) < 0.5, "druhá vede druhou stranou")
	assert_true(signf(first[first.size() / 2].y - 10.0) != signf(second[second.size() / 2].y - 10.0))


func test_dead_end_corridor_gives_overlapping_second_route_or_none() -> void:
	# Jediná chodba (řádky 0–8 a 12–19 zavřené): druhá varianta musí kopírovat první.
	var solid: Array[int] = []
	for y in 20:
		if y < 9 or y > 11:
			solid.append(y)
	var grid := SeedReport.grid_from_rows(_rows_with_block(Rect2i(), solid), 1.0)
	var routes := SeedReport.two_routes(grid, Vector2(0.5, 10.5), Vector2(19.5, 10.5), 2.0, 4.0)
	assert_almost_eq(SeedReport.path_length(routes[0]), 19.0, 0.01)
	assert_true(SeedReport.overlap(grid, routes[0], routes[1], 2.0) > 0.9)
	var blocked := SeedReport.grid_from_rows(_rows_with_block(Rect2i(10, 0, 1, 20)), 1.0)
	assert_eq((SeedReport.two_routes(blocked, Vector2(0.5, 10.5), Vector2(19.5, 10.5), 2.0, 4.0)[0] as PackedVector2Array).size(), 0, "přes zeď trasa není")


func test_openness_from_distance_to_nearest_solid() -> void:
	var rows: Array[String] = []
	for y in 20:
		rows.append("#" + ".".repeat(18) + "v")
	var grid := SeedReport.grid_from_rows(rows, 1.0)
	var dist := SeedReport.distance_field(grid)
	assert_almost_eq(dist[5 * 20 + 1], 0.5, 0.01, "od hrany zdi, ne od středu buňky")
	assert_almost_eq(dist[5 * 20 + 10], 9.5, 0.01)
	assert_true(dist[5 * 20 + 18] > 17.0, "plot není překážka otevřenosti")
	var classes := SeedReport.openness(grid, dist, 1.2, 5.0)
	assert_eq(classes[5 * 20 + 0], SeedReport.OPEN_SOLID)
	assert_eq(classes[5 * 20 + 1], SeedReport.OPEN_TIGHT)
	assert_eq(classes[5 * 20 + 3], SeedReport.OPEN_MID)
	assert_eq(classes[5 * 20 + 10], SeedReport.OPEN_WIDE)
	var shares := SeedReport.openness_shares(classes)
	assert_almost_eq(float(shares["tight"]) + float(shares["mid"]) + float(shares["open"]), 1.0, 0.001)
	assert_almost_eq(float(shares["tight"]), 1.0 / 19.0, 0.001, "jen sloupec u zdi")


func test_uncovered_stretches_split_by_cover_points() -> void:
	var grid := SeedReport.grid_from_rows(_rows_with_block(Rect2i()), 1.0)
	var route := PackedVector2Array()
	for x in 20:
		route.append(Vector2(x + 0.5, 10.5))
	var cover := SeedReport.route_mask(grid, PackedVector2Array([Vector2(10.5, 12.5)]), 3.0)
	var gaps := SeedReport.cover_gaps(grid, route, cover)
	assert_eq(gaps.size(), 2, "úkryt uprostřed dělí trasu na dva úseky")
	assert_almost_eq(gaps[0], 8.0, 0.01, "x 0,5 … 8,5 (od 8,5 je úkryt do 3 m)")
	assert_almost_eq(gaps[1], 7.0, 0.01, "x 12,5 … 19,5")
	assert_eq(SeedReport.cover_gaps(grid, route, SeedReport.route_mask(grid, route, 1.0)), [] as Array[float])


func test_rasterize_plan_keeps_thin_diagonal_wall_closed() -> void:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var plan := {
		"slice": Rect2(0, 0, 20, 20),
		"buildings": [{"ring": PackedVector2Array([Vector2(2, 2), Vector2(6, 2), Vector2(6, 6), Vector2(2, 6)])}],
		"boxes": [CityPlan.segment_box("fence", Vector2(12, 0), Vector2(12, 8)),
			CityPlan.segment_box("wall", Vector2(-1, 21), Vector2(21, -1))],
	}
	var grid := SeedReport.rasterize(plan, 0.5)
	assert_eq(grid["w"], 40)
	var cells: PackedByteArray = grid["cells"]
	var at := func(p: Vector2) -> int:
		var c := SeedReport.cell_of(grid, p)
		return cells[c.y * 40 + c.x]
	assert_eq(at.call(Vector2(4, 4)), SeedReport.SOLID, "budova")
	assert_eq(at.call(Vector2(1, 1)), SeedReport.FREE)
	assert_eq(at.call(Vector2(12, 4)), SeedReport.VAULT, "plot 0,1 m se do rastru dostane")
	var routes := SeedReport.two_routes(grid, Vector2(1, 1), Vector2(19, 19), 2.0, 4.0)
	assert_eq((routes[0] as PackedVector2Array).size(), 0, "šikmá zeď 0,3 m nepropustí ani úhlopříčně")


## Pravidla 12, 35, 36, 38 na skutečném výřezu: start na ulici, domov obytná budova v jiné zóně
## 200–300 m po trase, druhá varianta, nejvýš jeden dlouhý úsek bez úkrytu. Stejný seed = stejný výsledek.
func test_dobris_seed_places_start_home_and_two_routes() -> void:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	const CityData := preload("res://scripts/city/city_data.gd")
	const CitySeed := preload("res://scripts/city/city_seed.gd")
	const CityZones := preload("res://scripts/city/city_zones.gd")
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var code := "CZ-7K3QX"
	var plan := CityPlan.make(city, code, centers[CitySeed.center_index(code, centers.size(), 0)], 400.0, {"zombies": 3})
	var t0 := Time.get_ticks_msec()
	var report := SeedReport.place(plan, code, SeedReport.DEFAULTS)
	var ms := Time.get_ticks_msec() - t0
	assert_true(report["ok"], "seed projde: %s" % report.get("reason", ""))
	var length: float = report["length"]
	assert_true(length >= 200.0 and length <= 300.0, "trasa 200–300 m (%.0f)" % length)
	assert_true(float(report["overlap"]) <= 0.5, "varianta sdílí nejvýš polovinu (%.2f)" % report["overlap"])
	assert_true(int(report["long_gaps"]) <= 1)
	var slice: Rect2 = plan["slice"]
	assert_true(CityZones.zone_of(slice, plan["start"]) != CityZones.zone_of(slice, plan["home"]), "domov v jiné zóně")
	assert_true((plan["start"] as Vector2).distance_to((plan["routes"] as Array)[0][0]) < 0.5, "trasa začíná na startu")
	for z: Dictionary in plan["zombies"]:
		assert_true((z["pos"] as Vector2).distance_to(plan["start"]) >= 30.0)
	var again := CityPlan.make(city, code, plan["center"], 400.0, {"zombies": 3})
	SeedReport.place(again, code, SeedReport.DEFAULTS)
	assert_eq(var_to_str(again["routes"]), var_to_str(plan["routes"]), "stejný seed, stejné trasy")
	print("  trasa %.0f m, varianta %.0f m, sdílí %.0f %%, nejdelší bez úkrytu %.0f m, kandidátů %d, %d ms" % [
		length, report["length2"], float(report["overlap"]) * 100.0, report["longest_gap"], report["tried"], ms])


## Pravidlo 33: report seedu má počty, trasu, kapsy, otevřenost a verdikt.
func test_dobris_check_report_has_verdict_and_openness() -> void:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	const CityData := preload("res://scripts/city/city_data.gd")
	const CitySeed := preload("res://scripts/city/city_seed.gd")
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var code := "CZ-7K3QX"
	var plan := CityPlan.make(city, code, centers[CitySeed.center_index(code, centers.size(), 0)], 400.0)
	var t0 := Time.get_ticks_msec()
	var ctx := {}
	var report := SeedReport.check(plan, code, SeedReport.DEFAULTS, ctx)
	var ms := Time.get_ticks_msec() - t0
	assert_eq(report["verdict"], "OK" if (report["pockets"] as Array).is_empty() and report["ok"] else "FAIL")
	assert_true(int(report["buildings"]) > 40 and int(report["dwellings"]) > 0)
	for key in ["slice", "route"]:
		var o: Dictionary = report["openness"][key]
		assert_almost_eq(float(o["tight"]) + float(o["mid"]) + float(o["open"]), 1.0, 0.001)
	assert_true(ctx.has("classes"), "třídy otevřenosti zůstanou pro vrstvu F3 a náhled")
	# Pravidlo 40: náhled pro level_plan.py, souřadnice od středu výřezu, nic celé mimo plochu.
	var level := SeedReport.level_plan(plan, report, ctx, "Dobříš")
	assert_eq(level["name"], "seed_CZ-7K3QX")
	assert_eq((level["routes"] as Array).size(), 2 if report["ok"] else 0)
	assert_eq((level["overlays"] as Array).size(), 1)
	assert_eq((level["overlays"][0]["values"] as Array).size(), 200, "buňky 2 m přes 400 m")
	for key in ["buildings", "obstacles"]:
		for item: Dictionary in level[key]:
			assert_true((item["ring"] as Array).any(func(q: Array) -> bool: return absf(q[0]) <= 200.0 and absf(q[1]) <= 200.0),
				"%s %s zasahuje do výřezu" % [key, item["id"]])
	assert_eq((level["buildings"] as Array).filter(func(b: Dictionary) -> bool: return b.get("label", "") == "domov").size(), 1)
	print("  %s %s, kapsy %s, otevřenost výřez %s, trasa %s, %d ms" % [report["verdict"], report["reason"],
		report["pockets"], report["openness"]["slice"], report["openness"]["route"], ms])


## Pravidlo 38: když u středu žádná dvojice start–domov neprojde, seed zkusí další střed.
func test_resolve_moves_to_next_center_when_route_fails() -> void:
	const CityData := preload("res://scripts/city/city_data.gd")
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	var centers := CityData.centers(city)
	var good := SeedReport.resolve(city, centers, "CZ-7K3QX", SeedReport.DEFAULTS, 2)
	assert_true(good["report"]["ok"])
	assert_eq(good["attempt"], 0)
	var bad := SeedReport.resolve(city, centers, "CZ-7K3QX", {"home_min": 1000.0, "home_max": 1100.0}, 2)
	assert_true(not bad["report"]["ok"], "trasa 1 km se do výřezu nevejde")
	assert_eq(bad["attempt"], 1, "zkusil oba povolené středy")
	assert_true(bad["plan"].has("start"), "i neúspěšný plán jde postavit (náhradní start)")


## Pravidlo 41: vrstva pro náhled je mřížka hodnot po větších buňkách; buňka dostane
## nejčastější průchozí třídu, celá nepřelezitelná dostane OPEN_SOLID.
func test_overlay_downsample_takes_most_common_walkable_class() -> void:
	var classes := PackedInt32Array([
		0, 0, 2, 2,
		1, 0, 2, -1,
		-1, -1, 1, 1,
		-1, -1, 1, 2,
	])
	var rows := SeedReport.downsample(classes, 4, 4, 2)
	assert_eq(rows, [[0, 2], [-1, 1]])


func _square(x: float, y: float, w: float, h: float) -> Dictionary:
	return {"ring": PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])}


## Pravidlo 34: dvůr mezi budovami a místo za hranicí nevadí (nevypadají přístupně); dvorek
## za zdí plán otevře (zeď u kapsy se změní na plot, auto u kapsy zmizí).
func test_pockets_yard_is_fine_and_walled_yard_gets_opened() -> void:
	const CityPlan := preload("res://scripts/city/city_plan.gd")
	var plan := {
		"slice": Rect2(0, 0, 40, 40),
		# Dvůr 8 × 8 m uzavřený čtyřmi budovami (vlevo nahoře).
		"buildings": [_square(2, 2, 12, 2), _square(2, 12, 12, 2), _square(2, 4, 2, 8), _square(12, 4, 2, 8),
			# Dům u jižní hranice, dvorek 8 × 6 m mezi ním a hranicí výřezu (za hranicí).
			_square(20, 30, 2, 10), _square(30, 30, 2, 10), _square(22, 30, 8, 2),
			# Dům se zdí kolem dvorku 8 × 8 m (vpravo nahoře).
			_square(26, 2, 10, 4)],
		"boxes": [CityPlan.segment_box("wall", Vector2(26, 6), Vector2(26, 16)),
			CityPlan.segment_box("wall", Vector2(36, 6), Vector2(36, 16)),
			CityPlan.segment_box("hedge", Vector2(26, 16), Vector2(36, 16))],
	}
	for b: Dictionary in plan["buildings"]:
		b["edge"] = false
	var ctx := SeedReport.prepare(plan)
	var kinds: Array = (ctx["pockets"] as Array).map(func(p: Dictionary) -> String: return p["kind"])
	kinds.sort()
	assert_eq(kinds, ["edge", "yard"], "dvorek za zdí se otevřel, zbyl dvůr a místo u hranice")
	assert_eq(ctx["opened"], 3, "dvě zdi a živý plot u kapsy")
	var fences := (plan["boxes"] as Array).filter(func(b: Dictionary) -> bool: return b["kind"] == &"fence")
	assert_eq(fences.size(), 3, "stejný vzhled = stejné chování: ze zdi je plot")
