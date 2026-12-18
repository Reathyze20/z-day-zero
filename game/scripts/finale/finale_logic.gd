class_name FinaleLogic
extends RefCounted
## Čistá logika finále (0.0.10, start_a_finale.md): stav evakuace, okno výdejny, výběr míst.

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")

enum EvacState { ANNOUNCED, OPEN, DEPARTED }


## Pravidlo 26: OPEN = začalo svítání a skončila fronta, nejpozději `latest_s` na ose.
static func evac_state(axis_t: float, dawn: bool, front_done: bool, latest_s: float) -> int:
	if axis_t >= latest_s or (dawn and front_done):
		return EvacState.OPEN
	return EvacState.ANNOUNCED


## Pravidlo 26: DEPARTED nastane `wait_s` (osa) po otevření. `open_at` < 0 = ještě neotevřeno.
static func is_departed(axis_t: float, open_at: float, wait_s: float) -> bool:
	return open_at >= 0.0 and axis_t - open_at >= wait_s


## Pravidlo 26 jako jednosměrný automat ANNOUNCED → OPEN → DEPARTED (zpět se nevrací).
## `dawn` je zachycený příznak (svítání už začalo), `open_at` je osa otevření (< 0 = neotevřeno).
static func evac_next(state: int, axis_t: float, dawn: bool, front_done: bool, open_at: float,
		latest_s: float, wait_s: float) -> int:
	match state:
		EvacState.ANNOUNCED:
			return evac_state(axis_t, dawn, front_done, latest_s)
		EvacState.OPEN:
			return EvacState.DEPARTED if is_departed(axis_t, open_at, wait_s) else EvacState.OPEN
	return EvacState.DEPARTED


## Pravidlo 25: průchod v zátarasu `min_d` až `max_d` po trase od domova. `cands`: [{id, dist}].
## V rozsahu bere nejbližší ke středu rozsahu, jinak nejbližší k rozsahu (fallback = true); remíza podle id.
static func pick_evac_gate(cands: Array, min_d: float, max_d: float) -> Dictionary:
	var mid: float = (min_d + max_d) * 0.5
	var best: Dictionary = {}
	var best_key: float = INF
	for c: Dictionary in cands:
		var d: float = float(c["dist"])
		var inside: bool = d >= min_d and d <= max_d
		# Kandidáti v rozsahu mají vždy přednost (klíč pod 0), ostatní podle vzdálenosti k rozsahu.
		var key: float = absf(d - mid) - 1.0e6 if inside else maxf(min_d - d, d - max_d)
		if key < best_key or (is_equal_approx(key, best_key) and int(c["id"]) < int(best["id"])):
			best_key = key
			best = {"id": c["id"], "fallback": not inside}
	return best


## Pravidlo 20: čas prvního pádu každé zóny z událostí předpovědi (`SpreadSim.run`), zóna -> s.
## `axis_scale` = `tune_spread_speed`: časy událostí jsou reálné, výsledek je na ose (BUG-42).
static func fall_times(events: Array, fallen_state: int, axis_scale: float = 1.0) -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in events:
		if e.get("type", "") == "state" and int(e["state"]) == fallen_state and not out.has(e["zone"]):
			out[e["zone"]] = float(e["t"]) * axis_scale
	return out


## Pravidlo 20: zóna s časem pádu nejblíž `target_s`, mimo vyloučené zóny (start, domov).
## `fall_times`: zóna (StringName) -> čas pádu v s. Remíza se řeší abecedně (determinismus).
static func pick_dispensary_zone(fall_times: Dictionary, excluded: Array, target_s: float) -> StringName:
	var best: StringName = &""
	var best_d: float = INF
	var keys: Array = fall_times.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	for z: Variant in keys:
		if excluded.has(z):
			continue
		var d: float = absf(float(fall_times[z]) - target_s)
		if d < best_d:
			best_d = d
			best = z as StringName
	return best


