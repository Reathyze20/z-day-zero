extends "res://tests/test_case.gd"
## Nápřah do hlavy (obrana sekce 14, docs/design/obrana.md, pravidla 107–108): doba nabití podle
## setrvačnosti a krok nápřahu (klik = trup, podržení po plném nabití = hlava). Čísla podle výchozích `tune_*`.

const Aim := preload("res://scripts/player/aim_logic.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")


## Pravidlo 108: nabití = `tune_heavy_charge_time` × (1 + `tune_heavy_charge_inertia` × I_tot).
## Těžká věc se nabíjí déle (židle > páčidlo > nůž).
func test_charge_time_grows_with_inertia() -> void:
	var p := _params()
	assert_almost_eq(Aim.charge_time(0.0, p), 0.5, 0.0001, "bez setrvačnosti = základ")
	assert_almost_eq(Aim.charge_time(2.0, p), 0.5 * (1.0 + 0.3 * 2.0), 0.0001, "I_tot 2")
	var knife := Aim.charge_time(float(_stats("knife", p)["inertia_total"]), p)
	var crowbar := Aim.charge_time(float(_stats("crowbar", p)["inertia_total"]), p)
	var chair := Aim.charge_time(float(_stats("chair", p)["inertia_total"]), p)
	assert_true(knife < crowbar and crowbar < chair, "nůž %.2f < páčidlo %.2f < židle %.2f" % [knife, crowbar, chair])


## Pravidla 107 a 108: s předmětem stisk začne nápřah, puštění udeří. Před plným nabitím je to rána
## do trupu (klik i delší podržení), po plném nabití do hlavy, i po libovolně dlouhém držení.
## Prázdné ruce odstrčí hned při stisku (pravidlo 49).
func test_charge_step_press_charges_release_fires() -> void:
	var idle := Logic.SwingPhase.IDLE
	var s := Aim.aim_state()
	s = Aim.aim_step(s, 0.016, true, false, true, idle, 0.0, 0.5)
	assert_true(s["charging"], "stisk začne nápřah")
	assert_eq(int(s["fire"]), Aim.Fire.NONE, "stisk ještě neudeří")
	assert_almost_eq(Aim.charge_fraction(s, 0.5), 0.0, 0.0001, "nabíjí se od stisku")
	s = Aim.aim_step(s, 0.1, false, true, true, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.QUICK, "klik = trup")
	assert_true(not s["charging"], "po puštění nenabíjí")
	s = Aim.aim_step(Aim.aim_state(), 0.016, true, true, true, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.QUICK, "stisk i puštění v jednom snímku = trup")
	s = Aim.aim_step(Aim.aim_state(), 0.0, true, false, true, idle, 0.0, 0.5)
	s = Aim.aim_step(s, 0.3, false, false, true, idle, 0.0, 0.5)
	assert_almost_eq(Aim.charge_fraction(s, 0.5), 0.6, 0.0001, "nabito 0,3 / 0,5")
	s = Aim.aim_step(s, 0.1, false, true, true, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.QUICK, "puštění před plným nabitím = trup, nic se neztratí")
	s = Aim.aim_step(Aim.aim_state(), 0.0, true, false, true, idle, 0.0, 0.5)
	s = Aim.aim_step(s, 0.5, false, false, true, idle, 0.0, 0.5)
	assert_almost_eq(Aim.charge_fraction(s, 0.5), 1.0, 0.0001, "plně nabito")
	s = Aim.aim_step(s, 3.0, false, false, true, idle, 0.0, 0.5)
	assert_almost_eq(Aim.charge_fraction(s, 0.5), 1.0, 0.0001, "nabití se drží, nepřeteče")
	assert_true(s["charging"], "plný nápřah jde držet libovolně dlouho")
	s = Aim.aim_step(s, 0.016, false, true, true, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.HEAVY, "puštění po plném nabití = hlava")
	s = Aim.aim_step(Aim.aim_state(), 0.016, true, false, false, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.QUICK, "prázdné ruce odstrčí hned při stisku")
	assert_true(not s["charging"], "odstrčení se nenabíjí")


## Pravidlo 47 (zůstává): krátké kliknutí v posledních 0,15 s cyklu je zapamatovaný trup, dřív se zahodí,
## držení přes konec cyklu začne nabíjet až po něm. Stisk během čekání (READY) se zahodí.
func test_charge_step_during_swing_and_ready() -> void:
	var swing := Logic.SwingPhase.SWING
	var idle := Logic.SwingPhase.IDLE
	var s := Aim.aim_step(Aim.aim_state(), 0.016, true, false, true, swing, 0.1, 0.5)
	assert_true(not s["charging"], "během cyklu nenabíjí")
	s = Aim.aim_step(s, 0.016, false, true, true, swing, 0.08, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.QUICK, "kliknutí na konci cyklu = zapamatovaný trup")
	s = Aim.aim_step(Aim.aim_state(), 0.016, true, false, true, swing, 0.5, 0.5)
	s = Aim.aim_step(s, 0.016, false, true, true, swing, 0.48, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.NONE, "kliknutí dřív se zahodí")
	s = Aim.aim_step(Aim.aim_state(), 0.016, true, false, true, swing, 0.5, 0.5)
	s = Aim.aim_step(s, 0.5, false, false, true, swing, 0.0, 0.5)
	assert_true(not s["charging"], "drží, cyklus ještě běží")
	s = Aim.aim_step(s, 0.016, false, false, true, idle, 0.0, 0.5)
	assert_true(s["charging"], "drží přes konec cyklu = nabíjí od konce")
	assert_almost_eq(Aim.charge_fraction(s, 0.5), 0.0, 0.0001, "nabití od konce cyklu")
	var ready := Logic.SwingPhase.READY
	s = Aim.aim_step(Aim.aim_state(), 0.016, true, false, true, ready, 0.0, 0.5)
	s = Aim.aim_step(s, 0.016, false, false, true, idle, 0.0, 0.5)
	assert_true(not s["charging"], "stisk při čekání se zahodí i po něm")
	s = Aim.aim_step(s, 0.016, false, true, true, idle, 0.0, 0.5)
	assert_eq(int(s["fire"]), Aim.Fire.NONE, "ani jeho puštění neudeří")


## Statistiky předmětu arény `id` s parametry `p`.
func _stats(id: String, p: Dictionary) -> Dictionary:
	var item := load("res://data/items/%s.tres" % id) as ItemData
	return Stats.compute(item, Stats.material_constants(item.material), p)


## Výchozí `tune_*` uzlu Melee bez prefixu.
func _params() -> Dictionary:
	var melee: Node = (load("res://scenes/player/melee.gd") as GDScript).new()
	var p: Dictionary = melee.call("params")
	melee.free()
	return p
