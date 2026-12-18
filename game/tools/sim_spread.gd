extends SceneTree
## Simulace šíření mimo hru (0.0.9a, pravidlo 46). Volá stejné static funkce jako hra (`SpreadSim`),
## bez scény a zombií. Spuštění: godot --headless --path game -s res://tools/sim_spread.gd -- \
##   --seeds 1-10 [--plan sireni_plocha | --grid 2x2x200] [--preset sireni_plocha] [--minutes 22] [--start z_0_0]
##   [--home z_1_1] [--set klíč=hodnota]
## Zóna hráče je zóna domova (pravidlo 53): `--home`, jinak budova `safe_home` z plánu, jinak start.
## Vypíše řádek `ZDZ_SIM {json}`; HTML z něj dělá `tools/sim_spread.py`.

const Model := preload("res://scripts/spread/spread_model.gd")
const Sim := preload("res://scripts/spread/spread_sim.gd")
const Graph := preload("res://scripts/spread/zone_graph.gd")
const Util := preload("res://scripts/spread/utility_state.gd")
const Tests := preload("res://tests/test_zone_graph.gd")


func _initialize() -> void:
	var args := _parse(OS.get_cmdline_user_args())
	var graph: Dictionary
	var graph_name: String
	var plan_home := Vector2.INF
	if args.has("plan"):
		graph_name = String(args["plan"])
		var text := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../docs/levels/%s.json" % graph_name))
		var plan: Dictionary = JSON.parse_string(text)
		graph = Graph.from_level(plan)
		for b: Dictionary in plan.get("buildings", []):
			if bool(b.get("safe_home", false)):
				var r: Array = b["rect"]
				plan_home = Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5)
	else:
		var g: PackedStringArray = String(args.get("grid", "2x2x200")).split("x")
		graph_name = "mřížka %s" % args.get("grid", "2x2x200")
		graph = Graph.from_zones(Tests.grid_zones(int(g[0]), int(g[1]), float(g[2])))
	var params := Model.default_params()
	if args.has("preset"):
		var preset := FileAccess.get_file_as_string("res://presets/%s.json" % args["preset"])
		var data: Dictionary = JSON.parse_string(preset)
		for key: String in data:
			if key.begins_with("SpreadDirector."):
				params[key.trim_prefix("SpreadDirector.")] = float(data[key])
	for kv: String in String(args.get("set", "")).split(",", false):
		var pair := kv.split("=")
		params["tune_" + pair[0].trim_prefix("tune_")] = float(pair[1])
	var start: StringName = StringName(String(args.get("start", Graph.ids(graph)[0])))
	var home: StringName = start
	if args.has("home"):
		home = StringName(String(args["home"]))
	elif plan_home != Vector2.INF and Graph.zone_of(graph, plan_home) != &"":
		home = Graph.zone_of(graph, plan_home)
	var seeds: Array = _seeds(String(args.get("seeds", "1-5")))
	var minutes: float = float(args.get("minutes", 22.0))
	var runs: Array = []
	for s: int in seeds:
		runs.append(_run(graph, s, start, home, params, minutes))
	var zones: Dictionary = {}
	for id: StringName in Graph.ids(graph):
		var z: Dictionary = graph["zones"][id]
		var poly: Array = []
		for pt: Vector2 in z["polygon"]:
			poly.append([pt.x, pt.y])
		zones[String(id)] = {"polygon": poly, "center": [z["center"].x, z["center"].y]}
	print("ZDZ_SIM " + JSON.stringify({"graph": graph_name, "start": String(start), "home": String(home), "params": params,
		"minutes": minutes, "zones": zones, "runs": runs}))
	quit(0)


func _run(graph: Dictionary, seed_value: int, start: StringName, home: StringName, params: Dictionary, minutes: float) -> Dictionary:
	var model := Model.new_model(graph, seed_value, start, params, &"", home)
	var dt: float = float(params["tune_spread_tick_s"])
	var events: Array = []
	var series: Dictionary = {}
	var head: Array = []
	for id: StringName in Graph.ids(graph):
		series[String(id)] = []
	var steps: int = int(minutes * 60.0 / dt)
	var sample_every: int = maxi(1, int(10.0 / dt))
	for i in steps:
		for e: Dictionary in Sim.tick(model, graph, dt, params):
			var out := {"t": snappedf(model["t"], 0.1), "type": e["type"]}
			for k: String in ["zone", "state", "from", "to"]:
				if e.has(k):
					out[k] = e[k] if e[k] is int else String(e[k])
			events.append(out)
		if i % sample_every == 0:
			for id: StringName in Graph.ids(graph):
				series[String(id)].append([snappedf(model["t"], 0.1), snappedf(model["p"][id], 0.001), model["state"][id]])
			var f: Dictionary = model["front"]
			if not f.is_empty() and f["phase"] == 1:
				head.append([snappedf(model["t"], 0.1), snappedf(f["head"].x, 0.1), snappedf(f["head"].y, 0.1)])
	return {"seed": seed_value, "utility": _utility(model, graph, String(home)), "source": String(model["source"]), "events": events, "series": series,
		"head": head, "milestones": _milestones(events, String(start), String(home), String(model["source"]), Graph.ids(graph).size())}


## Proud a voda domova (0.0.9b, kap. 7 specifikace): čas výpadku proudu a vyschnutí vody v patrech 0–4 (s, -1 = do konce nenastalo).
func _utility(model: Dictionary, graph: Dictionary, home: String) -> Dictionary:
	var up := Util.default_params()
	var out := {"power_off": -1.0, "water_off": []}
	var off: float = Util.power_off_at(model, graph, StringName(home), up)
	out["power_off"] = snappedf(off, 0.1) if off < INF else -1.0
	for f in 5:
		var w: float = Util.water_off_at(model, graph, StringName(home), f, up)
		out["water_off"].append(snappedf(w, 0.1) if w < INF else -1.0)
	return out


## Milníky osy (pravidlo 11) v sekundách, -1 = nenastalo.
func _milestones(events: Array, start: String, home: String, source: String, total: int) -> Dictionary:
	var m := {"start_nervous": -1.0, "start_chaos": -1.0, "source_fall": -1.0, "front_start": -1.0,
		"front_at_start_zone": -1.0, "front_at_home_zone": -1.0, "all_fallen": -1.0}
	var fallen: Dictionary = {}
	for e: Dictionary in events:
		if e["type"] == "state":
			if e["zone"] == start and e["state"] == 1 and m["start_nervous"] < 0.0:
				m["start_nervous"] = e["t"]
			if e["zone"] == start and e["state"] == 2 and m["start_chaos"] < 0.0:
				m["start_chaos"] = e["t"]
			if e["zone"] == source and e["state"] == 3:
				m["source_fall"] = e["t"]
			if e["state"] == 3:
				fallen[e["zone"]] = e["t"]
				if fallen.size() == total:
					m["all_fallen"] = e["t"]
		elif e["type"] == "front_started" and m["front_start"] < 0.0:
			m["front_start"] = e["t"]
		elif e["type"] == "front_entered":
			if e["zone"] == start:
				m["front_at_start_zone"] = e["t"]
			if e["zone"] == home:
				m["front_at_home_zone"] = e["t"]
	return m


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
