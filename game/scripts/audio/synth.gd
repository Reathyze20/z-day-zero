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
