extends RefCounted
## Žízeň (0.0.6, docs/design/loot.md, pravidla 23–28). Čistá logika: hodnota 0–100, tři pásma s hysterezí,
## účinky na výdrž a časování kašle. Nezpomaluje odezvu (princip 6), nezabíjí (pravidlo 27).

enum Band { FRESH, THIRSTY, PARCHED }

const MAX_VALUE: float = 100.0
## Hystereze pásem dolů (body), ať stav neblikne při pití po malých dávkách (pravidlo 24).
const HYSTERESIS: float = 5.0
## Kašel předem ohlásí hlas a zášklub tolik sekund před hlukem (pravidlo 26).
const COUGH_TELEGRAPH: float = 0.25
## Kolísání intervalu kašle (±), pravidlo 26.
const COUGH_JITTER: float = 0.3


static func initial() -> Dictionary:
	return {"value": 0.0, "band": Band.FRESH}


## Pásmo pro `value` s hysterezí podle předchozího pásma `prev`.
static func band_for(value: float, prev: int, thirsty_at: float, parched_at: float) -> int:
	var band := prev
	if band == Band.FRESH and value >= thirsty_at:
		band = Band.THIRSTY
	if band == Band.THIRSTY and value >= parched_at:
		band = Band.PARCHED
	if band == Band.PARCHED and value < parched_at - HYSTERESIS:
		band = Band.THIRSTY
	if band == Band.THIRSTY and value < thirsty_at - HYSTERESIS:
		band = Band.FRESH
	return band


## Krok žízně o `delta` s: roste `100 / full_time` za sekundu, nejvýš 100 (pravidla 23, 27).
static func step(state: Dictionary, delta: float, full_time: float, thirsty_at: float, parched_at: float) -> Dictionary:
	var value := minf(float(state["value"]) + delta * MAX_VALUE / maxf(full_time, 0.001), MAX_VALUE)
	return {"value": value, "band": band_for(value, int(state["band"]), thirsty_at, parched_at)}


## Napití: `hydration` sníží hodnotu, nejméně na 0 (pravidlo 28).
static func drink(state: Dictionary, hydration: float, thirsty_at: float, parched_at: float) -> Dictionary:
	var value := maxf(float(state["value"]) - hydration, 0.0)
	return {"value": value, "band": band_for(value, int(state["band"]), thirsty_at, parched_at)}


## Napití z kohoutku srazí žízeň na 0 (pravidlo 28).
static func drink_all(state: Dictionary, thirsty_at: float, parched_at: float) -> Dictionary:
	return drink(state, MAX_VALUE, thirsty_at, parched_at)


## Násobič obnovy staminy (pravidlo 25).
static func regen_mult(band: int, thirsty_mult: float, parched_mult: float) -> float:
	match band:
		Band.THIRSTY:
			return thirsty_mult
		Band.PARCHED:
			return parched_mult
	return 1.0


## Strop staminy (pravidlo 25): jen vyschlý má nižší maximum.
static func stamina_cap(band: int, parched_cap: float) -> float:
	return parched_cap if band == Band.PARCHED else MAX_VALUE


## Interval do dalšího kašle (pravidlo 26): `interval` × (1 ± 30 %), seedovaně podle pořadí kašle.
static func cough_interval(seed_value: int, index: int, interval: float) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("cough|%d|%d" % [seed_value, index])
	return interval * (1.0 + COUGH_JITTER * rng.randf_range(-1.0, 1.0))


## Krok časovače kašle: dokud není vyschlý, časovač se nehýbe. Vrací {left, telegraph, cough}:
## `telegraph` = právě teď přešel do ohlášení (0,25 s před hlukem), `cough` = právě zakašlal.
static func cough_step(left: float, delta: float, band: int) -> Dictionary:
	if band != Band.PARCHED:
		return {"left": left, "telegraph": false, "cough": false}
	var now := left - delta
	return {"left": now, "telegraph": left > COUGH_TELEGRAPH and now <= COUGH_TELEGRAPH, "cough": now <= 0.0}


static func band_name(band: int) -> String:
	match band:
		Band.THIRSTY:
			return "žíznivý"
		Band.PARCHED:
			return "vyschlý"
	return "svěží"
