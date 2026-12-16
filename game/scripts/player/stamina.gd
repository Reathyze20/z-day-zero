extends RefCounted
## Stamina hráče. Čistá logika bez scény: `step` vezme stav, režim pohybu
## a čas a vrátí nový stav. Pravidla jsou v docs/GDD.md (kapitola Hráč).

enum Mode { IDLE, SNEAK, WALK, SPRINT }

const MAX_VALUE := 100.0
const SPRINT_DRAIN := 25.0
const SNEAK_DRAIN := 3.0
const REGEN := 15.0
const REGEN_DELAY := 1.0
const UNLOCK_AT := 30.0


static func initial() -> Dictionary:
	return {"value": MAX_VALUE, "delay": 0.0, "exhausted": false}


## Režim, který hráč skutečně provádí: po vyčerpání se sprint i plížení
## chovají jako chůze (rychlost, hluk i obnova).
static func effective_mode(state: Dictionary, mode: Mode) -> Mode:
	if (mode == Mode.SPRINT or mode == Mode.SNEAK) and state["exhausted"]:
		return Mode.WALK
	return mode


static func step(state: Dictionary, mode: Mode, delta: float) -> Dictionary:
	var result := state.duplicate()
	var effective := effective_mode(state, mode)

	if effective == Mode.SPRINT:
		result["value"] = maxf(0.0, state["value"] - SPRINT_DRAIN * delta)
		result["delay"] = REGEN_DELAY
	elif effective == Mode.SNEAK:
		# Plížení je náročné: ubírá a neobnovuje. Prodleva po sprintu ale běží dál.
		result["value"] = maxf(0.0, state["value"] - SNEAK_DRAIN * delta)
		result["delay"] = maxf(0.0, state["delay"] - delta)
	else:
		# Obnova začne až po uplynutí prodlevy; zbytek kroku se už počítá jako obnova.
		var wait: float = minf(state["delay"], delta)
		result["delay"] = state["delay"] - wait
		result["value"] = minf(MAX_VALUE, state["value"] + REGEN * (delta - wait))

	if result["value"] <= 0.0:
		result["exhausted"] = true
	elif result["value"] >= UNLOCK_AT:
		result["exhausted"] = false
	return result


## Stačí stamina na jednorázový výdaj (úder, 0.0.3d)? Zamčená po vyčerpání nestačí nikdy.
static func can_afford(state: Dictionary, cost: float) -> bool:
	return not state["exhausted"] and float(state["value"]) >= cost - 0.000001


## Jednorázový výdaj (úder, pravidlo 14 obrany): ubere `cost` a nastaví prodlevu obnovy jako
## sprint. Když nestačí (`can_afford`), stamina klesne na 0 a zamkne se jako po sprintu.
static func spend(state: Dictionary, cost: float) -> Dictionary:
	var result := state.duplicate()
	result["delay"] = REGEN_DELAY
	if can_afford(state, cost):
		result["value"] = maxf(0.0, float(state["value"]) - cost)
	else:
		result["value"] = 0.0
	if result["value"] <= 0.0:
		result["exhausted"] = true
	return result
