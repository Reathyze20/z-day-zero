extends "res://tests/test_case.gd"
## Dveře (Tělo a útěk 32–40, Interiéry 17–23, 26–27): čistá logika `door_logic.gd`.

const DoorLogic := preload("res://scripts/building/door_logic.gd")


func _tune(quiet: int = 0) -> Dictionary:
	var t := DoorLogic.default_tune()
	t["quiet_close"] = quiet
	return t


## Projede akci po krocích `dt`, E držené do `hold_until` s. Vrací poslední krok s výsledkem
## (nebo poslední krok) a čas `at` a součet `ticks`.
func _run(action: int, hold_until: float, tune: Dictionary, dt: float = 0.05, max_t: float = 10.0,
		progress: float = 0.0) -> Dictionary:
	var act := DoorLogic.start(action, progress)
	var t := 0.0
	var ticks := 0
	while t < max_t:
		t += dt
		act = DoorLogic.step(act, dt, t <= hold_until + 0.0001, tune)
		ticks += int(act["ticks"])
		if bool(act["done"]):
			break
	act["at"] = t
	act["ticks_total"] = ticks
	return act


## Pravidlo 32: do 1,5 m a ±60° od směru pohledu.
func test_can_use_needs_reach_and_facing() -> void:
	var door := Vector3(0.0, 0.0, -1.0)
	# yaw 0 = pohled do −Z.
	assert_true(DoorLogic.can_use(Vector3.ZERO, 0.0, door, 1.5, 60.0), "před dveřmi")
	assert_true(not DoorLogic.can_use(Vector3(0.0, 0.0, 1.0), 0.0, door, 1.5, 60.0), "2 m daleko")
	assert_true(not DoorLogic.can_use(Vector3.ZERO, PI, door, 1.5, 60.0), "zády")
	assert_true(DoorLogic.can_use(Vector3.ZERO, deg_to_rad(55.0), door, 1.5, 60.0), "55°")
	assert_true(not DoorLogic.can_use(Vector3.ZERO, deg_to_rad(70.0), door, 1.5, 60.0), "70°")


## Pravidla 33, 34, 19: stisk podle stavu.
func test_press_action_by_state() -> void:
	assert_eq(DoorLogic.press_action(DoorLogic.State.CLOSED), DoorLogic.Action.OPENING)
	assert_eq(DoorLogic.press_action(DoorLogic.State.OPEN), DoorLogic.Action.SLAMMING)
	assert_eq(DoorLogic.press_action(DoorLogic.State.LOCKED), DoorLogic.Action.PRYING)


## Pravidlo 33: otevření za 0,3 s bez hluku, i když hráč E pustí hned.
func test_open_takes_open_time() -> void:
	var r := _run(DoorLogic.Action.OPENING, 0.05, _tune())
	assert_eq(int(r["result"]), DoorLogic.Result.OPENED)
	assert_almost_eq(float(r["at"]), 0.3, 0.051)
	assert_almost_eq(float(r["noise"]), 0.0, 0.0001)


## Pravidlo 34: zabouchnutí za 0,25 s s hlukem 10 m.
func test_slam_takes_slam_time_with_noise() -> void:
	var r := _run(DoorLogic.Action.SLAMMING, 0.1, _tune())
	assert_eq(int(r["result"]), DoorLogic.Result.SLAMMED)
	assert_almost_eq(float(r["at"]), 0.25, 0.051)
	assert_almost_eq(float(r["noise"]), 10.0, 0.0001)


## Pravidlo 40 vypnuté (P1): držení E nic nemění, zabouchne se za 0,25 s.
func test_slam_ignores_hold_without_quiet_close() -> void:
	var r := _run(DoorLogic.Action.SLAMMING, 5.0, _tune(0))
	assert_eq(int(r["result"]), DoorLogic.Result.SLAMMED)
	assert_almost_eq(float(r["at"]), 0.25, 0.051)


## Pravidlo 40 (P2): podržení přes 0,4 s zavře potichu za 1 s s hlukem 2 m.
func test_quiet_close_when_held() -> void:
	var r := _run(DoorLogic.Action.SLAMMING, 5.0, _tune(1))
	assert_eq(int(r["result"]), DoorLogic.Result.QUIET_CLOSED)
	assert_almost_eq(float(r["at"]), 1.0, 0.051)
	assert_almost_eq(float(r["noise"]), 2.0, 0.0001)


## Pravidlo 40 (P2): puštění mezi 0,25 a 0,4 s zabouchne hned po puštění.
func test_quiet_close_release_early_slams() -> void:
	var r := _run(DoorLogic.Action.SLAMMING, 0.32, _tune(1))
	assert_eq(int(r["result"]), DoorLogic.Result.SLAMMED)
	assert_almost_eq(float(r["at"]), 0.35, 0.051)


## Pravidla 19, 21: páčení 4 s, hluk každou celou sekundu (1, 2, 3), prasknutí s hlukem 22 m.
func test_pry_ticks_and_breaks() -> void:
	var r := _run(DoorLogic.Action.PRYING, 10.0, _tune(), 0.1)
	assert_eq(int(r["result"]), DoorLogic.Result.PRIED)
	assert_almost_eq(float(r["at"]), 4.0, 0.11)
	assert_eq(int(r["ticks_total"]), 3)
	assert_almost_eq(float(r["noise"]), 22.0, 0.0001)


