class_name CityInteriors
extends Node3D
## Interiéry ve městě (0.0.12 Pilot ve městě, pravidla 4–10; interiery.md 40–46). Budova u hráče dostane
## interiér (`Interior`), vzdálená ho ztratí. Stavba běží po snímcích v rozpočtu `tune_interior_build_budget_ms`,
## hotový interiér skryje budovu v dlaždici (shader, id v UV2) a vypne její kolizi; zánik vše vrátí.
## Stav dveří, barikád, nábytku, kontejnerů a položených předmětů drží `BuildingDiff` (pravidlo 10).
## Laditelné hodnoty jsou na uzlu `Interiors` (`InteriorsRules.life_tune`). Čistá logika: `interior_lifecycle.gd`.

const Life := preload("res://scripts/building/interior_lifecycle.gd")
const Plan := preload("res://scripts/building/building_plan.gd")
const CityBuilder := preload("res://scripts/city/city_builder.gd")
const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const LootState := preload("res://scripts/loot/loot_state.gd")
const ItemScene := preload("res://scenes/items/pickup_item.tscn")

## Jak často se přepočítá, co vzniká a zaniká, s (stavba sama běží každý snímek).
const TICK: float = 0.2
## Zombie přestěhovaná před dveře stojí kousek nad zemí (jako `CityLevel.SPAWN_Y`).
const EXIT_Y: float = 0.1

@export var level_path: NodePath

var diff: BuildingDiff = BuildingDiff.new()
## id budovy → `Interior` (hotový i rozestavěný).
var interiors: Dictionary = {}
## Fronta stavby: id budov v pořadí vzniku.
var queue: Array[int] = []
## Nejdelší a poslední čas stavby za snímek, ms (F3, rizika výkonu).
var last_build_ms: float = 0.0
var max_build_ms: float = 0.0

var _level: CityLevel = null
## id budovy → plán interiéru (počítá se jednou za stavbu města).
var _plans: Dictionary = {}
## id budov, které jsou kulisa (pravidlo 8): zůstávají kvádrem v dlaždici, interiér nedostanou.
var _props: Dictionary = {}
## id budovy → vzdálenost od nejbližšího hráče ke vstupním dveřím z posledního přepočtu, m.
var _dist: Dictionary = {}
## instance_id zombie → časovač vystěhování (pravidlo 7), s.
var _evict_t: Dictionary = {}
var _since_tick: float = 0.0
## Vlákno s výpočtem jednoho plánu a id jeho budovy.
var _plan_thread: Thread = null
var _plan_thread_id: int = -1

enum Start { STARTED, SKIP, PENDING }


func _ready() -> void:
	add_to_group("city_interiors")
	_level = get_node_or_null(level_path) as CityLevel
	if _level != null:
		_level.built.connect(_on_city_built)
		if _level.is_built():
			_on_city_built()
	Events.attempt_started.connect(_on_attempt_started)
	Events.door_state_changed.connect(_on_door_state_changed)
	Events.door_pry_changed.connect(_on_door_pry_changed)
	Events.barricade_changed.connect(_on_barricade_changed)
	Events.curtain_changed.connect(_on_curtain_changed)
	Events.furniture_moved.connect(_on_furniture_moved)
	Events.container_state_changed.connect(_on_container_state_changed)


func _process(delta: float) -> void:
	if _level == null or not _level.is_built():
		return
	var tune := _life_tune()
	_build_queue(float(tune["budget_ms"]))
	_since_tick += delta
	if _since_tick < TICK:
		return
	var dt := _since_tick
	_since_tick = 0.0
	_tick(tune, dt)


func _life_tune() -> Dictionary:
	var rules := _rules()
	return rules.life_tune() if rules != null else InteriorsRules.default_life_tune()


func _rules() -> InteriorsRules:
	return get_tree().get_first_node_in_group("interiors_rules") as InteriorsRules


func _home_id() -> int:
	return int(_level.plan.get("home_id", -1))


