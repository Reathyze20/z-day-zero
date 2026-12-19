extends "res://tests/test_case.gd"
## Bot scénářů (tools/bot_runs.py): čistá logika plánu, řízení a míření (`BotPlan`).

const BotPlan := preload("res://scripts/debug/bot_plan.gd")
const PlayerScript := preload("res://scenes/player/player.gd")


## Vstup pohybu od bota dá přes `Player.camera_relative` přesně směr k cíli (kamera otočená o 45°).
func test_move_input_inverts_camera_relative() -> void:
	var yaw := deg_to_rad(45.0)
	var input := BotPlan.move_input(Vector2(3.0, -4.0), yaw)
	var world := PlayerScript.camera_relative(input, yaw)
	assert_vec_almost_eq(world, Vector3(0.6, 0.0, -0.8), 0.001)


## Tanec kolem překážky: bot se drží na elipse naproti zombii; když už naproti je, stojí (null).
func test_dance_moves_along_ellipse_to_the_far_side() -> void:
	var c := Vector2(0.0, 0.0)
	var r := Vector2(2.0, 2.0)
	assert_eq(BotPlan.dance_target(c, r, Vector2(2.0, 0.0), Vector2(-5.0, 0.1), 0.5, 0.2), null)
	var p: Variant = BotPlan.dance_target(c, r, Vector2(2.0, 0.0), Vector2(0.0, 5.0), 0.5, 0.2)
	assert_true(p is Vector2)
	assert_almost_eq((p as Vector2).x, 2.0 * cos(-0.5), 0.001)
	assert_almost_eq((p as Vector2).y, 2.0 * sin(-0.5), 0.001)
	# Na protáhlé elipse (auto 2 × 4,4 m) leží bod na elipse, ne na kružnici.
	var q: Vector2 = BotPlan.dance_target(Vector2(9.0, 8.0), Vector2(2.2, 3.4), Vector2(11.2, 8.0),
		Vector2(9.0, 15.0), 0.5, 0.2)
	assert_almost_eq(pow((q.x - 9.0) / 2.2, 2.0) + pow((q.y - 8.0) / 3.4, 2.0), 1.0, 0.001)
	assert_true(q.y < 8.0, "utíká od zombie na jihu (z = 15) na sever")


## Míření jako QA přes MCP: kurzor kolem cíle s normální chybou σ; stejné semínko = stejné rány.
func test_aim_point_has_gaussian_error_and_is_repeatable() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	assert_eq(BotPlan.aim_point(Vector2(1.0, 2.0), 0.0, rng), Vector2(1.0, 2.0))
	var sum_sq := 0.0
	var n := 4000
	for i in n:
		var p := BotPlan.aim_point(Vector2.ZERO, 0.3, rng)
		sum_sq += p.x * p.x + p.y * p.y
	assert_almost_eq(sqrt(sum_sq / (2.0 * n)), 0.3, 0.02, "σ na osu")
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	assert_eq(BotPlan.aim_point(Vector2.ONE, 0.3, a), BotPlan.aim_point(Vector2.ONE, 0.3, b))


## Kontrola scénáře: chybějící jméno, limit, neznámý krok nebo krok bez povinného klíče je chyba.
func test_validate_reports_bad_scenarios() -> void:
	var ok := {"id": "H1", "name": "pillar_walk", "limit": 20.0, "start": {"player": [-0.6, -9.0]},
		"steps": [{"do": "dance", "center": [-2.0, -9.0], "radius": [1.4, 1.4], "mode": "walk"},
			{"do": "goto", "path": [[0.0, 0.0], [1.0, 1.0]], "mode": "sprint"}, {"do": "stand", "until": "search"},
			{"do": "pickup", "item": "knife"}, {"do": "fight", "swings": 2, "click_dist": [1.3, 2.9]},
			{"do": "spawn_second"}, {"do": "goto", "path": [[2.0, 0.0]], "mode": "run"}]}
	assert_eq(BotPlan.validate(ok), PackedStringArray())
	var bad := {"id": "X", "steps": [{"do": "fly"}, {"do": "goto"}, {"do": "goto", "path": [[0, 0]], "mode": "jog"},
		{"do": "stand", "until": "never"}, {"do": "pickup"}, {"do": "fight", "click_dist": [2.9, 1.3]}]}
	var errors := BotPlan.validate(bad)
	assert_eq(errors.size(), 8, "\n".join(errors))
	assert_true(" ".join(errors).contains("click_dist"))
	assert_true(" ".join(errors).contains("fly"))


