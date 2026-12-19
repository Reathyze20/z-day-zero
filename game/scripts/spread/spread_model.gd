class_name SpreadModel
extends RefCounted
## Míra nákazy zón a stavový automat s hysterezí (0.0.9a, sireni.md pravidla 2–11).
## Čistá logika: model je Dictionary, krok je deterministický pro seed a čas.

enum ZoneState { CALM, NERVOUS, CHAOS, FALLEN }

const LONG_AGO: float = -1.0e9
## Referenční kruh hustoty, m (pravidlo 47). Na `tune_active_radius` nezávisí.
const REF_RADIUS: float = 50.0


## Výchozí laditelné hodnoty (sireni.md kap. 4). Klíče = názvy `tune_*` na SpreadDirectoru.
static func default_params() -> Dictionary:
	return {
		"tune_spread_speed": 1.0, "tune_spread_rate": 0.05, "tune_spread_neighbour": 0.2,
		"tune_seed_start": 0.35, "tune_spread_cap": 0.75, "tune_fall_timeout_s": 360.0,
		"tune_th_nervous": 0.05, "tune_th_chaos": 0.3, "tune_th_fallen": 0.8,
		"tune_state_band": 0.02, "tune_signal_min_s": 20.0, "tune_spread_tick_s": 1.0,
		"tune_circle_nervous": 1.0, "tune_circle_chaos": 3.0, "tune_circle_fallen": 5.0,
		"tune_ref_dwellings_ha": 20.0, "tune_density_min": 0.5, "tune_density_max": 1.5,
		"tune_front_pass_dist": 20.0, "tune_front_overshoot": 60.0,
		"tune_front_gather_s": 90.0, "tune_front_size": 14.0, "tune_front_speed": 1.0,
		"tune_front_width": 8.0, "tune_front_pull_radius": 15.0, "tune_front_rejoin_dist": 25.0,
		"tune_front_drop_share": 0.3, "tune_front_audio_radius": 120.0, "tune_front_warn_dist": 80.0,
	}


## Cíl stavu: rezidentů v referenčním kruhu 50 m při referenční zástavbě (pravidlo 47).
static func circle_target(state: int, params: Dictionary) -> float:
	match state:
		ZoneState.NERVOUS:
			return float(params["tune_circle_nervous"])
		ZoneState.CHAOS:
			return float(params["tune_circle_chaos"])
		ZoneState.FALLEN:
			return float(params["tune_circle_fallen"])
	return 0.0


## Zástavba zóny `f` z bytů na hektar proti `tune_ref_dwellings_ha`, v mezích `tune_density_*` (pravidlo 48).
## Zóna bez bytů (náměstí, průmysl) dostane dolní mez.
static func zone_f(dwellings: int, area_m2: float, params: Dictionary) -> float:
	var lo: float = float(params["tune_density_min"])
	var hi: float = float(params["tune_density_max"])
	if area_m2 <= 0.0 or float(params["tune_ref_dwellings_ha"]) <= 0.0:
		return lo
	var per_ha: float = float(dwellings) / (area_m2 / 10000.0)
	return clampf(per_ha / float(params["tune_ref_dwellings_ha"]), lo, hi)


## Hustota zóny v zombiích na m² (pravidlo 48): cíl stavu × f / plocha referenčního kruhu.
static func zone_density(state: int, dwellings: int, area_m2: float, params: Dictionary) -> float:
	return circle_target(state, params) * zone_f(dwellings, area_m2, params) / (PI * REF_RADIUS * REF_RADIUS)


## Další stav automatu: nejvýš o stupeň výš, až když `p` přesáhne práh o pásmo hystereze a od poslední
## změny uplynulo `tune_signal_min_s`. Zpět se nikdy nevrací (pravidla 8, 9).
static func next_state(p: float, state: int, since_change: float, params: Dictionary) -> int:
	if state >= ZoneState.FALLEN:
		return ZoneState.FALLEN
	var th: float = [params["tune_th_nervous"], params["tune_th_chaos"], params["tune_th_fallen"]][state]
	if p >= th + float(params["tune_state_band"]) and since_change >= float(params["tune_signal_min_s"]):
		return state + 1
	return state


