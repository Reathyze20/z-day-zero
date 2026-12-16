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