## Skutečný katalog scénářů bota: načte se, každý scénář projde kontrolou, jména i ID jsou jedinečná.
func test_bot_scenarios_file_is_valid() -> void:
	var scenarios := BotPlan.load_scenarios(FileAccess.get_file_as_string(BotPlan.SCENARIOS_FILE))
	assert_true(scenarios.size() >= 20, "počet scénářů %d" % scenarios.size())
	var names := {}
	var ids := {}
	for s: Dictionary in scenarios:
		assert_eq(BotPlan.validate(s), PackedStringArray())
		names[s["name"]] = true
		ids[s["id"]] = true
	assert_eq(names.size(), scenarios.size(), "jedinečná jména")
	assert_eq(ids.size(), scenarios.size(), "jedinečná ID")
	assert_eq(String(BotPlan.find(scenarios, "car_walk").get("id", "")), "H2")
	assert_true(BotPlan.find(scenarios, "nic").is_empty())
	assert_eq(BotPlan.load_scenarios("{rozbité"), [])


## Úder s předstihem: zombie, která se blíží, musí být v dosahu až ve chvíli zásahu
## (reakce + čas do zásahu), ne v okamžiku rozhodnutí.
func test_swing_leads_an_approaching_zombie() -> void:
	# Stojí 2 m daleko, dosah 1,2: bez pohybu ještě ne.
	assert_true(not BotPlan.should_swing(2.0, 0.0, 0.3, 1.2))
	# Blíží se 4,5 m/s, do zásahu 0,3 s → za tu dobu ujde 1,35 m, v dosahu bude.
	assert_true(BotPlan.should_swing(2.0, 4.5, 0.3, 1.2))
	# Vzdaluje se (odhoz): záporná rychlost nepomáhá, rozhoduje jen vzdálenost.
	assert_true(not BotPlan.should_swing(1.5, -2.0, 0.3, 1.2))
	assert_true(BotPlan.should_swing(1.1, -2.0, 0.3, 1.2))


## Krok `fight` s `click_dist` (sekce 12.3 obrany): bot klikne, až je zombie blíž než vzdálenost
## vylosovaná z rozmezí [min, max], jako člověk v playtestu 3. Bez rozmezí se řídí `should_swing`.
func test_click_distance_from_range() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		var d := BotPlan.click_distance({"click_dist": [1.3, 2.9]}, rng)
		assert_true(d >= 1.3 and d <= 2.9, "z rozmezí: %.2f" % d)
	assert_almost_eq(BotPlan.click_distance({}, rng), -1.0, 0.0001, "bez rozmezí")


## Bod za zády zombie (konvence Player.yaw_towards: yaw 0 = dívá se k −Z).
func test_behind_point_is_opposite_to_facing() -> void:
	var a := BotPlan.behind_point(Vector2(2.0, 3.0), 0.0, 1.5)
	assert_vec_almost_eq(Vector3(a.x, 0.0, a.y), Vector3(2.0, 0.0, 4.5))
	# yaw π/2 = dívá se k −X, záda k +X.
	var b := BotPlan.behind_point(Vector2.ZERO, PI / 2.0, 2.0)
	assert_vec_almost_eq(Vector3(b.x, 0.0, b.y), Vector3(2.0, 0.0, 0.0))


