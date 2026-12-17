extends "res://tests/test_case.gd"
## Obloučky slyšených, neviděných zvuků (docs/design/smysly.md, pravidla 42–49).

const Cue := preload("res://scripts/player/sound_cue_logic.gd")


func test_strength_by_kind_distance_and_wall() -> void:
	assert_almost_eq(Cue.strength(Cue.Kind.ROAR, 0.0, 20.0, false), 1.0, 0.0001, "řev u hráče")
	assert_almost_eq(Cue.strength(Cue.Kind.GROWL, 0.0, 20.0, false), 0.65, 0.0001, "zachrčení u hráče")
	assert_almost_eq(Cue.strength(Cue.Kind.STEP, 0.0, 20.0, false), 0.35, 0.0001, "krok u hráče")
	assert_almost_eq(Cue.strength(Cue.Kind.ROAR, 15.0, 20.0, false), sqrt(0.25), 0.0001, "√(1 − d/dosah)")
	assert_almost_eq(Cue.strength(Cue.Kind.ROAR, 15.0, 20.0, true), 0.5 * 0.6, 0.0001, "za zdí × 0,6")
	assert_almost_eq(Cue.strength(Cue.Kind.STEP, 19.0, 20.0, true), 0.15, 0.0001, "nejméně 0,15")
	assert_almost_eq(Cue.strength(Cue.Kind.STEP, 30.0, 20.0, false), 0.15, 0.0001, "za dosahem taky 0,15")


## Rozmazání ± spread × (0,5 + 0,5 × d/dosah), deterministické ze seedu (pravidlo 45).
func test_jitter_within_bounds_and_seeded() -> void:
	var near_max := 0.0
	var far_max := 0.0
	for seed_value in 200:
		var near := Cue.jitter_deg(seed_value, 20.0, 0.0, 20.0)
		var far := Cue.jitter_deg(seed_value, 20.0, 20.0, 20.0)
		assert_true(absf(near) <= 10.0 + 0.0001, "u hráče nejvýš ± polovina")
		assert_true(absf(far) <= 20.0 + 0.0001, "na hraně dosahu nejvýš ± spread")
		near_max = maxf(near_max, absf(near))
		far_max = maxf(far_max, absf(far))
	assert_true(far_max > 15.0 and near_max > 7.0, "rozptyl rozmezí opravdu využije")
	assert_almost_eq(Cue.jitter_deg(7, 20.0, 5.0, 20.0), Cue.jitter_deg(7, 20.0, 5.0, 20.0), 0.0, "stejný seed = stejný posun")
	assert_true(Cue.jitter_deg(7, 20.0, 5.0, 20.0) != Cue.jitter_deg(8, 20.0, 5.0, 20.0), "jiný zvuk = jiný posun")
	assert_almost_eq(Cue.jitter_deg(7, 0.0, 5.0, 20.0), 0.0, 0.0, "spread 0 = přesný směr")


## Život a alfa: náběh 0,08 s, pak lineárně k nule; řev 1,5× déle (pravidlo 46).
func test_life_and_fade() -> void:
	assert_almost_eq(Cue.life(Cue.Kind.STEP, 0.8), 0.8)
	assert_almost_eq(Cue.life(Cue.Kind.ROAR, 0.8), 1.2)
	assert_almost_eq(Cue.fade(0.0, 0.8), 0.0, 0.0001, "začátek")
	assert_almost_eq(Cue.fade(0.04, 0.8), 0.5, 0.0001, "půlka náběhu")
	assert_almost_eq(Cue.fade(0.08, 0.8), 1.0, 0.0001, "konec náběhu")
	assert_almost_eq(Cue.fade(0.44, 0.8), 0.5, 0.0001, "půlka vyhasínání")
	assert_almost_eq(Cue.fade(0.8, 0.8), 0.0, 0.0001, "konec")
	assert_almost_eq(Cue.fade(1.0, 0.8), 0.0, 0.0001, "po konci")


