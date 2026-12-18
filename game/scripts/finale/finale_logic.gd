class_name FinaleLogic
extends RefCounted
## Čistá logika finále (0.0.10, start_a_finale.md): stav evakuace, okno výdejny, výběr míst.

enum EvacState { ANNOUNCED, OPEN, DEPARTED }


## Pravidlo 26: OPEN = začalo svítání a skončila fronta, nejpozději `latest_s` na ose.
static func evac_state(axis_t: float, dawn: bool, front_done: bool, latest_s: float) -> int:
	if axis_t >= latest_s or (dawn and front_done):
		return EvacState.OPEN
	return EvacState.ANNOUNCED


## Pravidlo 26: DEPARTED nastane `wait_s` (osa) po otevření. `open_at` < 0 = ještě neotevřeno.
static func is_departed(axis_t: float, open_at: float, wait_s: float) -> bool:
	return open_at >= 0.0 and axis_t - open_at >= wait_s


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


## Pravidlo 21: okno výdejny je otevřené od hlášení do pádu své zóny.
static func dispensary_open(announced: bool, zone_state: int, fallen_state: int) -> bool:
	return announced and zone_state < fallen_state


enum IntroPhase { CAPTION, HINT, NONE }


## Pravidlo 3: nejdřív úvodní titulek `intro_s`, potom nápověda mapy `hint_s` (0 = bez nápovědy).
static func intro_phase(t: float, intro_s: float, hint_s: float) -> int:
	if t < intro_s:
		return IntroPhase.CAPTION
	if t < intro_s + hint_s:
		return IntroPhase.HINT
	return IntroPhase.NONE
