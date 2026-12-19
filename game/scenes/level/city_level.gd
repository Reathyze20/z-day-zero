class_name CityLevel
extends Node3D
## Procedurální město (0.0.4b, docs/design/mesto.md): výřez Dobříše podle seedu `CZ-XXXXX`.
## Plán spočítá `CityPlan.make` nad středem, který prošel `--city-scan`, start, domov a trasy vybere
## `SeedReport.resolve` (čistá logika), postaví `CityBuilder`. F3 = vrstva zón, POI, trasy a otevřenosti. Seed je vlevo dole s atribucí
## OSM (pravidlo 8); F9 (debug build) otevře pole pro jiný seed, Enter postaví nový výřez.
## F4 = nový pokus ve stejném výřezu (hráč na start, zombie na svá místa); změna `tune_car_*` v F1
## se projeví při F4 (výřez se postaví znovu). Seed lze dát i z příkazové řádky `-- --seed=CZ-XXXXX`.
## Uzel stojí ve scéně za panelem F1, ať stavba proběhne až s načteným presetem.
## Město se šířením (`spread_mode`, scéna `city_spread.tscn`, sireni.md kap. 10): vlastní zombie nestaví,
## populaci drží `SpreadDirector`; město mu dá zóny (`spread_zones`, `zone_of_point`), domov ve skupině
## `safe_home` a místa vzniku u budov ve skupině `zombie_spawn` (`CitySpread`). Po každé stavbě vyšle `built`.

