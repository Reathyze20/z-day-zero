extends RefCounted
## Čistá logika pocitu zásahu (obrana kolo 2, docs/design/obrana.md, pravidla 63–67): hit-stop,
## otřes kamery, počet třísek a hlasitost zvuku. Vstupem je `energy_h` = KE × H zásahu
## (energie předmětu × tvrdost materiálu, odstrčení 0). Bez scény.


## Hit-stop (pravidlo 63): min(`max_time`, `base` + `per_joule` × KE × H) s.
static func hitstop_time(energy_h: float, base: float, per_joule: float, max_time: float) -> float:
	return minf(max_time, base + per_joule * maxf(energy_h, 0.0))