## Přepočet: kdo je obsazený, kdo vzniká a zaniká, vystěhování zombií.
func _tick(tune: Dictionary, dt: float) -> void:
	var players := PackedVector2Array()
	for node in Actors.players(get_tree()):
		var p := (node as Node3D).global_position
		players.append(Vector2(p.x, p.z))
	if players.is_empty():
		return
	var buildings: Array = []
	for b: Dictionary in _level.plan["buildings"]:
		if not _props.has(int(b["id"])):
			buildings.append(b)
	# Rozestavěné i čekající ve frontě se počítají do limitu (jinak by fronta přerostla `max`).
	var alive := {}
	for id: int in interiors:
		alive[id] = true
	for id: int in queue:
		alive[id] = true
	var list := Life.entries(buildings, players, alive, _busy(), _home_id())
	for e: Dictionary in list:
		_dist[int(e["id"])] = float(e["dist"])
	var r := Life.step(list, float(tune["spawn_radius"]), float(tune["drop_radius"]), int(tune["max"]))
	for id: int in r["drop"]:
		_drop(id, true)
	for id: int in r["spawn"]:
		if not interiors.has(id) and not queue.has(id):
			queue.append(id)
	_evict(dt, float(tune["drop_radius"]), float(tune["evict_s"]))


## Interiéry, ve kterých je hráč nebo aktivní zombie (nezanikají, pravidlo 44).
func _busy() -> Dictionary:
	var out := {}
	var who: Array[Node] = Actors.players(get_tree())
	for z in Actors.zombies(get_tree()):
		var zombie := z as Zombie
		if zombie != null and zombie.active:
			who.append(zombie)
	for node in who:
		var id := interior_at((node as Node3D).global_position)
		if id >= 0:
			out[id] = true
	return out


## id hotového interiéru, ve kterém je bod `world`, −1 = žádný.
func interior_at(world: Vector3) -> int:
	for id: int in interiors:
		var it: Interior = interiors[id]
		if it.built and Life.contains(it.plan, it.transform, world):
			return id
	return -1


# --- Stavba a zánik -------------------------------------------------------------------------------

## Kroky stavby ve frontě, dokud nevyprší rozpočet (aspoň jeden krok za snímek, pravidlo 42).
func _build_queue(budget_ms: float) -> void:
	if queue.is_empty():
		last_build_ms = 0.0
		return
	var t0 := Time.get_ticks_usec()
	var spent := 0.0
	while not queue.is_empty():
		var id := queue[0]
		if not interiors.has(id):
			var started := _start(id)
			if started == Start.PENDING:
				break
			if started == Start.SKIP:
				queue.pop_front()
		else:
			var it: Interior = interiors[id]
			if it.build_step():
				queue.pop_front()
				_finish(id, it)
		spent = float(Time.get_ticks_usec() - t0) / 1000.0
		if spent >= budget_ms:
			break
	last_build_ms = spent
	max_build_ms = maxf(max_build_ms, spent)


## První krok: plán interiéru a prázdný uzel. SKIP = budova interiér nedostane (kulisa, neznámé id),
## PENDING = plán se ještě počítá ve vlákně.
func _start(id: int) -> Start:
	if not _plans.has(id):
		if not _plan_async(id):
			return Start.SKIP
		if not _plans.has(id):
			return Start.PENDING
	var plan: Dictionary = _plans[id]
	if bool(plan["prop"]):
		_props[id] = true
		return Start.SKIP
	var it := Interior.new()
	it.setup(plan, _seed(), diff)
	it.stepwise = true
	it.visible = false
	var b := _building(id)
	var color: Color = b["color"]
	it.exterior_color = color
	it.roof_color = color.darkened(0.15)
	add_child(it)
	interiors[id] = it
	return Start.STARTED


## Plán budovy `id` se počítá ve vlákně (Plan.make trvá až ~17 ms, škubnutí při vzniku). Vrátí false pro
## neznámé id. Hotový plán uloží do `_plans`; jiný rozpočítaný plán nejdřív dokončí a uloží.
func _plan_async(id: int) -> bool:
	if _plan_thread != null:
		if _plan_thread.is_alive():
			return true
		_join_plan_thread()
		if _plans.has(id):
			return true
	var b := _building(id)
	if b.is_empty():
		return false
	var rules := _rules()
	var floors := maxi(1, int(round(float(b["height"]) / CityMetrics.FLOOR_HEIGHT)))
	var ring: PackedVector2Array = b["ring"]
	var doors: Array = (b["doors"] as Array).duplicate(true)
	var type := String(b["type"])
	var seed_value := _seed()
	var tune: Dictionary = (rules.plan_tune() if rules != null else {}).duplicate(true)
	_plan_thread = Thread.new()
	_plan_thread_id = id
	var err := _plan_thread.start(func() -> Dictionary:
		return Plan.make(ring, floors, doors, type, seed_value, str(id), tune))
	if err != OK:
		_plan_thread = null
		_plans[id] = Plan.make(ring, floors, doors, type, seed_value, str(id), tune)
	return true


