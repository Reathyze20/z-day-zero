extends SceneTree
## Kontrola seedů města (0.0.4b, docs/design/mesto.md, pravidla 33, 38, 40). Není to unit test
## (runner ho nespouští), běží headless:
##   godot --headless --path game -s res://tests/city_scan.gd -- --city-scan [--city=dobris] [--from=0] [--limit=N]
##     prověří středy výřezu (každý se seedem `CitySeed.from_int(index)`) a zapíše
##     `game/data/cities/<mesto>.centers.json` (OK / FAIL + důvod); s --from / --limit jen vypíše.
##   godot --headless --path game -s res://tests/city_scan.gd -- --seed=CZ-XXXXX [--city=dobris]
##     report jednoho seedu (stejný výběr středu jako hra) a `docs/levels/seed_<SEED>.json`
##     pro `python tools/level_plan.py seed_<SEED>`.

const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const SeedReport := preload("res://scripts/city/seed_report.gd")


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var city_key := String(args.get("city", "dobris"))
	var path := "res://data/cities/%s.city.json.gz" % city_key
	var city := CityData.load_file(path)
	if city.is_empty():
		push_error("[city-scan] soubor %s nejde načíst" % path)
		quit(1)
		return
	if args.has("seed"):
		quit(_one_seed(city, path, CitySeed.normalize(String(args["seed"]))))
	else:
		quit(_scan(city, city_key, int(args.get("from", "0")), int(args.get("limit", "100000"))))


func _scan(city: Dictionary, city_key: String, from: int, limit: int) -> int:
	var centers := CityData.centers(city)
	var entries: Array = []
	var reasons := {}
	var ok := 0
	var t0 := Time.get_ticks_msec()
	var last := mini(centers.size(), from + limit)
	for i in range(from, last):
		var code := CitySeed.from_int(i)
		var plan := CityPlan.make(city, code, centers[i], CityMetrics.SLICE_SIZE)
		var r := SeedReport.check(plan, code, SeedReport.DEFAULTS)
		var reason := String(r.get("reason", ""))
		if r["verdict"] == "OK":
			ok += 1
		else:
			var key := reason.get_slice(" ", 0) + " " + reason.get_slice(" ", 1)
			reasons[key] = int(reasons.get(key, 0)) + 1
		entries.append({"x": centers[i].x, "y": centers[i].y, "seed": code, "verdict": r["verdict"], "reason": reason,
			"length": snappedf(float(r.get("length", 0.0)), 0.1), "overlap": snappedf(float(r.get("overlap", 0.0)), 0.01),
			"longest_gap": snappedf(float(r.get("longest_gap", 0.0)), 0.1), "tried": int(r.get("tried", 0)),
			"pockets": r["pockets"].size(), "open": snappedf(float(r["openness"]["slice"]["open"]), 0.01),
			"tight": snappedf(float(r["openness"]["slice"]["tight"]), 0.01)})
		if (i - from) % 25 == 0:
			print("[city-scan] %d/%d, OK %d, %.0f s" % [i - from + 1, last - from, ok, (Time.get_ticks_msec() - t0) / 1000.0])
	var total := last - from
	print("[city-scan] hotovo: OK %d z %d (%.0f %%), %.0f s" % [ok, total, 100.0 * ok / maxf(1.0, total),
		(Time.get_ticks_msec() - t0) / 1000.0])
	print("[city-scan] důvody FAIL: %s" % JSON.stringify(reasons))
	if from == 0 and last == centers.size():
		var out := {"format": 1, "city": city_key, "slice": CityMetrics.SLICE_SIZE, "params": SeedReport.DEFAULTS,
			"ok": ok, "total": total, "reasons": reasons, "centers": entries}
		var file := ProjectSettings.globalize_path("res://data/cities/%s.centers.json" % city_key)
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "", false) + "\n")
		f.close()
		print("[city-scan] zapsáno %s" % file)
	return 0


func _one_seed(city: Dictionary, path: String, code: String) -> int:
	if code == "":
		push_error("[city-scan] neplatný seed")
		return 1
	var centers := CityData.ok_centers(city, CityData.load_scan(path))
	var t0 := Time.get_ticks_msec()
	var res := SeedReport.resolve(city, centers, code, SeedReport.DEFAULTS)
	var plan: Dictionary = res["plan"]
	var ctx: Dictionary = res["ctx"]
	var r := SeedReport.check(plan, code, SeedReport.DEFAULTS, ctx)
	var ms := Time.get_ticks_msec() - t0
	print("[city-scan] %s střed (%.0f, %.0f), pokus středu %d: %s %s, trasa %.0f m, varianta %.0f m, sdílí %.0f %%, nejdelší bez úkrytu %.0f m, %d ms" % [
		code, plan["center"].x, plan["center"].y, res["attempt"], r["verdict"], r["reason"], r.get("length", 0.0),
		r.get("length2", 0.0), float(r.get("overlap", 0.0)) * 100.0, r.get("longest_gap", 0.0), ms])
	var level := SeedReport.level_plan(plan, r, ctx, String(city.get("name", "")))
	var file := ProjectSettings.globalize_path("res://").path_join("../docs/levels/seed_%s.json" % code).simplify_path()
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify(level, "", false) + "\n")
	f.close()
	print("[city-scan] zapsáno %s" % file)
	return 0
