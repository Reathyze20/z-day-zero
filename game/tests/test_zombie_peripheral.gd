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
