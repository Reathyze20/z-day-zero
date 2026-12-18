extends SceneTree
## Kontrola psa na skutečných plánech města (BUG-46). Není to unit test (runner ho nespouští), běží headless:
##   godot --headless --path game -s res://tests/dog_scan.gd -- [--seeds=CZ-7K3QX,CZ-00001] [--count=N]
## Pro každý seed postaví plán jako hra, zavolá SpotPicker a vypíše, jestli pes existuje, jak je daleko od trasy
## a že nestojí v budově. Skončí kódem 1, když pes chybí nebo stojí v budově.

const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const SeedReport := preload("res://scripts/city/seed_report.gd")
const SpotPicker := preload("res://scripts/world/spot_picker.gd")
const DEFAULT_SEEDS: Array[String] = ["CZ-7K3QX", "CZ-00001", "CZ-00007", "CZ-12345", "CZ-ABCDE", "CZ-00002", "CZ-00003",
	"CZ-00004", "CZ-00005", "CZ-00006", "CZ-00008", "CZ-00009", "CZ-0000A", "CZ-0000B", "CZ-0000C", "CZ-0000D", "CZ-0000E"]


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var path := "res://data/cities/dobris.city.json.gz"
	var city := CityData.load_file(path)
	if city.is_empty():
		push_error("[dog-scan] soubor %s nejde načíst" % path)
		quit(1)
		return
	var centers := CityData.ok_centers(city, CityData.load_scan(path))
	var codes: Array[String] = DEFAULT_SEEDS.duplicate()
	if args.has("seeds"):
		codes.clear()
		for c in String(args["seeds"]).split(","):
			codes.append(c)
	if args.has("count"):
		codes.clear()
		for i in int(args["count"]):
			codes.append(CitySeed.from_int(i))
	var with_dog := 0
	var bad := 0
	var params: Dictionary = SeedReport.DEFAULTS.duplicate()
	for code in codes:
		var normalized := CitySeed.normalize(code)
		var plan: Dictionary = SeedReport.resolve(city, centers, normalized, params)["plan"]
		var dogs: Array = SpotPicker.pick(plan)["dog"]
		var line := "[dog-scan] %s: " % normalized
		if dogs.is_empty():
			line += "BEZ PSA"
			bad += 1
		else:
			var p: Vector2 = dogs[0]["pos"]
			var in_building := false
			for b: Dictionary in plan["buildings"]:
				in_building = in_building or Geometry2D.is_point_in_polygon(p, b["ring"])
			var routes: Array = plan.get("routes", [])
			var route: PackedVector2Array = routes[0] if not routes.is_empty() else PackedVector2Array([plan["start"], plan["home"]])
			line += "pes (%.0f, %.0f), od trasy %.1f m, od startu %.0f m%s" % [p.x, p.y, SpotPicker._route_distance_poly(p, route),
				p.distance_to(plan["start"]), " V BUDOVĚ" if in_building else ""]
			with_dog += 1
			if in_building:
				bad += 1
		print(line)
	print("[dog-scan] psa má %d ze %d seedů, chyb %d" % [with_dog, codes.size(), bad])
	quit(1 if bad > 0 else 0)