## Periferie P6 (periferni_videni.md, sekce 9): start `hold`, `zombie_yaw`, `zombie_deaf`, přepis
## `zombie_tune`, `stand` se `spin` a `repeat_steps`. Neplatné hodnoty kontrola nahlásí.
func test_validate_peripheral_options() -> void:
	var ok := {"id": "P6c", "name": "peri_spin", "limit": 6.0, "repeat_steps": true,
		"start": {"player": [0.3, 6.3], "zombie": [5.0, 8.0], "zombie_state": "hold", "zombie_yaw": 0.0,
			"zombie_deaf": true, "zombie_tune": {"tune_peripheral_range": 0.0}},
		"steps": [{"do": "stand", "spin": 12.57, "time": 0.4}]}
	assert_eq(BotPlan.validate(ok), PackedStringArray())
	var bad := {"id": "X", "name": "x", "limit": 6.0, "repeat_steps": "ano",
		"start": {"zombie_state": "sleep", "zombie_yaw": "sever", "zombie_deaf": 1,
			"zombie_tune": {"speed": 2.0, "tune_x": "rychle"}},
		"steps": [{"do": "stand", "spin": "hodně"}]}
	var errors := BotPlan.validate(bad)
	assert_eq(errors.size(), 7, "\n".join(errors))
	assert_true(" ".join(errors).contains("zombie_state"))
	assert_true(" ".join(errors).contains("spin"))


## Přepis `--tune=jméno=hodnota` z příkazové řádky (A/B běh bez periferie): jen `tune_*` s číslem.
func test_parse_tune_arg() -> void:
	assert_eq(BotPlan.parse_tune_arg("tune_peripheral_range=0"), {"tune_peripheral_range": 0.0})
	assert_eq(BotPlan.parse_tune_arg("tune_alert_cooldown=2.5"), {"tune_alert_cooldown": 2.5})
	assert_eq(BotPlan.parse_tune_arg("speed=3"), {})
	assert_eq(BotPlan.parse_tune_arg("tune_x=rychle"), {})
	assert_eq(BotPlan.parse_tune_arg("tune_x"), {})


## Obrana sekce 14 (pravidlo 111, O1z a V1z): taktika „heavy“ nabíjí nápřah do hlavy. Plně nabitý
## pustí, když bude zombie v dosahu při zásahu; nenabitý kopne, když zombie dojde na dosah kopnutí
## dřív (pravidlo 92: RMB nápřah zruší a kopne); ležící zombii dorazí ranou (do hlavy i bez nabití,
## pravidlo 110). Jinak čeká.
func test_heavy_step() -> void:
	var wait := BotPlan.HeavyStep.WAIT
	var release := BotPlan.HeavyStep.RELEASE
	var kick := BotPlan.HeavyStep.KICK
	# Plně nabito: pustí, až bude v dosahu 1,65 m za čas do zásahu 0,37 s.
	assert_eq(BotPlan.heavy_step(1.0, 3.0, 0.0, false, 1.65, 0.37, 1.3, 0.25), wait, "daleko a stojí")
	assert_eq(BotPlan.heavy_step(1.0, 2.5, 3.0, false, 1.65, 0.37, 1.3, 0.25), release, "doběhne do dosahu")
	assert_eq(BotPlan.heavy_step(1.0, 1.5, 0.0, false, 1.65, 0.37, 1.3, 0.25), release, "v dosahu")
	# Nenabito: kopne, když zombie dojde do 1,3 m za nápřah kopnutí 0,25 s, jinak čeká na nabití.
	assert_eq(BotPlan.heavy_step(0.5, 1.5, 0.0, false, 1.65, 0.37, 1.3, 0.25), wait, "v dosahu úderu, ne kopu")
	assert_eq(BotPlan.heavy_step(0.5, 1.5, 3.0, false, 1.65, 0.37, 1.3, 0.25), kick, "dobíhá na kopnutí")
	assert_eq(BotPlan.heavy_step(0.5, 1.2, 0.0, false, 1.65, 0.37, 1.3, 0.25), kick, "na dosah kopnutí")
	# Ležící: dorazit ranou, nekopat.
	assert_eq(BotPlan.heavy_step(0.2, 1.2, 0.0, true, 1.65, 0.37, 1.3, 0.25), release, "ležící v dosahu")
	assert_eq(BotPlan.heavy_step(0.2, 2.5, 0.0, true, 1.65, 0.37, 1.3, 0.25), wait, "ležící daleko: dojít")


