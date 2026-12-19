extends "res://tests/test_case.gd"
## Periferní vidění zombie a signál pozornosti (docs/design/periferni_videni.md, sekce 3F a 8).
## Výchozí hodnoty: střed 45°, pásmo 100°, 7 m, plížení 3 m, 0,5 m/s, 1,0 s.

const Peripheral := preload("res://scripts/zombie/peripheral_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const CENTER: float = deg_to_rad(45.0)
const PERI: float = deg_to_rad(100.0)
const RANGE: float = 7.0
const SNEAK_RANGE: float = 3.0
const MIN_SPEED: float = 0.5
const NOTICE: float = 1.0
const EYE := Vector3(0.0, 1.0, 0.0)


## Bod ve vzdálenosti `d` pod úhlem `deg` od směru pohledu (yaw 0 = −Z, kladný úhel doleva).
static func _at(deg: float, d: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(-sin(a) * d, 0.0, -cos(a) * d)


func _glimpse(deg: float, d: float, speed: float, range_m: float = RANGE, wall: bool = false) -> bool:
	return Peripheral.can_glimpse(EYE, 0.0, _at(deg, d), speed, CENTER, PERI, range_m, MIN_SPEED, wall)


## Test 1: pohyb 3,5 m/s, 5 m, 70° zahlédne; na 30° ne (střed řeší `can_see`).
func test_band_sees_moving_player_but_not_center() -> void:
	assert_true(_glimpse(70.0, 5.0, 3.5), "70°, 5 m, chůze")
	assert_true(_glimpse(-70.0, 5.0, 3.5), "druhá strana")
	assert_true(not _glimpse(30.0, 5.0, 3.5), "30° je střed")
	assert_true(not Peripheral.in_band(EYE, 0.0, _at(30.0, 5.0), CENTER, PERI), "střed není pásmo")


## Test 2: hranice úhlu 99° ano, 101° ne; 120° ani 180° ne.
func test_band_angle_limits() -> void:
	assert_true(_glimpse(99.0, 5.0, 3.5), "99°")
	assert_true(_glimpse(-99.0, 5.0, 3.5), "−99°")
	assert_true(not _glimpse(101.0, 5.0, 3.5), "101°")
	assert_true(not _glimpse(120.0, 5.0, 3.5), "120°")
	assert_true(not _glimpse(180.0, 5.0, 3.5), "za zády")
	assert_true(Peripheral.in_band(EYE, PI * 0.5, _at(140.0, 5.0), CENTER, PERI), "počítá od směru pohledu")


## Test 3: dosah chůze 6,9 ano, 7,1 ne; plížení 2,9 ano, 3,1 ne; plížení dosah nezvětší.
func test_band_range_and_sneak_range() -> void:
	assert_true(_glimpse(70.0, 6.9, 3.5), "6,9 m")
	assert_true(not _glimpse(70.0, 7.1, 3.5), "7,1 m")
	var sneak := Peripheral.peripheral_range(RANGE, SNEAK_RANGE, true)
	assert_almost_eq(sneak, 3.0, 0.0001, "plížení 3 m")
	assert_true(_glimpse(70.0, 2.9, 1.6, sneak), "plížení 2,9 m")
	assert_true(not _glimpse(70.0, 3.1, 1.6, sneak), "plížení 3,1 m")
	assert_almost_eq(Peripheral.peripheral_range(RANGE, SNEAK_RANGE, false), 7.0, 0.0001, "chůze 7 m")
	for base: float in [0.0, 2.0, 7.0, 12.0]:
		for sr: float in [0.0, 3.0, 5.0, 20.0]:
			assert_true(Peripheral.peripheral_range(base, sr, true) <= Peripheral.peripheral_range(base, sr, false),
				"plížení nezvětší (%s, %s)" % [base, sr])
	assert_true(not _glimpse(70.0, 1.0, 3.5, 0.0), "dosah 0 = periferie vypnutá")


## Test 4: rychlost 0 a 0,4 ne, 0,5 a 1,6 (plížení) ano.
func test_band_needs_motion() -> void:
	assert_true(not _glimpse(70.0, 2.0, 0.0), "stání / otáčení na místě")
	assert_true(not _glimpse(70.0, 2.0, 0.4), "0,4 m/s")
	assert_true(_glimpse(70.0, 2.0, 0.5), "0,5 m/s")
	assert_true(_glimpse(70.0, 2.0, 1.6), "plížení 1,6 m/s")


## Test 5: zeď mezi nimi zahlédnutí zakáže.
func test_band_never_through_wall() -> void:
	assert_true(not _glimpse(70.0, 5.0, 3.5, RANGE, true), "zeď")
	assert_true(not _glimpse(70.0, 2.0, 1.6, SNEAK_RANGE, true), "zeď zblízka")


## Test 10 (pilíř 2): stojící hráč mimo střed a blízký smysl není zahlédnut nikdy.
func test_pillar_standing_player_never_glimpsed() -> void:
	var count := 0
	for deg in range(46, 181):
		for i in 28:
			var d := 1.6 + 0.2 * float(i)
			for sign_v: float in [1.0, -1.0]:
				count += 1
				assert_true(not _glimpse(float(deg) * sign_v, minf(d, 7.0), 0.0),
					"stojí %d°, %.1f m" % [deg, d])
	assert_true(count > 7000, "prošlo dost bodů")


## Simuluje měřič: `pattern` = [(vidí, doba s)...], krok 1/60 s. Vrací nejvyšší hodnotu a konečnou.
static func _run_meter(pattern: Array, total: float, decay: float = 1.0) -> Vector2:
	var dt := 1.0 / 60.0
	var meter := 0.0
	var peak := 0.0
	var t := 0.0
	var cycle := 0.0
	for p: Array in pattern:
		cycle += float(p[1])
	while t < total - 0.0001:
		var phase := fmod(t, cycle)
		var glimpsing := false
		var acc := 0.0
		for p: Array in pattern:
			acc += float(p[1])
			if phase < acc - 0.0001:
				glimpsing = bool(p[0])
				break
		meter = Peripheral.step_meter(meter, glimpsing, dt, decay)
		peak = maxf(peak, meter)
		t += dt
	return Vector2(peak, meter)


## Test 6: 1,0 s pohybu dosáhne prahu, 0,9 s ne; 0,6 s pohyb + 0,6 s stání = 0; nikdy záporný.
func test_meter_grows_and_decays() -> void:
	assert_true(_run_meter([[true, 10.0]], 1.0).y >= NOTICE - 0.001, "1,0 s dosáhne prahu")
	assert_true(_run_meter([[true, 10.0]], 0.9).y < NOTICE, "0,9 s ne")
	var after := _run_meter([[true, 0.6], [false, 10.0]], 1.2)
	assert_almost_eq(after.y, 0.0, 0.001, "0,6 s pohyb, 0,6 s stání")
	assert_almost_eq(Peripheral.step_meter(0.0, false, 1.0, 1.0), 0.0, 0.0001, "nikdy záporný")
	assert_almost_eq(Peripheral.step_meter(0.5, false, 0.1, 2.0), 0.3, 0.0001, "pokles × decay")
	assert_almost_eq(Peripheral.step_meter(0.5, true, 0.1, 2.0), 0.6, 0.0001, "růst o delta")


## Test 7: přerušovaný pohyb 0,6/0,4 s dosáhne prahu do 6 s, 0,3/0,7 s ani za 20 s.
func test_meter_stutter_patterns() -> void:
	assert_true(_run_meter([[true, 0.6], [false, 0.4]], 6.0).x >= NOTICE, "0,6/0,4 do 6 s")
	assert_true(_run_meter([[true, 0.3], [false, 0.7]], 20.0).x < NOTICE, "0,3/0,7 ani za 20 s")


## Test 8: nikdo pod prahem → −1; dva nad prahem → vyšší měřič, při shodě bližší.
func test_pick_glimpsed() -> void:
	assert_eq(Peripheral.pick_glimpsed([], [], NOTICE), -1, "nikdo")
	assert_eq(Peripheral.pick_glimpsed([0.5, 0.99], [3.0, 2.0], NOTICE), -1, "pod prahem")
	assert_eq(Peripheral.pick_glimpsed([0.5, 1.0], [3.0, 2.0], NOTICE), 1, "práh přesně")
	assert_eq(Peripheral.pick_glimpsed([1.2, 1.05], [5.0, 2.0], NOTICE), 0, "vyšší měřič")
	assert_eq(Peripheral.pick_glimpsed([1.1, 1.1], [5.0, 2.0], NOTICE), 1, "shoda → bližší")


## Test 9: periferie neplatí v CHASE, ATTACK, při omámení a u neaktivní zombie.
func test_active_in_states() -> void:
	assert_true(not Peripheral.active_in(Brain.State.CHASE, false, true), "CHASE")
	assert_true(not Peripheral.active_in(Brain.State.ATTACK, false, true), "ATTACK")
	assert_true(not Peripheral.active_in(Brain.State.WANDER, true, true), "omámená")
	assert_true(not Peripheral.active_in(Brain.State.WANDER, false, false), "neaktivní")
	for s: Brain.State in [Brain.State.WANDER, Brain.State.INVESTIGATE, Brain.State.SEARCH]:
		assert_true(Peripheral.active_in(s, false, true), "stav %d" % s)


## 3F, pravidlo 26: signál se nehraje v CHASE, ATTACK, při omámení a u neaktivní zombie.
func test_alert_not_in_chase_attack_daze() -> void:
	assert_true(not Peripheral.alert_allowed(Brain.State.CHASE, false, true, INF, 2.0), "CHASE")
	assert_true(not Peripheral.alert_allowed(Brain.State.ATTACK, false, true, INF, 2.0), "ATTACK")
	assert_true(not Peripheral.alert_allowed(Brain.State.INVESTIGATE, true, true, INF, 2.0), "omámená")
	assert_true(not Peripheral.alert_allowed(Brain.State.INVESTIGATE, false, false, INF, 2.0), "neaktivní")
	for s: Brain.State in [Brain.State.WANDER, Brain.State.INVESTIGATE, Brain.State.SEARCH]:
		assert_true(Peripheral.alert_allowed(s, false, true, INF, 2.0), "stav %d" % s)


## 3F, pravidlo 26: cooldown mezi dvěma signály téže zombie; 0 = bez omezení.
func test_alert_cooldown() -> void:
	assert_true(not Peripheral.alert_allowed(Brain.State.WANDER, false, true, 1.9, 2.0), "1,9 s po signálu")
	assert_true(Peripheral.alert_allowed(Brain.State.WANDER, false, true, 2.0, 2.0), "2,0 s po signálu")
	assert_true(Peripheral.alert_allowed(Brain.State.WANDER, false, true, 0.0, 0.0), "cooldown 0")
	# Simulace: hluk každých 0,5 s po 10 s, cooldown 2 s → nejvýš 5 signálů.
	var since := INF
	var plays := 0
	var t := 0.0
	while t < 10.0:
		if Peripheral.alert_allowed(Brain.State.INVESTIGATE, false, true, since, 2.0):
			plays += 1
			since = 0.0
		since += 0.5
		t += 0.5
	assert_eq(plays, 5, "10 s, hluk po 0,5 s")


## 3F, pravidlo 28: kapsle bez kosti hlavy se nakloní o `amount` rad ke zdroji (vpředu = −x).
func test_alert_lean_towards_source() -> void:
	assert_vec_almost_eq(Vector3(Peripheral.alert_lean(0.0, 0.1).x, Peripheral.alert_lean(0.0, 0.1).y, 0.0),
		Vector3(-0.1, 0.0, 0.0), 0.0001, "vpředu = předklon")
	var left := Peripheral.alert_lean(PI * 0.5, 0.1)
	assert_almost_eq(left.x, 0.0, 0.0001, "vlevo bez předklonu")
	assert_almost_eq(left.y, 0.1, 0.0001, "vlevo = rotace z +")
	var back := Peripheral.alert_lean(PI, 0.1)
	assert_almost_eq(back.x, 0.1, 0.0001, "vzadu = záklon")
	for a: float in [0.3, 1.2, -2.0, 3.0]:
		assert_almost_eq(Peripheral.alert_lean(a, 0.1).length(), 0.1, 0.0001, "velikost 0,1 rad (%s)" % a)


## Test 11: vztahy výchozích hodnot ze scény zombie (sekce 4): 45 < 100, 3 ≤ 7 ≤ 14, 0,5 < 1,6
## (plížení je pohyb), look_time ≥ notice_time.
func test_scene_defaults_relations() -> void:
	var zombie: Node = load("res://scenes/zombie/zombie.tscn").instantiate()
	var player: Node = load("res://scenes/player/player.tscn").instantiate()
	var center: float = zombie.tune_sight_half_angle
	var peri: float = zombie.tune_peripheral_half_angle
	var peri_range: float = zombie.tune_peripheral_range
	var sneak_range: float = zombie.tune_peripheral_sneak_range
	var sight: float = zombie.tune_sight_range
	var min_speed: float = zombie.tune_peripheral_min_speed
	var look: float = zombie.tune_peripheral_look_time
	var notice: float = zombie.tune_notice_time
	var sneak_speed: float = player.tune_sneak_speed
	zombie.free()
	player.free()
	assert_true(center < peri, "střed %s < pásmo %s" % [center, peri])
	assert_true(sneak_range <= peri_range and peri_range <= sight, "%s ≤ %s ≤ %s" % [sneak_range, peri_range, sight])
	assert_true(min_speed < sneak_speed, "plížení %s je pohyb (min %s)" % [sneak_speed, min_speed])
	assert_true(look >= notice, "ohlédnutí %s ≥ reakce %s" % [look, notice])


## 3F (pilíř): zaražení se připočítá na začátek ohlédnutí. Zombie po zahlédnutí stojí aspoň
## zaražení + otočení + `look_time` ≥ `tune_notice_time`; signál CHASE nezrychlí.
func test_alert_freeze_only_adds_to_look_back() -> void:
	var zombie: Node = load("res://scenes/zombie/zombie.tscn").instantiate()
	var freeze: float = zombie.tune_alert_freeze
	var look: float = zombie.tune_peripheral_look_time
	var notice: float = zombie.tune_notice_time
	var turn: float = zombie.tune_turn_speed
	zombie.free()
	var stand := Peripheral.look_back_stand_time(freeze, deg_to_rad(70.0), turn, look)
	assert_almost_eq(stand, freeze + deg_to_rad(70.0) / turn + look, 0.0001, "součet")
	assert_true(stand >= notice, "stojí %s ≥ reakce %s" % [stand, notice])
	for f: float in [0.0, 0.1, 0.6]:
		assert_true(Peripheral.look_back_stand_time(f, 1.0, turn, look)
			>= Peripheral.look_back_stand_time(0.0, 1.0, turn, look), "zaražení %s jen přidá" % f)


## BUG-28, pravidlo 27: reakční doba středu během zaražení neběží (hlava se ke zdroji smí
## otočit, ale `notice_progress` stojí). Mimo zaražení se chová jako dřív: roste, když vidí, jinak 0.
func test_notice_step_holds_during_alert_freeze() -> void:
	assert_almost_eq(Peripheral.notice_step(0.1, true, false, 0.05), 0.15, 0.0001, "vidí, roste")
	assert_almost_eq(Peripheral.notice_step(0.1, false, false, 0.05), 0.0, 0.0001, "nevidí, nula")
	assert_almost_eq(Peripheral.notice_step(0.1, true, true, 0.05), 0.1, 0.0001, "zaražení, stojí")
	assert_almost_eq(Peripheral.notice_step(0.1, false, true, 0.05), 0.0, 0.0001, "zaražení, nevidí, nula")
	# Simulace 60 Hz: hráč je ve středu od signálu. CHASE nejdřív po zaražení + reakci, ne dřív.
	var freeze := 0.2
	var notice := 0.35
	var dt := 1.0 / 60.0
	var progress := 0.0
	var t := 0.0
	while progress < notice:
		progress = Peripheral.notice_step(progress, true, t < freeze, dt)
		t += dt
	assert_true(t >= freeze + notice - 0.0001, "CHASE za %s s ≥ %s s" % [t, freeze + notice])


## Pravidlo 9: dívání `look_time` se počítá až od chvíle, kdy je tělo natočené k místu (−1 = ještě
## se otáčí). Jednou natočená zombie dívání dokončí, i když se místo trochu posune.
func test_look_back_step() -> void:
	var reached := deg_to_rad(8.0)
	assert_almost_eq(Peripheral.look_back_step(-1.0, 1.0, reached, 0.1), -1.0, 0.0001, "ještě se otáčí")
	assert_almost_eq(Peripheral.look_back_step(-1.0, 0.05, reached, 0.1), 0.0, 0.0001, "natočená, začíná")
	assert_almost_eq(Peripheral.look_back_step(0.2, 0.5, reached, 0.1), 0.3, 0.0001, "pokračuje")
	# Simulace 100° při 6 rad/s, krok 1/60: konec dívání ≈ otočení 0,29 s + 0,6 s.
	var yaw_err := deg_to_rad(100.0)
	var held := -1.0
	var t := 0.0
	var dt := 1.0 / 60.0
	while held < 0.6 and t < 5.0:
		yaw_err = maxf(yaw_err - 6.0 * dt, 0.0)
		held = Peripheral.look_back_step(held, yaw_err, reached, dt)
		t += dt
	assert_almost_eq(t, deg_to_rad(92.0) / 6.0 + 0.6, 0.04, "doba ohlédnutí %s" % t)


var _noise_count: int = 0


func _count_noise(_pos: Vector3, _radius: float, _source: Node) -> void:
	_noise_count += 1


## 3F, pravidlo 29: zachrčení hraje 3D do `tune_alert_sound_range`, ale není hluk pro jiné zombie
## (`Events.noise_emitted` se nevysílá). Dosah 0 = bez zvuku.
func test_alert_growl_is_not_noise() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var events: Node = tree.root.get_node_or_null("Events")
	assert_true(events != null, "autoload Events")
	if events == null:
		return
	# Mimo strom (kořen v `_initialize` runneru ještě ve stromu není): hlas zvuk jen připraví.
	var voice: AudioStreamPlayer3D = load("res://scenes/zombie/zombie_voice.gd").new()
	_noise_count = 0
	events.connect("noise_emitted", _count_noise)
	assert_true(voice.call("growl", 8.0), "zahraje")
	assert_almost_eq(voice.max_distance, 8.0, 0.0001, "slyšet do 8 m")
	assert_true(voice.stream != null, "má zvuk")
	assert_true(not voice.call("growl", 0.0), "dosah 0 = bez zvuku")
	events.disconnect("noise_emitted", _count_noise)
	assert_eq(_noise_count, 0, "žádný noise_emitted")
	voice.free()


## Zombie z F5 (`spawn_debug_zombie` → `start_investigate(pos, false)`) nezachrčí hned po
## objevení: vstup do INVESTIGATE bez signálu. Obyčejný vstup (hluk) signál vyšle (pravidlo 26).
func test_enter_investigate_can_skip_alert() -> void:
	var alerts: Array[StringName] = []
	var on_alert := func(_z: Node3D, source: StringName, _at: Vector3) -> void: alerts.append(source)
	Events.zombie_alerted.connect(on_alert)
	for alert: bool in [false, true]:
		var zombie := preload("res://scenes/zombie/zombie.gd").new()
		zombie.active = true
		# Bez zaražení: náklon kapsle by potřeboval polohu ve stromu scény.
		zombie.tune_alert_freeze = 0.0
		zombie.state = Brain.State.WANDER
		zombie._enter_state(Brain.State.INVESTIGATE, Brain.State.WANDER, null, alert)
		assert_eq(alerts.size(), 1 if alert else 0, "signál při alert=%s" % alert)
		zombie.free()
	Events.zombie_alerted.disconnect(on_alert)
	assert_eq(alerts, [&"noise"] as Array[StringName], "zdroj hluk")
