extends RefCounted
## Syntéza zvuku zásahu v kódu (0.0.3d Obrana kolo 2, docs/design/obrana.md, pravidlo 67).
## Bez zvukových souborů: krátký šum (náraz) + doznívající tón materiálu. Čisté funkce,
## deterministické (pevné semínko šumu), aby šly cachovat a testovat.

const Item := preload("res://scripts/items/item_data.gd")
const Stats := preload("res://scripts/items/weapon_stats.gd")

## Tóny materiálů (tabulka 11.4), Hz. Konstanty, ne `tune_*`.
const TONES: Dictionary = {
	Item.MaterialKind.WOOD: 220.0,
	Item.MaterialKind.STEEL: 1100.0,
	Item.MaterialKind.CAST_IRON: 650.0,
	Item.MaterialKind.GLASS: 2000.0,
	Item.MaterialKind.PLASTIC: 350.0,
}
## Odstrčení (bez předmětu, `HitInfo.MATERIAL_NONE`): tupý nízký úder.
const NONE_TONE: float = 120.0
const NONE_RESONANCE: float = 0.2
const NONE_SHARPNESS: float = 0.0
## Výsledná špička vzorků (hlasitost řídí `volume_db` přehrávače).
const PEAK: float = 0.9
## Tón na konci doznívání klesne na e^-DECAY_K (~ −43 dB).
const DECAY_K: float = 5.0
const NOISE_SEED: int = 7331


## Výška tónu materiálu (Hz); neznámý materiál nebo odstrčení = `NONE_TONE`.
static func tone_hz(material: int) -> float:
	return float(TONES.get(material, NONE_TONE))


## Zvučnost R materiálu (sekce 4a); odstrčení `NONE_RESONANCE`.
static func resonance(material: int) -> float:
	if not TONES.has(material):
		return NONE_RESONANCE
	return float(Stats.material_constants(material as Item.MaterialKind)["resonance"])


## Délka zvuku = doznívání 0,05 + 0,4 × R s.
static func duration(material: int) -> float:
	return 0.05 + 0.4 * resonance(material)


## Podíl šumu 0–1: roste s ostrostí `sharpness`, rozbití ho zdvojí (`noise_scale` 2).
static func noise_share(sharpness: float, noise_scale: float = 1.0) -> float:
	return clampf((0.15 + 0.6 * clampf(sharpness, 0.0, 1.0)) * noise_scale, 0.0, 1.0)


