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