## Počká na vlákno plánu (po `is_alive() == false` hned) a uloží výsledek.
func _join_plan_thread() -> void:
	if _plan_thread == null:
		return
	var plan: Dictionary = _plan_thread.wait_to_finish()
	_plans[_plan_thread_id] = plan
	_plan_thread = null
	_plan_thread_id = -1


func _exit_tree() -> void:
	_join_plan_thread()


## Semínko interiérů: z kódu města, ať stejné město má stejné interiéry.
func _seed() -> int:
	return absi(hash(_level.code)) % 2147483647


func _building(id: int) -> Dictionary:
	var list: Array = _level.plan["buildings"]
	if id >= 0 and id < list.size() and int((list[id] as Dictionary)["id"]) == id:
		return list[id]
	for b: Dictionary in list:
		if int(b["id"]) == id:
			return b
	return {}


## Hotový interiér: ukázat skořepinu, skrýt budovu v dlaždici, vypnout její kolizi, vrátit předměty.
func _finish(id: int, it: Interior) -> void:
	it.visible = true
	_set_city_building(id, false)
	_restore_items(id)
	Events.interior_spawned.emit(it.building_id)


## Zánik: zapsat položené předměty (`store`), zahodit uzel, vrátit budovu do dlaždice.
func _drop(id: int, store: bool) -> void:
	var it: Interior = interiors.get(id)
	interiors.erase(id)
	queue.erase(id)
	if it == null:
		return
	var was_built := it.built
	if was_built and store:
		_store_items(id, it)
	remove_child(it)
	it.queue_free()
	if was_built:
		_set_city_building(id, true)
		Events.interior_dropped.emit(it.building_id)


func _set_city_building(id: int, solid: bool) -> void:
	var entries: Dictionary = _level.build_stats.get("buildings", {})
	if entries.has(id):
		CityBuilder.set_building_solid(entries[id], solid)
	var mat := _level.build_stats.get("material") as ShaderMaterial
	if mat == null:
		return
	var hidden: Array = []
	for i: int in interiors:
		if (interiors[i] as Interior).built:
			hidden.append(i)
	CityBuilder.set_hidden_ids(mat, hidden)


## Zahodí všechny interiéry (nové město nebo nový pokus). `city_alive` = dlaždice ještě existují.
func clear(city_alive: bool) -> void:
	for id: int in interiors.keys():
		if city_alive:
			_drop(id, false)
		else:
			var it: Interior = interiors[id]
			remove_child(it)
			it.queue_free()
	interiors.clear()
	queue.clear()
	_evict_t.clear()
	_dist.clear()
	diff = BuildingDiff.new()


func _on_city_built() -> void:
	# Staré dlaždice zahodilo město samo, interiéry patří ke starému výřezu.
	clear(false)
	_join_plan_thread()
	_plans.clear()
	_props.clear()
	max_build_ms = 0.0


func _on_attempt_started(_index: int, _quick: bool) -> void:
	clear(true)


# --- Položené předměty (pravidlo 10) ---------------------------------------------------------------

func _store_items(id: int, it: Interior) -> void:
	var records: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("item"):
		var item := node as PickupItem
		if item == null or item.holder != null or item.broken or not item.visible or item.data == null:
			continue
		if not Life.contains(it.plan, it.transform, item.global_position):
			continue
		records.append({"path": item.data.resource_path, "pos": item.global_position,
			"yaw": item.global_rotation.y, "hits": item.hits})
		item.remove_from_group("item")
		item.queue_free()
	diff.record_items(str(id), records)


func _restore_items(id: int) -> void:
	for rec: Dictionary in diff.take_items(str(id)):
		var data := load(String(rec["path"])) as ItemData
		if data == null:
			continue
		var item := ItemScene.instantiate() as PickupItem
		item.data = data
		item.name = "InteriorItem_%d_%d" % [id, get_child_count()]
		item.position = rec["pos"]
		item.rotation.y = float(rec["yaw"])
		add_child(item)
		item.hits = int(rec["hits"])


# --- Pravidlo 7: zombie v opuštěném interiéru -------------------------------------------------------

