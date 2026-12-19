extends "res://tests/test_case.gd"
## Syntéza zvuku zásahu (obrana kolo 2, pravidlo 67): délka, začátek u špičky, doznívání.

const Synth := preload("res://scripts/audio/synth.gd")
const Item := preload("res://scripts/items/item_data.gd")

const RATE: int = 22050


## Doznívání trvá 0,05 + 0,4 × R s: litina (R 1,0) nejdéle, plast (R 0,15) nejkratší.
func test_length_follows_resonance() -> void:
	var iron := Synth.hit_samples(Item.MaterialKind.CAST_IRON, 1.0, 0.0, RATE)
	var plastic := Synth.hit_samples(Item.MaterialKind.PLASTIC, 1.0, 0.0, RATE)
	assert_almost_eq(float(iron.size()), 0.45 * RATE, 1.0, "litina 0,45 s")
	assert_almost_eq(float(plastic.size()), 0.11 * RATE, 1.0, "plast 0,11 s")
	var steel := Synth.hit_samples(Item.MaterialKind.STEEL, 0.5, 0.5, RATE)
	assert_almost_eq(float(steel.size()), 0.33 * RATE, 1.0, "ocel 0,33 s")


## Zvuk začíná u špičky (náraz) a dozní: konec je mnohem tišší než začátek.
func test_starts_at_peak_and_decays() -> void:
	for material in [Item.MaterialKind.WOOD, Item.MaterialKind.STEEL, Item.MaterialKind.GLASS, -1]:
		var s := Synth.hit_samples(material, 0.6, 0.3, RATE)
		var head := _peak(s, 0, roundi(0.005 * RATE))
		var all := _peak(s, 0, s.size())
		assert_almost_eq(head, all, 0.0001, "špička v prvních 5 ms (%s)" % material)
		assert_true(all > 0.5 and all <= 1.0, "rozumná špička (%s): %s" % [material, all])
		var tenth := s.size() / 10
		var start := _rms(s, 0, tenth)
		var end := _rms(s, s.size() - tenth, s.size())
		assert_true(end < start * 0.1, "doznívá (%s): %s → %s" % [material, start, end])


## Podíl šumu roste s ostrostí, rozbití (noise_scale 2) ho zdvojí.
func test_noise_share_grows_with_sharpness() -> void:
	assert_true(Synth.noise_share(0.8) > Synth.noise_share(0.1), "ostřejší = víc šumu")
	assert_almost_eq(Synth.noise_share(0.1, 2.0), 2.0 * Synth.noise_share(0.1), 0.0001, "rozbití 2×")
	assert_true(Synth.noise_share(1.0, 2.0) <= 1.0, "oříznuto na 1")
	assert_almost_eq(Synth.tone_hz(Item.MaterialKind.STEEL), 1100.0, 0.001)
	assert_almost_eq(Synth.tone_hz(-1), Synth.NONE_TONE, 0.001, "odstrčení")



## Zachrčení zombie (periferni_videni 3F, pravidlo 29): krátké (0,35 s), nízké, s nástupem a doznivem.
func test_growl_is_short_low_and_fades() -> void:
	var s := Synth.growl_samples(RATE)
	assert_almost_eq(float(s.size()), Synth.GROWL_LENGTH * RATE, 1.0, "délka")
	var all := _peak(s, 0, s.size())
	assert_true(all > 0.5 and all <= 1.0, "rozumná špička: %s" % all)
	var tenth := s.size() / 10
	var start := _rms(s, 0, roundi(0.005 * RATE))
	var body := _rms(s, roundi(0.04 * RATE), roundi(0.12 * RATE))
	var end := _rms(s, s.size() - tenth, s.size())
	assert_true(start < body * 0.5, "nástup, ne cvaknutí: %s → %s" % [start, body])
	assert_true(end < body * 0.3, "dozní: %s → %s" % [body, end])
	# Nízký zvuk: průchodů nulou méně než u tónu 400 Hz (800 za s).
	var crossings := 0
	for i in range(1, s.size()):
		if (s[i - 1] < 0.0) != (s[i] < 0.0):
			crossings += 1
	assert_true(float(crossings) / Synth.GROWL_LENGTH < 800.0, "nízký: %s průchodů/s" % (float(crossings) / Synth.GROWL_LENGTH))
	assert_eq(Synth.growl_samples(RATE), s, "deterministické")

## Dech vyčerpaného hráče (Tělo a útěk, pravidlo 60): jeden nádech a hlasitější výdech, šum bez
## tónu, začne i skončí potichu (smyčka necvaká), deterministický.
func test_breath_is_quiet_inhale_then_louder_exhale() -> void:
	var s := Synth.breath_samples(RATE)
	assert_almost_eq(float(s.size()), Synth.BREATH_LENGTH * RATE, 1.0, "délka")
	var all := _peak(s, 0, s.size())
	assert_true(all > 0.5 and all <= 1.0, "rozumná špička: %s" % all)
	var edge := roundi(0.01 * RATE)
	var body := _rms(s, 0, s.size())
	assert_true(_rms(s, 0, edge) < body * 0.2, "začne potichu")
	assert_true(_rms(s, s.size() - edge, s.size()) < body * 0.2, "skončí potichu")
	var split := roundi(Synth.BREATH_INHALE * RATE)
	assert_true(_rms(s, 0, split) < _rms(s, split, s.size()), "výdech hlasitější než nádech")
	assert_eq(Synth.breath_samples(RATE), s, "deterministické")


static func _peak(s: PackedFloat32Array, from: int, to: int) -> float:
	var p := 0.0
	for i in range(from, to):
		p = maxf(p, absf(s[i]))
	return p


