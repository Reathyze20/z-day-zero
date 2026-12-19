extends RefCounted
## Hluk hráče po jednotlivých krocích. Čistá logika bez scény; vysílání
## `Events.noise_emitted` dělá Player. Hodnoty jsou v docs/GDD.md (kapitola Hráč).

const Stamina := preload("res://scripts/player/stamina.gd")

## Poloměr kroku plížení podle GDD (kapitola Hráč), m.
const SNEAK_RADIUS: float = 2.0
## Běh (Tělo a útěk, pravidlo 2): hluk kroku (m) a interval (s); ladí `Player.tune_run_step_*`.
const RUN_RADIUS: float = 12.0
const RUN_INTERVAL: float = 0.42


## Doba mezi kroky v sekundách. 0 = ve stoje, nekrokuje se.
static func interval(mode: Stamina.Mode, run_interval: float = RUN_INTERVAL) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return 0.8
		Stamina.Mode.WALK:
			return 0.55
		Stamina.Mode.RUN, Stamina.Mode.TIRED_RUN:
			# Unavený běh (pravidlo 58) dupe stejně jako běh.
			return run_interval
		Stamina.Mode.SPRINT:
			return 0.32
	return 0.0


## Posune časovač kroků. Vrací {"timer": nový časovač, "stepped": došlo ke kroku}.
## Pravidlo 72: pod skutečnou vodorovnou rychlostí `min_speed` (m/s) se nekrokuje jako ve stoje.
static func step(timer: float, mode: Stamina.Mode, delta: float, run_interval: float = RUN_INTERVAL,
		speed: float = INF, min_speed: float = 0.0) -> Dictionary:
	var interval_s := interval(mode, run_interval)
	if interval_s <= 0.0 or speed < min_speed:
		return {"timer": 0.0, "stepped": false}
	var elapsed := timer + delta
	if elapsed >= interval_s:
		return {"timer": elapsed - interval_s, "stepped": true}
	return {"timer": elapsed, "stepped": false}


## Poloměr hluku kroku (m). Plížení ladí `Player.tune_sneak_step_noise` (BUG-25); bez něj 2 m z GDD.
## Běh ladí `Player.tune_run_step_noise`.
static func radius(mode: Stamina.Mode, sneak_radius: float = SNEAK_RADIUS, run_radius: float = RUN_RADIUS) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return sneak_radius
		Stamina.Mode.WALK:
			return 8.0
		Stamina.Mode.RUN, Stamina.Mode.TIRED_RUN:
			return run_radius
		Stamina.Mode.SPRINT:
			return 18.0
	return 0.0


## Hlasitost zvuku kroku (dB) podle režimu proti základu `base_db` (`Player.tune_step_volume_db`,
## platí pro běh a unavený běh): plížení −18, chůze −6, sprint +3 (pravidlo 77).
static func volume_db(mode: Stamina.Mode, base_db: float) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return base_db - 18.0
		Stamina.Mode.WALK, Stamina.Mode.IDLE:
			return base_db - 6.0
		Stamina.Mode.SPRINT:
			return base_db + 3.0
	return base_db


## Hlasitost dopadu po přeskoku (dB): unavený přeskok o 4 dB hlasitější (pravidlo 78).
static func landing_volume_db(base_db: float, tired: bool) -> float:
	return base_db + (4.0 if tired else 0.0)