const HomeStashScript := preload("res://scenes/level/home_stash.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const CitySeed := preload("res://scripts/city/city_seed.gd")
const CityPlan := preload("res://scripts/city/city_plan.gd")
const CityBuilder := preload("res://scripts/city/city_builder.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const SeedReport := preload("res://scripts/city/seed_report.gd")
const EvacGate := preload("res://scripts/finale/evac_gate.gd")
const EndScreen := preload("res://scripts/finale/end_screen.gd")
const CitySpread := preload("res://scripts/city/city_spread.gd")
const CityZones := preload("res://scripts/city/city_zones.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieScene := preload("res://scenes/zombie/zombie.tscn")
const WorldSpots := preload("res://scenes/world/world_spots.gd")
const SpotPicker := preload("res://scripts/world/spot_picker.gd")

## Výška startu hráče a zombie nad zemí (jako v aréně), m.
const SPAWN_Y: float = 0.1
## Boti a měření (`game/tests/*.gd`) stavějí pilot vždy na stejném výřezu, ať jsou běhy srovnatelné. Hra sama
## pevný seed nemá (pilot_ve_meste.md, pravidlo 2); `--seed=` z příkazové řádky má přednost i tady.
const TOOL_SEED: String = "CZ-7K3QX"

## Výřez je postavený (i po F9 / změně parametrů); šíření si podle něj znovu postaví graf zón.
signal built

@export_file("*.gz", "*.json") var city_file: String = "res://data/cities/dobris.city.json.gz"
## Záznam pokusů (značky `mode`, `city` a `city_seed` do řádku `attempt`, heatmapa `analyze_runs.py --heatmap`).
@export var recorder_path: NodePath
## Seed výřezu; prázdný = náhodný (nebo `--seed=` z příkazové řádky).
@export var seed_code: String = ""
## Město se šířením: zombie řídí `SpreadDirector` (pravidla 18–25 šíření), `tune_city_zombies` se nepoužije.
@export var spread_mode: bool = false
## Hustota aut u obytných ulic a na parkovištích (pravidlo 20).
@export_range(0.0, 1.0, 0.05) var tune_car_density: float = 0.5
## Nejmenší mezera mezi auty v řadě (průchod pro jednu osobu), m.
@export_range(1.2, 1.8, 0.05) var tune_car_gap_min: float = 1.2
## Kolik zombií bloudí výřezem (30 = zátěžový test G3). Změna platí od F4.
@export_range(1, 30, 1) var tune_city_zombies: int = 2
## Nejdelší úsek trasy bez nástroje útěku, který report ještě pustí (pravidlo 36), m. Platí od F4.
@export_range(9.0, 30.0, 0.5) var tune_route_max_gap: float = 18.0
## Kolik délky smí druhá varianta trasy sdílet s první (pravidlo 35). Platí od F4.
@export_range(0.3, 0.8, 0.05) var tune_route_overlap_max: float = 0.5
## Od jaké vzdálenosti k překážce je buňka „otevřená“ (pravidlo 37), m.
@export_range(3.0, 10.0, 0.5) var tune_open_radius: float = 5.0
## Délka trasy start → domov, m po trase (pravidlo 35). Platí od F4.
@export_range(150.0, 400.0, 10.0) var tune_home_min: float = 200.0
@export_range(150.0, 400.0, 10.0) var tune_home_max: float = 300.0
## Průchod evakuace leží `tune_evac_min_dist` až `tune_evac_max_dist` m po trase od domova (start_a_finale.md 25).
@export_range(100.0, 250.0, 10.0) var tune_evac_min_dist: float = 150.0
@export_range(200.0, 400.0, 10.0) var tune_evac_max_dist: float = 300.0

var city: Dictionary = {}
var plan: Dictionary = {}
var code: String = ""
var zombies: Array[Node3D] = []
var attempt_index: int = 0
var outcome: Brain.Outcome = Brain.Outcome.RUNNING
## Nejhorší výsledek rvačky v pokusu (rvacka_pri_chyceni.md pravidlo 27).
var grapple_worst: Brain.Outcome = Brain.Outcome.RUNNING
## Výsledek poslední stavby (dlaždice, trojúhelníky, bake_ms, plan_ms).
var build_stats: Dictionary = {}
## Report seedu (trasa, varianta, úseky bez úkrytu, důvod při FAIL) a kolikátý střed prošel.
var report: Dictionary = {}
var center_attempt: int = 0
## Středy, které prošly `--city-scan` (bez skenu všechny).
var _centers: PackedVector2Array = []
var _overlay: CityOverlay

var _built: Node3D
var _built_params: Dictionary = {}
## Rastr a A* plánu (`SeedReport.prepare`), pro trasy po ulicích (výdejna).
var _ctx: Dictionary = {}
var _tune_names: PackedStringArray = []
var _caught_label: Label
var _hud: CanvasLayer
var _seed_label: Label
var _seed_field: LineEdit
var _end_screen: EndScreen


func _ready() -> void:
	add_to_group("tunable")
	Events.player_grabbed.connect(_on_player_grabbed)
	Events.grapple_ended.connect(_on_grapple_ended)
	Events.zombie_killed.connect(_on_zombie_killed)
	_caught_label = TurnScenario.make_caught_label(self)
	_build_hud()
	if spread_mode:
		var intro := StartIntro.new()
		intro.name = "StartIntro"
		add_child(intro)
		var map_view := MapView.new()
		map_view.name = "MapView"
		map_view.level = self
		add_child(map_view)
		var minimap := MinimapView.new()
		minimap.name = "MinimapView"
		minimap.level = self
		add_child(minimap)
		var pause := PauseMenu.new()
		pause.name = "PauseMenu"
		pause.level = self
		add_child(pause)
		move_child(pause, 0)  # Esc dostane až po panelech F2/F6 (0.0.10)
		_end_screen = EndScreen.new()
		_end_screen.name = "EndScreen"
		_end_screen.replay_requested.connect(_on_replay_requested)
		add_child(_end_screen)
	city = CityData.load_file(city_file)
	if city.is_empty():
		push_error("Město: soubor %s nejde načíst" % city_file)
		return
	_centers = CityData.ok_centers(city, CityData.load_scan(city_file))
	_overlay = CityOverlay.new()
	_overlay.name = "CityOverlay"
	add_child(_overlay)
	_ensure_zombies()
	# Až po presetu panelu F1 (ten se použije odloženě v jeho _ready, uzel stojí ve scéně před námi).
	_start.call_deferred(_initial_code())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("scenario_restart") and not city.is_empty():
		restart()
	elif event.is_action_pressed("debug_city_seed") and OS.is_debug_build():
		_open_seed_field(not _seed_field.visible)
		get_viewport().set_input_as_handled()


## Dá uzlu `City` ve scéně `scene` (pilot, město) pevný seed nástrojů; scéna bez uzlu `City` se nezmění.
static func pin_tool_seed(scene: Node) -> void:
	var level := scene.get_node_or_null("City") as CityLevel
	if level != null:
		level.seed_code = TOOL_SEED


## Seed z příkazové řádky, z `seed_code`, jinak náhodný (neplatný `--seed=` se ignoruje, viz `CitySeed.from_args`).
func _initial_code() -> String:
	var known := CitySeed.from_args(OS.get_cmdline_user_args(), seed_code)
	if known != "":
		return known
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return CitySeed.from_int(rng.randi())


func _start(new_code: String) -> void:
	load_seed(new_code)


## Postaví výřez pro seed (neplatný se ignoruje) a začne nový pokus.
func load_seed(new_code: String) -> bool:
	var normalized := CitySeed.normalize(new_code)
	if normalized == "":
		return false
	code = normalized
	_ensure_zombies()
	_rebuild()
	restart()
	return true


func _params() -> Dictionary:
	return {"car_density": tune_car_density, "car_gap_min": tune_car_gap_min, "zombies": maxi(tune_city_zombies, 1),
		"route_max_gap": tune_route_max_gap, "route_overlap_max": tune_route_overlap_max, "open_radius": tune_open_radius,
		"home_min": tune_home_min, "home_max": tune_home_max,
		"evac_min": tune_evac_min_dist, "evac_max": tune_evac_max_dist}


func _rebuild() -> void:
	var t0 := Time.get_ticks_msec()
	_built_params = _params()
	var resolved := SeedReport.resolve(city, _centers, code, _built_params)
	plan = resolved["plan"]
	report = resolved["report"]
	center_attempt = resolved["attempt"]
	_ctx = resolved["ctx"]
	if spread_mode:
		_place_evac_gate()
	var center: Vector2 = plan["center"]
	var plan_ms := Time.get_ticks_msec() - t0
	if _built != null:
		remove_child(_built)
		_built.queue_free()
	_built = Node3D.new()
	_built.name = "Built"
	add_child(_built)
	build_stats = CityBuilder.build(_built, plan)
	build_stats["plan_ms"] = plan_ms
	build_stats["build_ms"] = Time.get_ticks_msec() - t0
	_seed_label.text = "%s · %s · %s" % [code, String(city.get("name", "")), String(city.get("attribution", ""))]
	print("[město] %s střed (%.0f, %.0f): %d budov, %d kvádrů, %d POI, plán %d ms, stavba %d ms (bake %d ms)" % [
		code, center.x, center.y, (plan["buildings"] as Array).size(), (plan["boxes"] as Array).size(),
		(plan["pois"] as Array).size(), plan_ms, build_stats["build_ms"], build_stats["bake_ms"]])
	if report["ok"]:
		print("[město] trasa %.0f m, varianta %.0f m (sdílí %.0f %%), nejdelší úsek bez úkrytu %.0f m, střed %d. pokus" % [
			report["length"], report["length2"], float(report["overlap"]) * 100.0, report["longest_gap"], center_attempt + 1])
	else:
		push_warning("Město %s: žádný střed neprošel (%s), hraje se poslední" % [code, report["reason"]])
	_overlay.set_plan(plan, resolved["ctx"], tune_open_radius)
	if spread_mode:
		_add_spread_markers()
		# Levné okolí (zivy_svet D): auta s alarmem a pes u trasy domů, pod `Built` (stavba je zahodí).
		WorldSpots.spawn(_built, SpotPicker.pick(plan), false)
	built.emit()


## Nový pokus ve stejném výřezu. Změněné `tune_car_*` nebo počet zombií postaví výřez znovu.
func restart() -> void:
	if _params() != _built_params:
		_ensure_zombies()
		_rebuild()
	attempt_index += 1
	outcome = Brain.Outcome.RUNNING
	grapple_worst = Brain.Outcome.RUNNING
	_caught_label.visible = false
	var start: Vector2 = plan["start"]
	var offset := 0.0
	for node in Actors.players(get_tree()):
		(node as Player).reset_to(Vector3(start.x + offset, SPAWN_Y, start.y))
		offset += 1.0
	var spots: Array = plan["zombies"]
	for i in zombies.size():
		var zombie := zombies[i] as Zombie
		zombie.deactivate()
		if i >= spots.size() or spread_mode:
			continue
		var spot: Dictionary = spots[i]
		var p: Vector2 = spot["pos"]
		zombie.fixed_wander_home = true
		zombie.wander_home = Vector3(p.x, 0.0, p.y)
		zombie.home_zone = StringName(spot["zone_id"])
		zombie.reload_pois()
		zombie.activate(Vector3(p.x, SPAWN_Y, p.y), float(spot["yaw"]), 0.0)
	var recorder := get_node_or_null(recorder_path) as RunRecorder
	if recorder != null:
		# Hlavička záznamu se píše dřív, než je seed známý (a F9 ho mění), proto město a seed nese
		# řádek `attempt`; `city_seed`, ať se nepere se semínkem bota (`seed`), jeho značky zůstanou.
		var tags: Dictionary = recorder.attempt_tags.duplicate()
		tags.merge({"mode": "city_spread" if spread_mode else "city", "city": String(city.get("city", "")),
			"city_seed": code}, true)
		recorder.attempt_tags = tags
	print("[město %d] %s, zombie %d%s" % [attempt_index, code, 0 if spread_mode else mini(zombies.size(), spots.size()),
		", šíření" if spread_mode else ""])
	if _end_screen != null:
		_end_screen.seed_code = code
	Events.attempt_started.emit(attempt_index, false)


## Ostatní zombie mají `tune_*` první (F1 ladí jen ji), jako na hřišti.
func _physics_process(_delta: float) -> void:
	if zombies.size() < 2 or not is_instance_valid(zombies[0]):
		return
	for prop_name in _tune_names:
		var value: Variant = zombies[0].get(prop_name)
		for i in range(1, zombies.size()):
			zombies[i].set(prop_name, value)


## Doplní nebo ubere zombie na `tune_city_zombies`. První se jmenuje „Zombie“ (preset F1 jako všude).
## Se šířením žádné (první zombie a preset F1 má pool `SpreadDirector`).
func _ensure_zombies() -> void:
	var count := 0 if spread_mode else maxi(tune_city_zombies, 1)
	while zombies.size() > count:
		var extra: Node3D = zombies.pop_back()
		remove_child(extra)
		extra.queue_free()
	while zombies.size() < count:
		var zombie := ZombieScene.instantiate() as Zombie
		var first := zombies.is_empty()
		zombie.name = "Zombie" if first else "Zombie%d" % (zombies.size() + 1)
		zombie.start_active = false
		add_child(zombie)
		if first:
			_tune_names.clear()
			for prop in zombie.get_property_list():
				if String(prop["name"]).begins_with("tune_"):
					_tune_names.append(String(prop["name"]))
		else:
			zombie.remove_from_group("tunable")
		zombies.append(zombie)


## Chycení: v rvačce (`Player.grab_mode` 1, výchozí) pokus pokračuje a výsledek přijde s `grapple_ended`;
## v režimu 0 drží do F4 jako dřív (stejně jako hřiště).
func _on_player_grabbed(player: Node3D, zombie: Node3D) -> void:
	if int(player.get("grab_mode")) == Player.GRAB_GRAPPLE:
		return
	(zombie as Zombie).hold_grab()
	(player as Player).hold_grab()
	_caught_label.visible = true
	_finish(Brain.Outcome.CAUGHT)


func _on_grapple_ended(_player: Node3D, _zombie: Node3D, result: int, _info: Dictionary) -> void:
	if outcome != Brain.Outcome.RUNNING:
		return
	grapple_worst = Brain.worse_grapple(grapple_worst, result as Brain.Outcome)
	if grapple_worst == Brain.Outcome.DEAD:
		_finish(Brain.Outcome.DEAD)


func _on_zombie_killed(_zombie: Node3D, _attacker: Node3D) -> void:
	# Se šířením se populace doplňuje, „všechny zabité“ není konec pokusu.
	if not spread_mode and Actors.zombies(get_tree()).is_empty():
		_finish(Brain.attempt_outcome(Brain.Outcome.KILLED, grapple_worst))


# --- Rozhraní pro šíření (sireni.md kap. 10) ---------------------------------------

## Zóny výřezu ve formátu `mesto.md` §6 pro `ZoneGraph.from_zones`.
func spread_zones() -> Array:
	return plan.get("zones", [])


## Osy ulic výřezu (x, z) pro trasu fronty (sireni.md pravidla 54–56).
func spread_streets() -> Array:
	var out: Array = []
	for s: Dictionary in plan.get("streets", []):
		if (s["pts"] as PackedVector2Array).size() >= 2:
			out.append(s["pts"])
	return out


## Zóna bodu (x, z) podle `CityZones` (hranice patří nižšímu indexu); mimo výřez &"".
func zone_of_point(pos: Vector2) -> StringName:
	if plan.is_empty():
		return &""
	return CityZones.zone_of(plan["slice"], pos)


func is_built() -> bool:
	return not plan.is_empty() and _built != null


## Start hráče (osa ulice), pro scénáře šíření F6.
func player_start() -> Vector3:
	var start: Vector2 = plan.get("start", Vector2.ZERO)
	return Vector3(start.x, SPAWN_Y, start.y)


## Místo u dveří domova (bot B1 se tu schová), Vector3.INF bez domova.
func home_position() -> Vector3:
	if not plan.has("home"):
		return Vector3.INF
	var home: Vector2 = plan["home"]
	return Vector3(home.x, SPAWN_Y, home.y)


## Domov ve skupině `safe_home` (meta `rect`, `zone_id`) a místa vzniku u budov ve skupině `zombie_spawn`
## (meta `zone_id`, `building`). Visí pod `Built`, takže je nová stavba výřezu zahodí.
func _add_spread_markers() -> void:
	var rect := CitySpread.home_rect(plan)
	if rect.has_area():
		var home := Marker3D.new()
		home.name = "SafeHome"
		home.position = Vector3(rect.get_center().x, 0.0, rect.get_center().y)
		home.set_meta("rect", rect)
		home.set_meta("door", plan["home"])
		home.set_meta("building_id", str(plan.get("home_id", -1)))
		home.set_meta("zone_id", zone_of_point(rect.get_center()))
		home.add_to_group("safe_home")
		_built.add_child(home)
		var stash := HomeStashScript.new()
		stash.name = "HomeStash"
		stash.position = home.position
		_built.add_child(stash)
		_add_home_hammer()
	var holder := Node3D.new()
	holder.name = "ZombieSpawns"
	_built.add_child(holder)
	var i := 0
	for sp: Dictionary in CitySpread.spawn_points(plan):
		var at: Vector2 = sp["pos"]
		var marker := Marker3D.new()
		marker.name = "Spawn%d" % i
		marker.position = Vector3(at.x, 0.0, at.y)
		marker.set_meta("zone_id", sp["zone_id"])
		marker.set_meta("building", sp["building"])
		marker.add_to_group("zombie_spawn")
		holder.add_child(marker)
		i += 1


## Kandidáti výdejny CO (0.0.10, pravidlo 20): budovy se vstupem mimo domov a okraj výřezu, `dist` = délka
## trasy po ulicích od dveří domova, `pos` = místo před dveřmi, `center` = střed budovy, `name` a `street`
## pro popisek. Bez domova nebo bez dosažitelné trasy budova mezi kandidáty není.
func dispensary_candidates() -> Array:
	var out: Array = []
	if plan.is_empty() or not plan.has("home") or _ctx.is_empty():
		return out
	var home: Vector2 = plan["home"]
	var home_id: int = int(plan.get("home_id", -1))
	var seen: Dictionary = {}
	for sp: Dictionary in CitySpread.spawn_points(plan):
		var id: int = int(sp["building"])
		if id == home_id or seen.has(id):
			continue
		seen[id] = true
		var route := SeedReport.find_route(_ctx["astar"], _ctx["grid"], home, sp["pos"])
		if route.is_empty():
			continue
		var name_text: String = ""
		var center: Vector2 = sp["pos"]
		var rect := Rect2(center, Vector2.ZERO)
		for b: Dictionary in plan["buildings"]:
			if int(b["id"]) == id:
				name_text = String(b.get("name", ""))
				rect = CitySpread.ring_bounds(b["ring"])
				center = rect.get_center()
		out.append({"id": id, "zone": sp["zone_id"], "dist": SeedReport.path_length(route), "pos": sp["pos"],
			"center": center, "rect": rect, "name": name_text, "street": _nearest_street_name(sp["pos"])})
	return out


## Průchod evakuace (0.0.10, pravidlo 25): vybraný zátaras dostane mezeru ještě před stavbou (kvádry se
## zapečou do dlaždic). `plan["evac"]` = průchod (`EvacGate.from_box`) s `label`, `dist`, `fallback`.
func _place_evac_gate() -> void:
	if _ctx.is_empty():
		return
	var cands := EvacGate.candidates(plan, _ctx["astar"], _ctx["grid"])
	var pick := FinaleLogic.pick_evac_gate(cands, tune_evac_min_dist, tune_evac_max_dist)
	for c: Dictionary in cands:
		if pick.is_empty() or c["id"] != pick["id"]:
			continue
		var boxes: Array = plan["boxes"]
		var parts := EvacGate.cut_gap(boxes[int(c["id"])], EvacGate.GAP_WIDTH)
		boxes.remove_at(int(c["id"]))
		boxes.append_array(parts)
		var gate: Dictionary = c["gate"]
		gate.merge({"dist": c["dist"], "fallback": pick["fallback"],
			"label": FinaleLogic.evac_label(_nearest_street_name(gate["pos"]))}, true)
		plan["evac"] = gate
		print("[město] evakuace: %s, %.0f m od domova%s" % [gate["label"], c["dist"], " (mimo rozsah)" if pick["fallback"] else ""])


## Jméno nejbližší pojmenované ulice k bodu (popisek výdejny), prázdné bez ulic.
func _nearest_street_name(at: Vector2) -> String:
	var best: String = ""
	var best_d: float = INF
	for st: Dictionary in plan.get("streets", []):
		var nm: String = String(st.get("name", ""))
		var pts: PackedVector2Array = st["pts"]
		if nm == "" or pts.size() < 2:
			continue
		for i in range(1, pts.size()):
			var d: float = at.distance_to(Geometry2D.get_closest_point_to_segment(at, pts[i - 1], pts[i]))
			if d < best_d:
				best_d = d
				best = nm
	return best


## Kladivo „v bytě“ (0.0.10, start_a_finale.md A.5). Město zatím nemá interiéry, takže leží u dveří domova;
## prkna v bytě nejsou (jen výdejna a loot).
func _add_home_hammer() -> void:
	var item := (load("res://scenes/items/pickup_item.tscn") as PackedScene).instantiate() as Node3D
	item.name = "HomeHammer"
	item.set("data", load("res://data/items/hammer.tres"))
	var door: Vector2 = plan["home"]
	item.position = Vector3(door.x, 0.0, door.y)
	_built.add_child(item)


## Ukončení běhu z pauzy (0.0.10): „Zůstal ve městě“, ne smrt (`Outcome.STAYED`).
func abandon_run() -> void:
	_finish(Brain.abandon_outcome())


## Hráč vešel do průchodu otevřené evakuace (0.0.10, pravidlo 29): „Evakuován“.
func finish_evacuated() -> void:
	_finish(Brain.Outcome.EVACUATED)


## Konečná obrazovka (pravidlo 32): stejný výřez znovu, nebo nový náhodný seed (vždy s novým během šíření).
func _on_replay_requested(same_seed: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	load_seed(code if same_seed else CitySeed.from_int(rng.randi()))


func _finish(result: Brain.Outcome) -> void:
	if outcome != Brain.Outcome.RUNNING:
		return
	outcome = result
	print("[město %d] %s" % [attempt_index, Brain.Outcome.keys()[result]])
	Events.attempt_finished.emit(attempt_index, result)


# --- HUD: seed a atribuce, pole seedu (F9) ---------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "CityHud"
	_hud.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_hud)
	_seed_label = Label.new()
	_seed_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_seed_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_seed_label.add_theme_constant_override("outline_size", 4)
	_seed_label.add_theme_font_size_override("font_size", 14)
	_seed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_seed_label.position += Vector2(12, -30)
	_seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_seed_label)
	_seed_field = LineEdit.new()
	_seed_field.placeholder_text = "CZ-XXXXX, Enter = postavit, Esc = zavřít"
	_seed_field.custom_minimum_size = Vector2(320, 0)
	_seed_field.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_seed_field.position += Vector2(-160, 60)
	_seed_field.visible = false
	_seed_field.text_submitted.connect(_on_seed_submitted)
	_seed_field.gui_input.connect(_on_seed_field_input)
	_hud.add_child(_seed_field)


func _open_seed_field(open: bool) -> void:
	_seed_field.visible = open
	get_tree().paused = open
	if open:
		_seed_field.text = code
		_seed_field.grab_focus()
		_seed_field.select_all()
	else:
		_seed_field.release_focus()


func _on_seed_field_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("debug_city_seed"):
		_open_seed_field(false)
		_seed_field.accept_event()


func _on_seed_submitted(text: String) -> void:
	if CitySeed.normalize(text) == "":
		_seed_field.text = ""
		_seed_field.placeholder_text = "Neplatný seed (CZ- a 5 znaků 0–9, A–Z bez I, L, O, U)"
		return
	_open_seed_field(false)
	load_seed(text)