static func _rms(s: PackedFloat32Array, from: int, to: int) -> float:
	var sum := 0.0
	for i in range(from, to):
		sum += s[i] * s[i]
	return sqrt(sum / maxf(float(to - from), 1.0))


## Pravidlo 65: tupý „ťuk“ gesta „nejde“ je krátký, rychle nastoupí a dozní do ticha.
func test_deny_is_short_dull_knock() -> void:
	var s := Synth.deny_samples(RATE)
	assert_true(s.size() > 0 and s.size() <= roundi(0.12 * RATE), "krátký: %s vzorků" % s.size())
	var all := _peak(s, 0, s.size())
	assert_true(all > 0.5 and all <= 1.0, "rozumná špička: %s" % all)
	var edge := roundi(0.01 * RATE)
	assert_true(_rms(s, s.size() - edge, s.size()) < _rms(s, 0, s.size()) * 0.2, "dozní do ticha")
	assert_true(_zero_crossings(s) < s.size() / 8, "tupý (málo průchodů nulou): %s" % _zero_crossings(s))
	assert_eq(Synth.deny_samples(RATE), s, "deterministické")


## Pravidla 77 a 78: krok je krátký „ťap“, dopad delší a hlubší „dup“; oba dozní do ticha.
func test_step_is_short_tap_and_landing_is_longer_deeper_thud() -> void:
	var step := Synth.step_samples(RATE)
	var land := Synth.land_samples(RATE)
	assert_true(step.size() > 0 and step.size() <= roundi(0.08 * RATE), "krok krátký: %s" % step.size())
	assert_true(land.size() > step.size(), "dopad delší než krok")
	for s in [step, land]:
		var edge := roundi(0.01 * RATE)
		assert_true(_rms(s, s.size() - edge, s.size()) < _rms(s, 0, s.size()) * 0.2, "dozní do ticha")
		assert_true(_peak(s, 0, s.size()) > 0.5, "slyšitelná špička")
	# Hustota průchodů nulou: krok je jasnější (víc šumu), dopad hlubší.
	var step_rate := float(_zero_crossings(step)) / step.size()
	var land_rate := float(_zero_crossings(land)) / land.size()
	assert_true(step_rate > land_rate, "krok jasnější než dopad: %s vs %s" % [step_rate, land_rate])
	assert_eq(Synth.step_samples(RATE), step, "deterministické")


static func _zero_crossings(s: PackedFloat32Array) -> int:
	var n := 0
	for i in range(1, s.size()):
		if (s[i - 1] < 0.0) != (s[i] < 0.0):
			n += 1
	return n


## Siréna: jedna perioda pro smyčku, v mezích hlasitosti, deterministická.
func test_siren_is_loopable_and_bounded() -> void:
	var s := Synth.siren_samples(RATE)
	assert_almost_eq(float(s.size()), Synth.SIREN_PERIOD * RATE, 1.0, "délka")
	var p := _peak(s, 0, s.size())
	assert_true(p > 0.3 and p <= Synth.PEAK * Synth.SIREN_LEVEL + 0.001, "špička: %s" % p)
	assert_true(absf(s[0]) < 0.1 and absf(s[s.size() - 1]) < 0.1, "okraje blízko nuly")
	assert_eq(Synth.siren_samples(RATE), s, "deterministické")


## Evakuace (start_a_finale.md 27, 30): běh motoru ve smyčce a odjezd s houkačkou, který dozní do ticha.
func test_evac_sounds_loop_and_fade() -> void:
	var idle := Synth.evac_idle_samples(RATE)
	assert_almost_eq(float(idle.size()), Synth.EVAC_IDLE_PERIOD * RATE, 1.0, "smyčka motoru")
	assert_true(_peak(idle, 0, idle.size()) <= Synth.PEAK + 0.001, "v mezích")
	assert_true(absf(idle[0] - idle[idle.size() - 1]) < 0.2, "smyčka nepraská")
	assert_eq(Synth.evac_idle_samples(RATE), idle, "deterministické")
	var dep := Synth.evac_depart_samples(RATE)
	assert_almost_eq(float(dep.size()), Synth.EVAC_DEPART_LENGTH * RATE, 1.0, "délka odjezdu")
	assert_true(_peak(dep, 0, RATE) > 0.3, "začíná houkačkou")
	assert_true(_peak(dep, dep.size() - RATE / 10, dep.size()) < 0.05, "dozní do ticha")


## Levné okolí (zivy_svet D): alarm auta ve smyčce a štěknutí psa, v mezích a deterministické.
func test_alarm_and_bark_are_bounded_and_deterministic() -> void:
	var alarm := Synth.car_alarm_samples(RATE)
	assert_almost_eq(float(alarm.size()), Synth.ALARM_PERIOD * RATE, 1.0, "smyčka alarmu")
	var ap := _peak(alarm, 0, alarm.size())
	assert_true(ap > 0.2 and ap <= Synth.PEAK * Synth.ALARM_LEVEL + 0.001, "špička alarmu: %s" % ap)
	assert_eq(Synth.car_alarm_samples(RATE), alarm, "alarm deterministický")
	var bark := Synth.dog_bark_samples(RATE)
	assert_almost_eq(float(bark.size()), Synth.BARK_LENGTH * RATE, 1.0, "délka štěknutí")
	assert_almost_eq(_peak(bark, 0, bark.size()), Synth.PEAK * Synth.BARK_LEVEL, 0.001, "štěknutí v mezích")
	assert_true(_peak(bark, bark.size() - RATE / 50, bark.size()) < 0.1, "štěknutí doznívá")
	assert_eq(Synth.dog_bark_samples(RATE), bark, "štěknutí deterministické")