## Nový model. `start_zone` = zóna hráče. Zdroj vybere seed z kandidátů (pravidla 3 a 52), když `source` není zadán.
## `player_zone` je zóna domova, jinak startu; ve hře ji ředitel přepisuje před každým tikem (pravidlo 53).
static func new_model(graph: Dictionary, seed_value: int, start_zone: StringName, params: Dictionary,
		source: StringName = &"", home_zone: StringName = &"") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var src: StringName = source
	if src == &"":
		var cand := ZoneGraph.source_candidates(graph, start_zone, home_zone)
		if cand.is_empty():
			cand.assign(ZoneGraph.ids(graph).filter(func(i: StringName) -> bool: return i != start_zone and i != home_zone))
		if cand.is_empty():
			cand.assign(ZoneGraph.ids(graph).filter(func(i: StringName) -> bool: return i != start_zone))
		src = cand[rng.randi() % cand.size()]
	var order: Array = ZoneGraph.ids(graph).duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = order[i]
		order[i] = order[j]
		order[j] = tmp
	# Při shodě `p` má přednost startovní zóna: fronta v pilotu musí projít hráčovou ulicí (log 2026-12-17).
	order.erase(start_zone)
	order.push_front(start_zone)
	var m := {"t": 0.0, "seed": seed_value, "start": start_zone, "source": src, "order_seed": order,
		"p": {}, "state": {}, "changed_at": {}, "at_cap": {}, "front": {},
		"home": home_zone, "player_zone": home_zone if home_zone != &"" else start_zone, "passed": false}
	for id: StringName in ZoneGraph.ids(graph):
		m["p"][id] = 0.0
		m["state"][id] = ZoneState.CALM
		m["changed_at"][id] = LONG_AGO
		m["at_cap"][id] = 0.0
	m["p"][src] = float(params["tune_seed_start"])
	return m


## Čas osy (spec start_a_finale ř. 30): `t` modelu je reálný čas, osa běží `speed`krát rychleji,
## stejně jako `DayClock.clock_time`. S ním se porovnávají všechny laditelné časy označené „osa“.
static func axis_time(model: Dictionary, speed: float) -> float:
	return float(model.get("t", 0.0)) * speed


## Krok o `dt` s. Vrátí změny stavů `[{zone, state}]` (pořadí podle `order`).
static func step(model: Dictionary, graph: Dictionary, dt: float, params: Dictionary) -> Array:
	var events: Array = []
	var speed: float = float(params["tune_spread_speed"])
	var old_p: Dictionary = model["p"].duplicate()
	var cap: float = float(params["tune_spread_cap"])
	model["t"] = float(model["t"]) + dt
	for id: StringName in ZoneGraph.ids(graph):
		if int(model["state"][id]) == ZoneState.FALLEN:
			continue
		var p: float = old_p[id]
		if id == model["source"]:
			p += float(params["tune_spread_rate"]) * speed * dt / 60.0
		else:
			var sum: float = 0.0
			for n: StringName in ZoneGraph.neighbors(graph, id):
				sum += float(old_p[n])
			p = minf(p + float(params["tune_spread_neighbour"]) * speed * sum * dt / 60.0, cap)
			# Pojistka běží až od vyražení fronty: zóna, kam fronta nedojde, padne `tune_fall_timeout_s` po ní.
			# Zónu hráče, kam fronta ještě míří (pravidlo 53), pojistka nepředběhne: shodí ji fronta.
			if p >= cap - 0.0001 and not (model["front"] as Dictionary).is_empty() and not _front_heading_to(model, id):
				model["at_cap"][id] = float(model["at_cap"][id]) + dt
		model["p"][id] = maxf(p, old_p[id])
		var ns := next_state(model["p"][id], model["state"][id], float(model["t"]) - float(model["changed_at"][id]), params)
		if ns != model["state"][id]:
			_set_state(model, id, ns)
			events.append({"zone": id, "state": ns})
		elif id != model["source"] and float(model["at_cap"][id]) >= float(params["tune_fall_timeout_s"]):
			if force_fall(model, id):
				events.append({"zone": id, "state": ZoneState.FALLEN})
	return events


## Míří živá fronta ještě do zóny `id` jako do zóny hráče (pravidlo 53)? Fáze 2 = `FrontLogic.Phase.DONE`.
static func _front_heading_to(model: Dictionary, id: StringName) -> bool:
	var front: Dictionary = model["front"]
	return not bool(model.get("passed", false)) and id == StringName(model.get("player_zone", &"")) \
		and not front.is_empty() and int(front["phase"]) != 2


## Zóna padne hned (vstup fronty, pojistka). Vrátí false, když už padlá byla.
static func force_fall(model: Dictionary, id: StringName) -> bool:
	if int(model["state"][id]) == ZoneState.FALLEN:
		return false
	model["p"][id] = 1.0
	_set_state(model, id, ZoneState.FALLEN)
	return true


static func _set_state(model: Dictionary, id: StringName, state: int) -> void:
	model["state"][id] = state
	model["changed_at"][id] = model["t"]


static func is_fallen(model: Dictionary, id: StringName) -> bool:
	return int(model["state"][id]) == ZoneState.FALLEN