## Pravidlo 20: budova nejblíž domovu (po trase) do `max_dist`. `buildings`: [{id, zone, dist}].
## Vrací {id, fallback}; bez budovy v zóně vezme nejbližší v jiné zóně než vyloučené (fallback = true).
static func pick_dispensary_building(buildings: Array, zone: StringName, excluded_zones: Array, max_dist: float) -> Dictionary:
	var best: Dictionary = {}
	for b: Dictionary in buildings:
		if b["zone"] != zone or float(b["dist"]) > max_dist:
			continue
		if best.is_empty() or float(b["dist"]) < float(best["dist"]) or (is_equal_approx(float(b["dist"]), float(best["dist"])) and String(b["id"]) < String(best["id"])):
			best = b
	if not best.is_empty():
		return {"id": best["id"], "fallback": false}
	for b: Dictionary in buildings:
		if excluded_zones.has(b["zone"]):
			continue
		if best.is_empty() or float(b["dist"]) < float(best["dist"]):
			best = b
	if best.is_empty():
		return {}
	return {"id": best["id"], "fallback": true}


## Pravidlo 20 celé: zóna z předpovědi + budova v ní. Vrací {zone, id, fallback} nebo prázdný slovník.
## Výběr závisí jen na vstupech (seed a předpověď), tedy je deterministický.
static func choose_dispensary(times: Dictionary, buildings: Array, start_zone: StringName, home_zone: StringName,
		target_s: float, max_dist: float) -> Dictionary:
	var excluded: Array = [start_zone, home_zone]
	var zone: StringName = pick_dispensary_zone(times, excluded, target_s)
	if zone == &"":
		return {}
	var b: Dictionary = pick_dispensary_building(buildings, zone, [home_zone], max_dist)
	if b.is_empty():
		return {}
	var picked_zone: StringName = zone
	for cand: Dictionary in buildings:
		if cand["id"] == b["id"]:
			picked_zone = cand["zone"]
	return {"zone": picked_zone, "id": b["id"], "fallback": b["fallback"]}


## Pravidlo 21: okno výdejny je otevřené od hlášení do pádu své zóny.
static func dispensary_open(announced: bool, zone_state: int, fallen_state: int) -> bool:
	return announced and zone_state < fallen_state


## Pravidlo 14: popisek výdejny na mapě a v rozhlasu (jméno budovy, jinak ulice, jinak obecně).
static func place_label(building_name: String, street_name: String) -> String:
	if building_name != "":
		return building_name
	if street_name != "":
		return "budova v ulici %s" % street_name
	return "budova civilní obrany"


## Pravidla 14 a 25: popisek shromaždiště na mapě a v rozhlasu podle ulice, kterou zátaras uzavírá.
static func evac_label(street_name: String) -> String:
	if street_name != "":
		return "zátaras v ulici %s" % street_name
	return "zátaras na okraji města"


## Pravidlo 24: pád zóny se projeví (dveře vyražené, pulty prázdné), až když hráč není v budově
## a pulty nejsou v záběru kamery (princip 10, žádné pop-in před očima).
static func can_close(player_inside: bool, counters_in_view: bool) -> bool:
	return not player_inside and not counters_in_view


enum IntroPhase { CAPTION, HINT, NONE }


## Pravidlo 3: nejdřív úvodní titulek `intro_s`, potom nápověda mapy `hint_s` (0 = bez nápovědy).
static func intro_phase(t: float, intro_s: float, hint_s: float) -> int:
	if t < intro_s:
		return IntroPhase.CAPTION
	if t < intro_s + hint_s:
		return IntroPhase.HINT
	return IntroPhase.NONE


## Pravidlo 32: nadpis konečné obrazovky podle výsledku běhu; jiný výsledek obrazovku nemá (prázdný).
static func outcome_title(outcome: int) -> String:
	match outcome:
		Brain.Outcome.EVACUATED:
			return "Evakuován"
		Brain.Outcome.DEAD:
			return "Kousnut"
		Brain.Outcome.STAYED:
			return "Zůstal ve městě"
	return ""


## Pravidlo 32: souhrn běhu na konečné obrazovce (seed, doba běhu, výdejna, fronta doma).
static func end_summary(seed_code: String, seconds: float, visited_dispensary: bool, front_at_home: bool) -> PackedStringArray:
	var total: int = floori(maxf(seconds, 0.0))
	return PackedStringArray([
		"Seed: %s" % seed_code,
		"Doba běhu: %d:%02d" % [total / 60, total % 60],
		"Ve výdejně: %s" % ("ano" if visited_dispensary else "ne"),
		"Frontu přečkal doma: %s" % ("ano" if front_at_home else "ne"),
	])
