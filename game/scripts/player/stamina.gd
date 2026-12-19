extends RefCounted
## Stamina hráče. Čistá logika bez scény: `step` vezme stav, režim pohybu
## a čas a vrátí nový stav. Pravidla jsou v docs/GDD.md (kapitola Hráč).

## RUN (Tělo a útěk, pravidlo 1) leží mezi chůzí a sprintem. TIRED_RUN (pravidlo 58) je běh
## vyčerpaného hráče: požadavek na běh nebo sprint, dokud výdrž nedosáhne `unlock_at`. Je na konci
## výčtu, ať se nemění čísla ostatních režimů.
enum Mode { IDLE, SNEAK, WALK, RUN, SPRINT, TIRED_RUN }

const MAX_VALUE := 100.0
const RUN_DRAIN := 2.0
## Pravidlo 61 (2026-12-17): sprint 25 → 15/s, odemčení 30 → 15, prodleva 1,0 → 0,5 s.
const SPRINT_DRAIN := 15.0
const SNEAK_DRAIN := 3.0
const REGEN := 15.0
const REGEN_DELAY := 0.5
const UNLOCK_AT := 15.0


## Laditelná čísla pro `step` (Tělo a útěk, pravidlo 4): hráč je skládá ze svých `tune_*`.
static func params(run_drain: float = RUN_DRAIN, sprint_drain: float = SPRINT_DRAIN, regen: float = REGEN,
		regen_delay: float = REGEN_DELAY, unlock_at: float = UNLOCK_AT) -> Dictionary:
	return {"run_drain": run_drain, "sprint_drain": sprint_drain, "regen": regen, "regen_delay": regen_delay,
		"unlock_at": unlock_at}


static func initial() -> Dictionary:
	return {"value": MAX_VALUE, "delay": 0.0, "exhausted": false}


## Režim, který hráč skutečně provádí. Po vyčerpání (pravidlo 58) je z běhu i sprintu unavený běh
## a plížení se chová jako chůze (rychlost, hluk i obnova, GDD).
static func effective_mode(state: Dictionary, mode: Mode) -> Mode:
	if not state["exhausted"]:
		return mode
	if mode == Mode.RUN or mode == Mode.SPRINT:
		return Mode.TIRED_RUN
	if mode == Mode.SNEAK:
		return Mode.WALK
	return mode


## Je hráč vyčerpaný (výdrž spadla na 0 a ještě nedosáhla `unlock_at`)?
static func is_exhausted(state: Dictionary) -> bool:
	return bool(state["exhausted"])


## `p` z `params()`; bez něj platí výchozí čísla specifikace.
static func step(state: Dictionary, mode: Mode, delta: float, p: Dictionary = {}) -> Dictionary:
	if p.is_empty():
		p = params()
	var result := state.duplicate()
	var effective := effective_mode(state, mode)

	if effective == Mode.SPRINT:
		result["value"] = maxf(0.0, state["value"] - float(p["sprint_drain"]) * delta)
		result["delay"] = float(p["regen_delay"])
	elif effective == Mode.RUN:
		# Běh (pravidlo 3) čerpá pomalu a výdrž během něj neroste; prodleva po sprintu běží dál.
		result["value"] = maxf(0.0, state["value"] - float(p["run_drain"]) * delta)
		result["delay"] = maxf(0.0, state["delay"] - delta)
	elif effective == Mode.TIRED_RUN:
		# Unavený běh (pravidlo 58) výdrž nečerpá ani nedoplňuje; vydechnout jde jen chůzí a stáním.
		result["delay"] = maxf(0.0, state["delay"] - delta)
	elif effective == Mode.SNEAK:
		# Plížení je náročné: ubírá a neobnovuje. Prodleva po sprintu ale běží dál.
		result["value"] = maxf(0.0, state["value"] - SNEAK_DRAIN * delta)
		result["delay"] = maxf(0.0, state["delay"] - delta)
	else:
		# Obnova začne až po uplynutí prodlevy; zbytek kroku se už počítá jako obnova.
		var wait: float = minf(state["delay"], delta)
		result["delay"] = state["delay"] - wait
		result["value"] = minf(MAX_VALUE, state["value"] + float(p["regen"]) * (delta - wait))

	if result["value"] <= 0.0:
		result["exhausted"] = true
	elif result["value"] >= float(p["unlock_at"]):
		result["exhausted"] = false
	return result


## Stačí stamina na jednorázový výdaj (úder, 0.0.3d)? Zamčená po vyčerpání nestačí nikdy.
static func can_afford(state: Dictionary, cost: float) -> bool:
	return not state["exhausted"] and float(state["value"]) >= cost - 0.000001


## Jednorázový výdaj (úder, pravidlo 14 obrany): ubere `cost` a nastaví prodlevu obnovy jako
## sprint. Když nestačí (`can_afford`), stamina klesne na 0 a zamkne se jako po sprintu.
static func spend(state: Dictionary, cost: float, regen_delay: float = REGEN_DELAY) -> Dictionary:
	var result := state.duplicate()
	result["delay"] = regen_delay
	if can_afford(state, cost):
		result["value"] = maxf(0.0, float(state["value"]) - cost)
	else:
		result["value"] = 0.0
	if result["value"] <= 0.0:
		result["exhausted"] = true
	return result
