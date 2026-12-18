class_name UtilityState
extends RefCounted
## Proud a voda podle stavu zón (0.0.9b, docs/design/proud_a_voda.md pravidla 1–8, 14).
## Čistá logika nad modelem šíření (`SpreadModel`): žádný vlastní stav, vše se dopočte ze `model["p"]`,
## `model["state"]`, `model["changed_at"]` a času `model["t"]`. Stejný model = stejný proud a voda.

enum Phase { ON, FLICKER, OFF }

## Mez blikání světla, s: nejkratší a nejdelší délka jednoho bliknutí (pravidlo 9).
const BLINK_MIN_S: float = 0.3
const BLINK_MAX_S: float = 1.2
## Nepravidelnost rozestupu bliknutí, podíl `tune_flicker_interval_s` (± 40 %).
const BLINK_JITTER: float = 0.4


## Výchozí laditelné hodnoty (kap. 4 specifikace). Klíče = názvy `tune_*` na `UtilityDirector`.
static func default_params() -> Dictionary:
	return {
		"tune_power_flicker_p": 0.75, "tune_power_off_delay_s": 60.0, "tune_flicker_interval_s": 25.0,
		"tune_water_reserve_s": 240.0, "tune_water_floor_loss_s": 60.0, "tune_water_warn_s": 15.0,
		"tune_drip_interval_s": 2.5,
	}


## Největší `p` ze zóny a jejích 4-sousedů (pravidlo 2). Neznámá zóna = 0.
static func grid_p(model: Dictionary, graph: Dictionary, zone: StringName) -> float:
	if not (model["p"] as Dictionary).has(zone):
		return 0.0
	var best: float = float(model["p"][zone])
	for n: StringName in ZoneGraph.neighbors(graph, zone):
		best = maxf(best, float(model["p"][n]))
	return best


## Čas pádu zóny (s od začátku běhu), INF když ještě nepadla.
static func fall_at(model: Dictionary, zone: StringName) -> float:
	if int((model["state"] as Dictionary).get(zone, SpreadModel.ZoneState.CALM)) != SpreadModel.ZoneState.FALLEN:
		return INF
	return float(model["changed_at"][zone])


## Fáze proudu při vynuceném výpadku bez šíření (scénář F6 „Proud padá“): do `off_at - lead` svítí, pak
## `lead` s bliká a od `off_at` je `OFF`. `off_at = INF` = nic nenaplánováno.
static func forced_phase(clock: float, off_at: float, lead: float) -> int:
	if clock >= off_at:
		return Phase.OFF
	if clock >= off_at - lead:
		return Phase.FLICKER
	return Phase.ON


## Čas, kdy proud zóny přešel (nebo přejde) do `OFF`: vlastní pád hned, pád souseda po `tune_power_off_delay_s`
## (pravidla 3 a 4). INF = zatím žádný pád v okolí. Proud se nikdy nevrací.
static func power_off_at(model: Dictionary, graph: Dictionary, zone: StringName, params: Dictionary) -> float:
	var at: float = fall_at(model, zone)
	var delay: float = float(params["tune_power_off_delay_s"])
	for n: StringName in ZoneGraph.neighbors(graph, zone):
		at = minf(at, fall_at(model, n) + delay)
	return at


## Fáze proudu zóny v čase `t` (výchozí aktuální čas modelu). `OFF` je konečný.
static func power_phase(model: Dictionary, graph: Dictionary, zone: StringName, params: Dictionary,
		t: float = -1.0) -> int:
	var now: float = float(model["t"]) if t < 0.0 else t
	if power_off_at(model, graph, zone, params) <= now:
		return Phase.OFF
	if grid_p(model, graph, zone) >= float(params["tune_power_flicker_p"]):
		return Phase.FLICKER
	return Phase.ON


## Čas, kdy vyschne voda v patře `floor_index` (pravidlo 5). Vlastní pád zóny vypne vodu ve všech patrech hned;
## jinak `max(off, off + rezerva − patro × ztráta)`, takže vyšší patro vyschne dřív a nejdřív s proudem.
static func water_off_at(model: Dictionary, graph: Dictionary, zone: StringName, floor_index: int,
		params: Dictionary) -> float:
	var own: float = fall_at(model, zone)
	if own < INF:
		return own
	var off: float = power_off_at(model, graph, zone, params)
	if off == INF:
		return INF
	var extra: float = float(params["tune_water_reserve_s"]) - float(maxi(floor_index, 0)) * float(params["tune_water_floor_loss_s"])
	return off + maxf(extra, 0.0)


## Teče voda v patře v čase `t` (výchozí aktuální čas modelu)?
static func water_on(model: Dictionary, graph: Dictionary, zone: StringName, floor_index: int, params: Dictionary,
		t: float = -1.0) -> bool:
	var now: float = float(model["t"]) if t < 0.0 else t
	return now < water_off_at(model, graph, zone, floor_index, params)


## Je posledních `tune_water_warn_s` s před výpadkem vody v patře a proud už bliká nebo je vypnutý (pravidlo 12)?
static func water_warning(model: Dictionary, graph: Dictionary, zone: StringName, floor_index: int,
		params: Dictionary, t: float = -1.0) -> bool:
	var now: float = float(model["t"]) if t < 0.0 else t
	var off: float = water_off_at(model, graph, zone, floor_index, params)
	if off == INF or now >= off:
		return false
	if power_phase(model, graph, zone, params, now) == Phase.ON:
		return false
	return now >= off - float(params["tune_water_warn_s"])


## Je právě teď světlo zhasnuté bliknutím? `since` = čas od začátku blikání (s). Rozestupy `interval` ± 40 %
## a délky 0,3–1,2 s jsou deterministické pro `salt` (pravidlo 9: nepravidelně, ale seedovaně).
static func blink_dark(salt: int, since: float, interval: float) -> bool:
	if since < 0.0:
		return false
	var start: float = 0.0
	for i in 200:
		start += interval * (1.0 + BLINK_JITTER * (_unit(salt, i * 2) * 2.0 - 1.0))
		var length: float = BLINK_MIN_S + (BLINK_MAX_S - BLINK_MIN_S) * _unit(salt, i * 2 + 1)
		if since < start:
			return false
		if since < start + length:
			return true
		start += length
	return false


## Deterministické číslo 0–1 pro (`salt`, `index`).
static func _unit(salt: int, index: int) -> float:
	return float(hash([salt, index]) & 0xFFFF) / 65536.0