## Vzorky zvuku zásahu (mono, -1..1). `energy_frac` 0–1 prodlouží náraz (šum),
## hlasitost se řídí zvlášť přes `volume_db`.
static func hit_samples(material: int, energy_frac: float, sharpness: float, rate: int,
		noise_scale: float = 1.0) -> PackedFloat32Array:
	var dur := duration(material)
	var n := roundi(dur * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	if n <= 0:
		return out
	var freq := tone_hz(material)
	var share := noise_share(sharpness, noise_scale)
	var tone_amp := 1.0 - 0.6 * share
	var noise_amp := share
	var burst := 0.008 + 0.012 * clampf(energy_frac, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var peak := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var tone_env := exp(-DECAY_K * t / dur)
		# Tón začíná v maximu (cos), ať je špička hned na začátku.
		var tone := cos(TAU * freq * t) * tone_env * tone_amp
		var noise := rng.randf_range(-1.0, 1.0) * exp(-t / burst) * noise_amp
		var v := tone + noise
		out[i] = v
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		var k := PEAK / peak
		for i in n:
			out[i] *= k
	return out


## Vzorky → `AudioStreamWAV` 16 bit mono.
static func to_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav


# --- Zachrčení zombie (periferni_videni.md 3F, pravidlo 29) ---

## Délka (s), výška na začátku a na konci (Hz), drsnost (Hz) a podíl dechu (šumu).
const GROWL_LENGTH: float = 0.35
const GROWL_HZ_START: float = 95.0
const GROWL_HZ_END: float = 70.0
const GROWL_ROUGH_HZ: float = 31.0
const GROWL_BREATH: float = 0.35
const GROWL_ATTACK: float = 0.04
const GROWL_SEED: int = 4242
## Dozní na e^-GROWL_DECAY_K (~ −30 dB) na konci.
const GROWL_DECAY_K: float = 3.5


## Vzorky krátkého zachrčení / výdechu (mono, -1..1): nízký klesající tón s vyššími harmonickými,
## rozkmitaný drsností, a dech jako dolní propust šumu. Nástup `GROWL_ATTACK`, pak dozní.
static func growl_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(GROWL_LENGTH * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = GROWL_SEED
	var phase := 0.0
	var breath := 0.0
	var breath2 := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var k := t / GROWL_LENGTH
		var freq := lerpf(GROWL_HZ_START, GROWL_HZ_END, k)
		phase += TAU * freq / float(rate)
		var voice := sin(phase) + 0.5 * sin(2.0 * phase) + 0.3 * sin(3.0 * phase) + 0.15 * sin(5.0 * phase)
		var rough := 0.65 + 0.35 * sin(TAU * GROWL_ROUGH_HZ * t)
		# Dech: dvakrát dolní propust šumu (~100 Hz), ať zvuk nesyčí.
		breath += 0.03 * (rng.randf_range(-1.0, 1.0) - breath)
		breath2 += 0.03 * (breath - breath2)
		var env := minf(t / GROWL_ATTACK, 1.0) * exp(-GROWL_DECAY_K * maxf(t - GROWL_ATTACK, 0.0) / GROWL_LENGTH)
		var v := (voice * rough * (1.0 - GROWL_BREATH) + breath2 * 25.0 * GROWL_BREATH) * env
		out[i] = v
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		var g := PEAK / peak
		for i in n:
			out[i] *= g
	return out


# --- Dech vyčerpaného hráče (telo_a_utek.md, pravidlo 60), zástupný zvuk ---

## Délka jednoho dechu (s), konec nádechu a začátek výdechu (s), hlasitost nádechu proti výdechu.
const BREATH_LENGTH: float = 1.0
const BREATH_INHALE: float = 0.35
const BREATH_EXHALE_START: float = 0.42
const BREATH_INHALE_GAIN: float = 0.45
## Dolní propust šumu pro nádech a výdech (koeficient jednopólového filtru při 22 kHz: větší = ostřejší).
const BREATH_INHALE_LP: float = 0.35
const BREATH_EXHALE_LP: float = 0.2
const BREATH_SEED: int = 5151


## Vzorky jednoho oddechnutí (mono, -1..1): krátký tišší nádech a delší hlasitější výdech, šum
## přes dolní propust (bez tónu) a pomalou horní propust (bez dunění). Obě fáze mají obálku sinu,
## takže dech začíná i končí v tichu a jde hrát ve smyčce.
static func breath_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(BREATH_LENGTH * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = BREATH_SEED
	var low := 0.0
	var rumble := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var env := 0.0
		var lp := BREATH_EXHALE_LP
		if t < BREATH_INHALE:
			env = BREATH_INHALE_GAIN * sin(PI * t / BREATH_INHALE)
			lp = BREATH_INHALE_LP
		elif t >= BREATH_EXHALE_START:
			var k := (t - BREATH_EXHALE_START) / (BREATH_LENGTH - BREATH_EXHALE_START)
			# Výdech rychle nastoupí a pomalu dozní.
			env = sin(PI * sqrt(k))
		low += lp * (rng.randf_range(-1.0, 1.0) - low)
		rumble += 0.01 * (low - rumble)
		var v := (low - rumble) * env
		out[i] = v
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		var g := PEAK / peak
		for i in n:
			out[i] *= g
	return out


# --- Zvuky těla hráče (telo_a_utek.md, pravidla 65, 77, 78), zástupné ---

## Tupý „ťuk“ gesta „nejde“: délka (s), tón (Hz), dolní propust šumu, podíl šumu, semínko.
const DENY_LENGTH: float = 0.09
const DENY_HZ: float = 180.0
const DENY_LP: float = 0.12
const DENY_NOISE: float = 0.35
const DENY_SEED: int = 6161
## Nástup krátkých zvuků těla (s) a doznění (na konci e^-THUMP_DECAY_K, ~ −40 dB).
const THUMP_ATTACK: float = 0.003
const THUMP_DECAY_K: float = 4.6


## Vzorky gesta „nejde“ (mono, -1..1). Slyší ho jen hráč, není to hluk pro zombie.
static func deny_samples(rate: int) -> PackedFloat32Array:
	return thump_samples(DENY_LENGTH, DENY_HZ, DENY_LP, DENY_NOISE, DENY_SEED, rate)


## Krok hráče (pravidlo 77): krátký „ťap“, víc šumu a jasnější filtr než gesto.
const STEP_LENGTH: float = 0.06
const STEP_HZ: float = 140.0
const STEP_LP: float = 0.3
const STEP_NOISE: float = 0.7
const STEP_SEED: int = 7171
## Dopad po přeskoku (pravidlo 78): delší hluboký „dup“.
const LAND_LENGTH: float = 0.16
const LAND_HZ: float = 80.0
const LAND_LP: float = 0.06
const LAND_NOISE: float = 0.4
const LAND_SEED: int = 8181


## Vzorky kroku hráče (mono, -1..1). Slyší ho jen hráč; hluk pro zombie je zvlášť (`Footsteps`).
static func step_samples(rate: int) -> PackedFloat32Array:
	return thump_samples(STEP_LENGTH, STEP_HZ, STEP_LP, STEP_NOISE, STEP_SEED, rate)


## Vzorky dopadu po přeskoku (mono, -1..1). Jen pro hráče.
static func land_samples(rate: int) -> PackedFloat32Array:
	return thump_samples(LAND_LENGTH, LAND_HZ, LAND_LP, LAND_NOISE, LAND_SEED, rate)


## Krátký tupý zvuk: nízký tón a šum přes dolní propust (`lp` = koeficient jednopólového filtru),
## rychlý nástup a exponenciální doznění do ticha. Normalizovaný na `PEAK`, deterministický (`seed`).
static func thump_samples(length: float, tone_hz: float, lp: float, noise: float, seed: int,
		rate: int) -> PackedFloat32Array:
	var n := roundi(length * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var low := 0.0
	var low2 := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / float(rate)
		low += lp * (rng.randf_range(-1.0, 1.0) - low)
		low2 += lp * (low - low2)
		var tone := sin(TAU * tone_hz * t)
		var env := minf(t / THUMP_ATTACK, 1.0) * exp(-THUMP_DECAY_K * t / length)
		var v := (tone * (1.0 - noise) + low2 * 6.0 * noise) * env
		out[i] = v
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		var g := PEAK / peak
		for i in n:
			out[i] *= g
	return out


# --- Siréna (start_a_finale.md pravidlo 9) ---

## Perioda houkání (s), střed a rozkmit výšky (Hz). Střed × perioda je celé číslo, takže smyčka nepraská.
const SIREN_PERIOD: float = 3.0
const SIREN_HZ: float = 700.0
const SIREN_SWING_HZ: float = 220.0
## Hlasitost vůči `PEAK` (ambientní, nemá přehlušit hru).
const SIREN_LEVEL: float = 0.5


## Jedna perioda sirény (mono, -1..1) k přehrávání ve smyčce: tón klouže nahoru a dolů.
static func siren_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(SIREN_PERIOD * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var hz := SIREN_HZ - SIREN_SWING_HZ * cos(TAU * t / SIREN_PERIOD)
		phase += TAU * hz / float(rate)
		out[i] = sin(phase) * PEAK * SIREN_LEVEL
	return out


# --- Evakuace (start_a_finale.md pravidla 27 a 30, `tmp_evac_idle` a `tmp_evac_depart`) ---

## Běh motoru: perioda smyčky (s), základní tón a tep válců (Hz). Celé násobky periody, smyčka nepraská.
const EVAC_IDLE_PERIOD: float = 1.0
const EVAC_ENGINE_HZ: float = 32.0
const EVAC_PULSE_HZ: float = 8.0
## Odjezd: délka (s), houkačka (dvě troubení, dvojzvuk) a stoupající motor, který dozní do ticha.
const EVAC_DEPART_LENGTH: float = 6.0
const EVAC_HORN_HZ: Array[float] = [350.0, 440.0]
const EVAC_HORN_ON: Array[Vector2] = [Vector2(0.0, 0.45), Vector2(0.6, 1.3)]
const EVAC_REV_HZ_END: float = 70.0


## Tón motoru v čase `t` s fází `phase`: základní tón, harmonické a tep válců.
static func _engine(phase: float, t: float) -> float:
	var pulse := 0.6 + 0.4 * sin(TAU * EVAC_PULSE_HZ * t)
	return (sin(phase) + 0.5 * sin(2.0 * phase) + 0.3 * sin(3.0 * phase)) * pulse


## Vzorky smyčky motoru na shromaždišti (mono, -1..1), deterministické.
static func evac_idle_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(EVAC_IDLE_PERIOD * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(rate)
		out[i] = _engine(TAU * EVAC_ENGINE_HZ * t, t)
	return _normalized(out, PEAK * 0.6)


## Vzorky odjezdu (mono, -1..1): houkačka na začátku, motor stoupá a odjíždí do ticha.
static func evac_depart_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(EVAC_DEPART_LENGTH * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var k := t / EVAC_DEPART_LENGTH
		phase += TAU * lerpf(EVAC_ENGINE_HZ, EVAC_REV_HZ_END, k) / float(rate)
		var v := _engine(phase, t) * minf(t / 0.5, 1.0) * pow(1.0 - k, 2.0) * 0.6
		for on: Vector2 in EVAC_HORN_ON:
			if t >= on.x and t < on.y:
				for hz: float in EVAC_HORN_HZ:
					# Hranatější tón: základ a třetí harmonická.
					v += 0.35 * (sin(TAU * hz * t) + 0.33 * sin(TAU * 3.0 * hz * t))
		out[i] = v
	return _normalized(out, PEAK)


static func _normalized(out: PackedFloat32Array, level: float) -> PackedFloat32Array:
	var peak := 0.0
	for v in out:
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		for i in out.size():
			out[i] *= level / peak
	return out


# --- Levné okolí (zivy_svet.md D, pravidla 24 a 26, `tmp_car_alarm` a `tmp_dog_bark`) ---

## Alarm auta: perioda smyčky (s), dva střídavé tóny (Hz), podíl hlasitosti vůči `PEAK`.
const ALARM_PERIOD: float = 0.8
const ALARM_HZ: Array[float] = [720.0, 980.0]
const ALARM_LEVEL: float = 0.55
## Štěknutí: délka (s), výška na začátku a na konci (Hz), podíl šumu, rychlost doznění a semínko šumu.
const BARK_LENGTH: float = 0.28
const BARK_HZ_START: float = 520.0
const BARK_HZ_END: float = 300.0
const BARK_NOISE: float = 0.35
const BARK_DECAY_K: float = 6.0
const BARK_SEED: int = 5151
const BARK_LEVEL: float = 0.6


## Jedna perioda alarmu auta (mono, -1..1) pro smyčku: dva tóny střídavě po půlperiodě, hranatá vlna
## zjemněná druhou harmonickou. Půlperiody mají celé počty kmitů, takže smyčka nepraská.
static func car_alarm_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(ALARM_PERIOD * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	var half := ALARM_PERIOD * 0.5
	for i in n:
		var t := float(i) / float(rate)
		var idx := 0 if t < half else 1
		var local := t if idx == 0 else t - half
		# Půlperioda zaokrouhlená na celé kmity daného tónu.
		var cycles := roundf(ALARM_HZ[idx] * half)
		var hz := cycles / half
		var ph := TAU * hz * local
		out[i] = (signf(sin(ph)) * 0.6 + sin(2.0 * ph) * 0.2) * PEAK * ALARM_LEVEL
	return out


## Jedno štěknutí psa (mono, -1..1): klesající tón s harmonickými a šumem, rychlé nasazení, doznění.
static func dog_bark_samples(rate: int) -> PackedFloat32Array:
	var n := roundi(BARK_LENGTH * float(rate))
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = BARK_SEED
	var phase := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var f := t / BARK_LENGTH
		var hz := lerpf(BARK_HZ_START, BARK_HZ_END, f)
		phase += TAU * hz / float(rate)
		var attack := minf(t / 0.01, 1.0)
		var env := attack * exp(-BARK_DECAY_K * f)
		var tone := sin(phase) + 0.5 * sin(2.0 * phase) + 0.25 * sin(3.0 * phase)
		out[i] = (tone * (1.0 - BARK_NOISE) + rng.randf_range(-1.0, 1.0) * BARK_NOISE) * env
	return _normalized(out, PEAK * BARK_LEVEL)