## Kuličky oblouku: počet podle druhu, délka × (0,6 + 0,4 × síla), střed ve směru zvuku (pravidlo 44).
func test_dot_angles_count_and_arc() -> void:
	var step := Cue.dot_angles(Cue.Kind.STEP, 1.0, 1.0)
	assert_eq(step.size(), 3)
	assert_almost_eq(step[1], 1.0, 0.0001, "prostřední kulička ve směru")
	assert_almost_eq(step[2] - step[0], deg_to_rad(12.0), 0.0001, "krok 12° při plné síle")
	var roar := Cue.dot_angles(Cue.Kind.ROAR, 0.0, 0.5)
	assert_eq(roar.size(), 9)
	assert_almost_eq(roar[8] - roar[0], deg_to_rad(40.0) * 0.8, 0.0001, "řev při síle 0,5 = 0,8 délky")
	assert_almost_eq((roar[0] + roar[8]) * 0.5, 0.0, 0.0001, "souměrně kolem směru")
	assert_eq(Cue.dot_angles(Cue.Kind.GROWL, 0.0, 1.0).size(), 5)


## Kdy oblouček vznikne: zvuk je slyšet, zombie není vidět a obloučky nejsou vypnuté (pravidla 42 a 48).
func test_wants_only_heard_and_unseen() -> void:
	assert_true(Cue.wants(true, false, 0.6))
	assert_true(not Cue.wants(false, false, 0.6), "neslyšený zvuk")
	assert_true(not Cue.wants(true, true, 0.6), "viditelná zombie")
	assert_true(not Cue.wants(true, false, 0.0), "alfa 0 = vypnuto")


func _cue(kind: int, source: int, s: float) -> Dictionary:
	return Cue.make(kind, source, 0.0, s, 0.8)


## Krok téže zombie nahradí její krokový oblouček, zachrčení a řev mají vlastní (pravidlo 46).
func test_step_of_same_zombie_replaces() -> void:
	var cues: Array = []
	assert_true(Cue.add(cues, _cue(Cue.Kind.STEP, 1, 0.3)))
	cues[0]["t"] = 0.5
	assert_true(Cue.add(cues, Cue.make(Cue.Kind.STEP, 1, 2.0, 0.2, 0.8)))
	assert_eq(cues.size(), 1, "kroky se nesčítají")
	assert_almost_eq(float(cues[0]["angle"]), 2.0, 0.0001, "nový směr")
	assert_almost_eq(float(cues[0]["t"]), 0.0, 0.0001, "nový čas")
	Cue.add(cues, _cue(Cue.Kind.STEP, 2, 0.3))
	Cue.add(cues, _cue(Cue.Kind.GROWL, 1, 0.5))
	assert_eq(cues.size(), 3, "jiná zombie a zachrčení zvlášť")


## Nejvýš 8; při přetečení nahradí nejslabší se stejnou nebo nižší prioritou, jinak se zahodí (pravidlo 47).
func test_limit_with_priority() -> void:
	var cues: Array = []
	for i in 8:
		Cue.add(cues, _cue(Cue.Kind.ROAR, 100 + i, 0.5 + 0.01 * float(i)))
	assert_eq(cues.size(), 8)
	assert_true(not Cue.add(cues, _cue(Cue.Kind.STEP, 1, 0.35)), "krok řev nevytlačí")
	assert_true(Cue.add(cues, _cue(Cue.Kind.ROAR, 2, 0.2)), "řev nahradí nejslabší řev")
	assert_eq(cues.size(), 8)
	var sources: Array = []
	for c: Dictionary in cues:
		sources.append(int(c["source"]))
	assert_true(not sources.has(100) and sources.has(2), "vypadl nejslabší (zdroj 100)")
	var mixed: Array = []
	for i in 7:
		Cue.add(mixed, _cue(Cue.Kind.GROWL, 200 + i, 0.6))
	Cue.add(mixed, _cue(Cue.Kind.STEP, 300, 0.3))
	assert_true(Cue.add(mixed, _cue(Cue.Kind.ROAR, 3, 0.9)), "řev vytlačí")
	var kinds: Array = []
	for c: Dictionary in mixed:
		kinds.append(int(c["kind"]))
	assert_true(not kinds.has(Cue.Kind.STEP), "nejslabší s nižší prioritou je krok")


## Stárnutí: oblouček po svém životě zmizí, řev vydrží 1,5× déle.
func test_advance_expires() -> void:
	var cues: Array = [Cue.make(Cue.Kind.STEP, 1, 0.0, 0.5, 0.8), Cue.make(Cue.Kind.ROAR, 2, 0.0, 0.5, 1.2)]
	Cue.advance(cues, 0.5)
	assert_eq(cues.size(), 2)
	Cue.advance(cues, 0.4)
	assert_eq(cues.size(), 1, "krok po 0,8 s pryč")
	assert_eq(int(cues[0]["kind"]), Cue.Kind.ROAR)
	Cue.advance(cues, 0.4)
	assert_eq(cues.size(), 0)