func _evict(dt: float, drop_r: float, evict_s: float) -> void:
	var player := Actors.first_player(get_tree())  # dočasně místní hráč (co-op), viz Actors.first_player
	var field := player.get_node_or_null("ViewField") as ViewField if player != null else null
	var keep := {}
	for z in Actors.zombies(get_tree()):
		var zombie := z as Zombie
		if zombie == null or not zombie.active:
			continue
		var id := interior_at(zombie.global_position)
		# Domov nezaniká, zombie v něm zůstane (pravidlo 45).
		if id < 0 or id == _home_id():
			continue
		var key := zombie.get_instance_id()
		var far := float(_dist.get(id, 0.0)) > drop_r
		var seen := field != null and field.is_shown(zombie)
		var t := Life.evict_timer(float(_evict_t.get(key, 0.0)), dt, far, Life.is_calm(zombie.state), seen)
		if Life.should_evict(t, evict_s) and _move_out(zombie, interiors[id], field):
			t = 0.0
		keep[key] = t
	_evict_t = keep


## Přesune zombii před nejbližší vstupní dveře mimo dohled hráče. false = všechny v dohledu (počká se).
func _move_out(zombie: Zombie, it: Interior, field: ViewField) -> bool:
	var exits := Life.entry_exits(it.plan, it.transform)
	var pts := PackedVector2Array()
	var hidden: Array = []
	for e: Dictionary in exits:
		var p: Vector3 = e["pos"]
		pts.append(Vector2(p.x, p.z))
		hidden.append(field == null or field.occluded(p) or not field.sees_point(p))
	var from := Vector2(zombie.global_position.x, zombie.global_position.z)
	var i := Life.pick_exit(pts, from, hidden)
	if i < 0:
		return false
	zombie.activate((exits[i]["pos"] as Vector3) + Vector3(0.0, EXIT_Y, 0.0), float(exits[i]["yaw"]), 0.0)
	return true


# --- Rozdíly budov (pravidlo 10, stejné jako testovací ulice) ---------------------------------------

func find_door(door_id: String) -> Door:
	for id: int in interiors:
		var it: Interior = interiors[id]
		if it.doors.has(door_id):
			return it.doors[door_id]
	return null


func _on_door_state_changed(_building_id: String, door_id: String, _state: int, _actor: Node3D) -> void:
	var door := find_door(door_id)
	if door != null:
		diff.record(door_id, door.state, door.pried, door.pry_progress)


func _on_door_pry_changed(_player: Node3D, door: Node3D, _started: bool, _progress: float) -> void:
	var d := door as Door
	if d != null:
		diff.record(d.door_id, d.state, d.pried, d.pry_progress)


func _on_barricade_changed(_opening: Node3D, opening_id: String, damage: float, boards: int, glass: bool) -> void:
	if opening_id != "":
		diff.record_opening(opening_id, damage, boards, glass)


func _on_curtain_changed(opening_id: String, covered: bool) -> void:
	if opening_id != "":
		diff.record_curtain(opening_id, covered)


func _on_furniture_moved(_furniture: Node3D, furniture_id: String, pos: Vector3, yaw: float) -> void:
	if furniture_id != "":
		diff.record_furniture(furniture_id, pos, yaw)


func _on_container_state_changed(container_id: String, state: int) -> void:
	diff.record_container(container_id, state, LootState.items_of(container_id))


# --- Ladění (F3, pravidlo 29) -----------------------------------------------------------------------

## {alive: hotové interiéry, queue: délka fronty stavby, last_ms, max_ms}.
func stats() -> Dictionary:
	var n := 0
	for id: int in interiors:
		if (interiors[id] as Interior).built:
			n += 1
	return {"alive": n, "queue": queue.size(), "last_ms": last_build_ms, "max_ms": max_build_ms}


## Řádek pro F3 (pravidlo 29): živé interiéry, fronta stavby, čas stavby a id budovy pod kurzorem.
func debug_text() -> String:
	var s := stats()
	var under := -1
	var cam := get_viewport().get_camera_3d()
	if cam != null and _level != null:
		var mouse := get_viewport().get_mouse_position()
		under = Life.building_under_ray(_level.plan.get("buildings", []), cam.project_ray_origin(mouse),
			cam.project_ray_normal(mouse))
	var tag := ""
	if under >= 0:
		tag = " (interiér)" if interiors.has(under) else (" (kulisa)" if _props.has(under) else "")
	return "interiéry: živé %d  fronta %d  stavba %.1f / max %.1f ms  budova pod kurzorem: %s%s" % [
		int(s["alive"]), int(s["queue"]), float(s["last_ms"]), float(s["max_ms"]),
		str(under) if under >= 0 else "-", tag]
