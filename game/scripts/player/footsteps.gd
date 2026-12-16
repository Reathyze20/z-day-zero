extends RefCounted
## Hluk hráče po jednotlivých krocích. Čistá logika bez scény; vysílání
## `Events.noise_emitted` dělá Player. Hodnoty jsou v docs/GDD.md (kapitola Hráč).

const Stamina := preload("res://scripts/player/stamina.gd")

## Poloměr kroku plížení podle GDD (kapitola Hráč), m.
const SNEAK_RADIUS: float = 2.0


## Doba mezi kroky v sekundách. 0 = ve stoje, nekrokuje se.
static func interval(mode: Stamina.Mode) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return 0.8
		Stamina.Mode.WALK:
			return 0.55
		Stamina.Mode.SPRINT:
			return 0.32
	return 0.0


## Posune časovač kroků. Vrací {"timer": nový časovač, "stepped": došlo ke kroku}.
static func step(timer: float, mode: Stamina.Mode, delta: float) -> Dictionary:
	var interval_s := interval(mode)
	if interval_s <= 0.0:
		return {"timer": 0.0, "stepped": false}
	var elapsed := timer + delta
	if elapsed >= interval_s:
		return {"timer": elapsed - interval_s, "stepped": true}
	return {"timer": elapsed, "stepped": false}


## Poloměr hluku kroku (m). Plížení ladí `Player.tune_sneak_step_noise` (BUG-25); bez něj 2 m z GDD.
static func radius(mode: Stamina.Mode, sneak_radius: float = SNEAK_RADIUS) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return sneak_radius
		Stamina.Mode.WALK:
			return 8.0
		Stamina.Mode.SPRINT:
			return 18.0
	return 0.0
