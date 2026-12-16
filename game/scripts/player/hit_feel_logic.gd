extends RefCounted
## Čistá logika pocitu zásahu (obrana kolo 2, docs/design/obrana.md, pravidla 63–67): hit-stop,
## otřes kamery, počet třísek a hlasitost zvuku. Vstupem je `energy_h` = KE × H zásahu
## (energie předmětu × tvrdost materiálu, odstrčení 0). Bez scény.


## Hit-stop (pravidlo 63): min(`max_time`, `base` + `per_joule` × KE × H) s.
static func hitstop_time(energy_h: float, base: float, per_joule: float, max_time: float) -> float:
	return minf(max_time, base + per_joule * maxf(energy_h, 0.0))


## Amplituda otřesu kamery (pravidlo 65): min(`max_amp`, `per_joule` × KE × H) m.
static func shake_amplitude(energy_h: float, per_joule: float, max_amp: float) -> float:
	return minf(max_amp, per_joule * maxf(energy_h, 0.0))


## Útlum otřesu: 1 na začátku, kvadraticky k 0 na konci `duration` s, potom 0.
static func shake_envelope(elapsed: float, duration: float) -> float:
	if duration <= 0.0 or elapsed >= duration:
		return 0.0
	var k := 1.0 - maxf(elapsed, 0.0) / duration
	return k * k


## Počet třísek (pravidlo 66): min(`max_count`, round(`per_joule` × KE × H)).
static func chip_count(energy_h: float, per_joule: float, max_count: int) -> int:
	return mini(max_count, roundi(per_joule * maxf(energy_h, 0.0)))


## Síla rány pro zvuk (pravidlo 67): clamp(KE × H / `ENERGY_FULL`, 0, 1).
const ENERGY_FULL: float = 110.0


static func energy_frac(energy_h: float) -> float:
	return clampf(energy_h / ENERGY_FULL, 0.0, 1.0)


## Hlasitost zvuku zásahu: lineárně mezi `min_db` a `max_db` podle `energy_frac`.
static func volume_db(energy_h: float, min_db: float, max_db: float) -> float:
	return lerpf(min_db, max_db, energy_frac(energy_h))


## Koš 0..count-1 pro hodnotu 0–1 (cache zvuků podle energie a ostrosti).
static func bin(value: float, count: int) -> int:
	return clampi(floori(clampf(value, 0.0, 1.0) * float(count)), 0, count - 1)


## Šedá záblesku nejslabší rány (sekce 12.4, pravidlo 93).
const FLASH_GREY: float = 0.55
## Krytí bílého překryvu záblesku.
const FLASH_ALPHA: float = 0.9


## Barva záblesku podle účinku rány S: lerp(šedá 0,55, bílá, S).
static func flash_color(s: float) -> Color:
	var v := lerpf(FLASH_GREY, 1.0, clampf(s, 0.0, 1.0))
	return Color(v, v, v, FLASH_ALPHA)


## Délka záblesku: `base` × (0,5 + 0,5 × S) s. Slabá rána blikne krátce.
static func flash_time(s: float, base: float) -> float:
	return base * (0.5 + 0.5 * clampf(s, 0.0, 1.0))


## Nápis „slabé“ (sekce 12, pravidlo 94): zásah ubral méně než `threshold` HP. Práh nebo čas 0
## nápis vypne, smrtící rána slabá není.
static func weak_label(damage: float, killed: bool, threshold: float, label_time: float) -> bool:
	return not killed and threshold > 0.0 and label_time > 0.0 and damage < threshold