## Pravidlo 20: puštění páčení přeruší, postup zůstane a další páčení pokračuje.
func test_pry_release_keeps_progress() -> void:
	var r := _run(DoorLogic.Action.PRYING, 1.5, _tune(), 0.1)
	assert_eq(int(r["result"]), DoorLogic.Result.NONE)
	assert_true(bool(r["done"]))
	assert_almost_eq(float(r["progress"]), 1.5, 0.11)
	var again := _run(DoorLogic.Action.PRYING, 10.0, _tune(), 0.1, 10.0, float(r["progress"]))
	assert_eq(int(again["result"]), DoorLogic.Result.PRIED)
	assert_almost_eq(float(again["at"]), 2.5, 0.21)


## Pravidlo 22: výchylka 0–8°.
func test_pry_tilt() -> void:
	assert_almost_eq(DoorLogic.pry_tilt_deg(0.0, 4.0), 0.0, 0.0001)
	assert_almost_eq(DoorLogic.pry_tilt_deg(2.0, 4.0), 4.0, 0.0001)
	assert_almost_eq(DoorLogic.pry_tilt_deg(9.0, 4.0), 8.0, 0.0001)


## Pravidlo 35: zombie v otvoru nebo do 0,8 m od něj zabouchnutí zablokuje.
func test_slam_blocked_by_zombie_near_opening() -> void:
	var a := Vector3(-0.5, 0.0, 0.0)
	var b := Vector3(0.5, 0.0, 0.0)
	var near: Array[Vector3] = [Vector3(0.3, 0.0, 0.7)]
	var far: Array[Vector3] = [Vector3(0.0, 0.0, 1.0), Vector3(1.4, 0.0, 0.0)]
	var inside: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]
	assert_true(DoorLogic.slam_blocked(a, b, near, 0.8), "0,7 m před otvorem")
	assert_true(DoorLogic.slam_blocked(a, b, inside, 0.8), "v otvoru")
	assert_true(not DoorLogic.slam_blocked(a, b, far, 0.8), "1 m daleko")


## Pravidla 37 a 26: bouchá do překážky u konce cesty, za kterou je cíl.
func test_bang_barrier_needs_target_behind() -> void:
	var barriers := [
		{"pos": Vector3(0.0, 0.0, 0.0), "normal": Vector3(0.0, 0.0, 1.0)},
		{"pos": Vector3(5.0, 0.0, 0.0), "normal": Vector3(1.0, 0.0, 0.0)},
	]
	var end := Vector3(0.2, 0.0, 0.6)
	assert_eq(DoorLogic.bang_barrier(end, Vector3(0.0, 0.0, -4.0), barriers, 1.5), 0, "cíl za dveřmi")
	assert_eq(DoorLogic.bang_barrier(end, Vector3(0.0, 0.0, 4.0), barriers, 1.5), -1, "cíl na stejné straně")
	assert_eq(DoorLogic.bang_barrier(Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -4.0), barriers, 1.5), -1,
		"dveře moc daleko")


## Pravidlo 27 interiérů: okno nad 1,5 m od nohou je mimo dosah.
func test_window_reachable() -> void:
	assert_true(DoorLogic.window_reachable(0.9, 0.0))
	assert_true(DoorLogic.window_reachable(1.5, 0.0))
	assert_true(not DoorLogic.window_reachable(3.9, 0.0), "okno v patře")
	assert_true(DoorLogic.window_reachable(3.9, 3.0), "zombie v patře")


## Bod bouchání leží před otvorem na straně zombie.
func test_bang_spot_on_zombie_side() -> void:
	var spot := DoorLogic.bang_spot(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.3, 0.0, -2.0), 0.6)
	assert_vec_almost_eq(spot, Vector3(0.0, 0.0, -0.6), 0.0001)


## Pravidla 37 a 26: cíl je nedosažitelný → zombie jde k zavřeným dveřím, přes které je k cíli nejblíž
## (cesta k nim + vzdušně dál k cíli); okno jen, když cíl vidí; nedosažitelné překážky ne.
func test_detour_barrier_picks_shortest_way_through() -> void:
	var target := Vector3(0.0, 0.0, -5.0)
	var barriers: Array = [
		{"pos": Vector3(0.0, 0.0, 0.0), "normal": Vector3(0.0, 0.0, 1.0), "window": false},
		{"pos": Vector3(0.0, 0.0, -10.0), "normal": Vector3(0.0, 0.0, -1.0), "window": false},
		{"pos": Vector3(0.0, 0.0, -4.0), "normal": Vector3(1.0, 0.0, 0.0), "window": true},
	]
	assert_eq(DoorLogic.detour_barrier(target, barriers, [6.0, 30.0, 2.0], false), 0, "vstupní dveře")
	assert_eq(DoorLogic.detour_barrier(target, barriers, [6.0, 30.0, 2.0], true), 2, "okno, když cíl vidí")
	assert_eq(DoorLogic.detour_barrier(target, barriers, [INF, 3.0, 2.0], false), 1, "první dveře nedojde")
	assert_eq(DoorLogic.detour_barrier(target, barriers, [INF, INF, 2.0], false), -1, "žádné dveře")
