extends SceneTree
## Měření oblouku běhu na městě (0.0.10, start_a_finale.md kap. 3G). Pro každý seed spočítá stejné kroky jako hra
## (výřez a start/domov ze `SeedReport.resolve`, graf zón města, předpověď šíření `SpreadSim`, výběr výdejny
## `FinaleLogic.choose_dispensary`) a vypíše milníky na ose v s. Hráč se nesimuluje, jen svět.
## Spuštění: godot --headless --path game -s res://tools/sim_arc.gd -- [--city dobris] [--seeds 1-20] [--set klíč=hodnota]
##   [--close-target 570] [--max-dist 250]
## Vypíše řádek `ZDZ_ARC {json}`; tabulku z něj dělá `tools/sim_arc.py`.

const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CitySpread := preload("res://scripts/city/city_spread.gd")
const CityZones := preload("res://scripts/city/city_zones.gd")
const SeedReport := preload("res://scripts/city/seed_report.gd")
const Arc := preload("res://scripts/finale/arc_logic.gd")
const Fl := preload("res://scripts/finale/finale_logic.gd")
const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")


func _initialize() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var city_key: String = String(args.get("city", "dobris"))
	var path := "res://data/cities/%s.city.json.gz" % city_key
	var city := CityData.load_file(path)
	if city.is_empty():
		push_error("[sim-arc] město %s nejde načíst" % path)
		quit(1)
		return
	var centers := CityData.ok_centers(city, CityData.load_scan(path))
	var params := Model.default_params()
	for kv: String in String(args.get("set", "")).split(",", false):
		var pair := kv.split("=")
		params["tune_" + pair[0].trim_prefix("tune_")] = float(pair[1])
	var close_target: float = float(args.get("close-target", "570"))
	var max_dist: float = float(args.get("max-dist", "250"))
	var minutes: float = float(args.get("minutes", "25"))
	var runs: Array = []
	for i: int in _seeds(String(args.get("seeds", "1-20"))):
		runs.append(_one(city, centers, CitySeed.from_int(i), params, minutes, close_target, max_dist))
	print("ZDZ_ARC " + JSON.stringify({"city": city_key, "params": params, "close_target": close_target,
		"max_dist": max_dist, "minutes": minutes, "runs": runs}))
	quit(0)


func _one(city: Dictionary, centers: PackedVector2Array, code: String, params: Dictionary, minutes: float,
		close_target: float, max_dist: float) -> Dictionary:
	var res := SeedReport.resolve(city, centers, code, SeedReport.DEFAULTS)
	var plan: Dictionary = res["plan"]
	var ctx: Dictionary = res["ctx"]
	var report: Dictionary = res["report"]
	var graph := Graph.from_zones(plan["zones"])
	var streets: Array = []
	for s: Dictionary in plan.get("streets", []):
		if (s["pts"] as PackedVector2Array).size() >= 2:
			streets.append(s["pts"])
	graph["streets"] = streets
	var rect := CitySpread.home_rect(plan)
	graph["homes"] = [{"rect": rect, "door": plan["home"]}] if rect.has_area() else []
	var slice: Rect2 = plan["slice"]
	var start_zone: StringName = CityZones.zone_of(slice, plan["start"])
	var home_zone: StringName = CityZones.zone_of(slice, rect.get_center()) if rect.has_area() else start_zone
	var seed_value: int = CitySeed.to_int(code)
	var model := Model.new_model(graph, seed_value, start_zone, params, Graph.fit_source(graph, start_zone, &"", home_zone), home_zone)
	model["player_zone"] = home_zone
	model["player_pos"] = plan["home"]
	var dt: float = float(params["tune_spread_tick_s"])
	var events: Array = []
	for i in int(minutes * 60.0 / dt):
		for e: Dictionary in Sim.tick(model, graph, dt, params):
			e["t"] = model["t"]
			events.append(e)
	var cands: Array = _candidates(plan, ctx)
	var times: Dictionary = Fl.fall_times(events, Model.ZoneState.FALLEN)
	var pick: Dictionary = Fl.choose_dispensary(times, cands, start_zone, home_zone, close_target, max_dist)
	var disp_zone: StringName = pick.get("zone", &"")
	var disp_dist: float = -1.0
	for c: Dictionary in cands:
		if not pick.is_empty() and int(c["id"]) == int(pick["id"]):
			disp_dist = float(c["dist"])
	var m := Arc.milestones(events, start_zone, home_zone, disp_zone, model["source"], Graph.ids(graph).size())
	return {"code": code, "ok": bool(report.get("ok", false)), "start": String(start_zone), "home": String(home_zone),
		"source": String(model["source"]), "dispensary_zone": String(disp_zone), "dispensary_fallback": bool(pick.get("fallback", false)),
		"route_start_home": snappedf(float(report.get("length", -1.0)), 0.1), "route_home_dispensary": snappedf(disp_dist, 0.1),
		"milestones": m}


## Kandidáti výdejny jako v `CityLevel.dispensary_candidates` (bez popisků): id, zóna a trasa od dveří domova.
func _candidates(plan: Dictionary, ctx: Dictionary) -> Array:
	var out: Array = []
	if not plan.has("home"):
		return out
	var home: Vector2 = plan["home"]
	var home_id: int = int(plan.get("home_id", -1))
	var seen: Dictionary = {}
	for sp: Dictionary in CitySpread.spawn_points(plan):
		var id: int = int(sp["building"])
		if id == home_id or seen.has(id):
			continue
		seen[id] = true
		var route := SeedReport.find_route(ctx["astar"], ctx["grid"], home, sp["pos"])
		if route.is_empty():
			continue
		out.append({"id": id, "zone": sp["zone_id"], "dist": SeedReport.path_length(route)})
	return out


func _seeds(spec: String) -> Array:
	var result: Array = []
	for part: String in spec.split(",", false):
		if "-" in part:
			var ab := part.split("-")
			for s in range(int(ab[0]), int(ab[1]) + 1):
				result.append(s)
		else:
			result.append(int(part))
	return result


func _parse(argv: PackedStringArray) -> Dictionary:
	var d := {}
	var i := 0
	while i < argv.size():
		if argv[i].begins_with("--") and i + 1 < argv.size():
			d[argv[i].trim_prefix("--")] = argv[i + 1]
			i += 2
		else:
			i += 1
	return d