## Taktika „heavy“ před nápřahem: kopne místo nápřahu, když zombie dojde na dosah kopnutí `kick_reach`
## dřív, než se nápřah nabije (`charge_time`). Ležící zombii nekope (dorazí ranou).
func test_kick_first() -> void:
	assert_true(BotPlan.kick_first(2.5, 4.0, false, 0.5, 1.3), "dobíhá 4 m/s, za 0,5 s je na 0,5 m")
	assert_true(not BotPlan.kick_first(3.5, 2.0, false, 0.5, 1.3), "pomalu: nápřah se stihne")
	assert_true(not BotPlan.kick_first(2.0, 0.0, false, 0.5, 1.3), "stojí mimo dosah kopu")
	assert_true(BotPlan.kick_first(1.2, 0.0, false, 0.5, 1.3), "už na dosah kopu")
	assert_true(not BotPlan.kick_first(1.2, 0.0, true, 0.5, 1.3), "ležící: dorazit")


	for tactic: String in ["heavy", "kick"]:
		var ok := {"id": "O1z", "name": "fight_heavy", "limit": 30.0, "steps": [{"do": "fight", "aim": tactic}]}
		assert_eq(BotPlan.validate(ok), PackedStringArray(), tactic)
	var bad := {"id": "O1z", "name": "fight_zones", "limit": 30.0, "steps": [{"do": "fight", "aim": "zones"}]}
	assert_true(" ".join(BotPlan.validate(bad)).contains("aim"), "taktika zones je zrušená")


## Rvačka (0.0.3e+, pravidlo 26 a boti G1–G2): krok `grapple` (method rmb|lmb|combo|none, reaction,
## stamina), `grab_mode` 0–2, `end_on_grapple` a druhá zombie na místě (`spawn_second` s `at`).
func test_validate_grapple_options() -> void:
	var ok := {"id": "G2", "name": "grapple_two", "limit": 20.0, "grab_mode": 1, "end_on_grapple": false,
		"steps": [{"do": "spawn_second", "at": [2.0, -8.0]},
			{"do": "grapple", "method": "combo", "reaction": 0.3, "stamina": 0.0}]}
	assert_eq(BotPlan.validate(ok), PackedStringArray())
	var bad := {"id": "X", "name": "x", "limit": 6.0, "grab_mode": 3, "end_on_grapple": "ano",
		"steps": [{"do": "spawn_second", "at": [2.0]},
			{"do": "grapple", "method": "kousnout", "reaction": -1.0, "stamina": 150.0}]}
	var errors := BotPlan.validate(bad)
	assert_eq(errors.size(), 6, "\n".join(errors))
	assert_true(" ".join(errors).contains("method"))
	assert_true(" ".join(errors).contains("grab_mode"))


## B1 ve městě (sireni.md 15.8): body obdélníku domova od nejvzdálenějšího od kotvy, mřížka po `step` m
## s okrajem `step` / 2 (body leží uvnitř).
func test_hide_candidates_farthest_from_anchor_first() -> void:
	var rect := Rect2(0, 0, 10, 4)
	var pts := BotPlan.hide_candidates(rect, Vector2(-20, 2), 2.0)
	assert_eq(pts.size(), 10, "mřížka 5 × 2")
	assert_true(pts[0].is_equal_approx(Vector2(9, 1)) or pts[0].is_equal_approx(Vector2(9, 3)), "nejdál od kotvy: %s" % pts[0])
	for p in pts:
		assert_true(rect.has_point(p), "bod %s v obdélníku" % p)
	for i in pts.size() - 1:
		assert_true(pts[i].distance_to(Vector2(-20, 2)) >= pts[i + 1].distance_to(Vector2(-20, 2)) - 0.0001, "seřazeno")


## Obálka diagonálního domova zasahuje do sousední zóny; B1 smí stát jen v zóně domova (jinak je zónou hráče jiná zóna).
func test_hide_candidates_only_inside_home_zone() -> void:
	var rect := Rect2(0, 0, 10, 4)
	var zone := PackedVector2Array([Vector2(-50, -50), Vector2(6, -50), Vector2(6, 50), Vector2(-50, 50)])
	var pts := BotPlan.hide_candidates(rect, Vector2(-20, 2), 2.0, zone)
	assert_eq(pts.size(), 6, "jen sloupce x 1, 3, 5")
	for p in pts:
		assert_true(p.x < 6.0, "bod %s v zóně domova" % p)
	assert_true(is_equal_approx(pts[0].x, 5.0), "nejdál od kotvy uvnitř zóny: %s" % pts[0])
