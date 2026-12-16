extends RefCounted
## Čistá logika souseda a pokusu (milník 0.0.3c): stavy proměny, spouštěč kousnutí,
## odpočty, třesení, vyhodnocení a souhrn pokusů. Bez scény, jen `static func`.
## Pravidla jsou v docs/design/promena_a_utek.md.

enum State { HEALTHY, BITTEN, CONVULSING, COLLAPSED, TURNED }
## Výsledek pokusu; RUNNING = pokus ještě běží.
enum Outcome { RUNNING, CAUGHT, ESCAPED, UNNOTICED }

## Barvy stavů (kapsle souseda a text v F3): světle modrá, žlutá, zelenošedá, tmavá, bílá.
const STATE_COLORS: Dictionary = {
	State.HEALTHY: Color(0.55, 0.76, 0.95),
	State.BITTEN: Color(0.95, 0.85, 0.3),
	State.CONVULSING: Color(0.5, 0.58, 0.42),
	State.COLLAPSED: Color(0.22, 0.27, 0.2),
	State.TURNED: Color(1.0, 1.0, 1.0),
}

## Výchozí časy fází (s), sdílí je `tune_*` souseda a test (součet 15 s).
const SHOCK_TIME_DEFAULT: float = 2.0
const CONVULSION_TIME_DEFAULT: float = 9.5
const COLLAPSE_TIME_DEFAULT: float = 2.5
const RISE_TIME_DEFAULT: float = 1.0
## Nejkratší ztuhnutí a nejkratší celkové varování (šok + křeče + ztuhnutí), s.
const MIN_COLLAPSE_TIME: float = 2.0
const MIN_WARNING_TIME: float = 4.0


## Čistý automat. Vstupy: `bitten` (kousač právě kousl), `state_time_left` (zbývající čas
## fáze v s). Výstup: {"state": State, "changed": bool}. Za jeden krok nejvýš o jeden stav,
## `TURNED` je koncový. Délku další fáze nastavuje scéna (viz `phase_time`).
static func next_state(state: State, inputs: Dictionary) -> Dictionary:
	var next := state
	match state:
		State.HEALTHY:
			if inputs["bitten"]:
				next = State.BITTEN
		State.BITTEN, State.CONVULSING, State.COLLAPSED:
			if float(inputs["state_time_left"]) <= 0.0:
				next = (state + 1) as State
	return {"state": next, "changed": next != state}


## Spustí se kousnutí? (a) hráč je do `radius` m a mezi ním a sousedem není zeď,
## nebo (b) od startu pokusu uplynulo `delay` s (pojistka).
static func should_trigger_bite(player_dist: float, wall_between: bool, elapsed: float,
		radius: float, delay: float) -> bool:
	if elapsed >= delay:
		return true
	return player_dist <= radius and not wall_between


## Kousnutí nastane, až kousač doběhne do dosahu `reach` m od souseda.
static func bite_landed(biter_dist: float, reach: float) -> bool:
	return biter_dist <= reach


## Kolik s zbývá do proměny (`TURNED`). `state_time_left` = zbytek aktuální fáze.
## Před kousnutím INF (odpočet neběží), po proměně 0.
static func time_to_turn(state: State, state_time_left: float, convulsion_time: float,
		collapse_time: float) -> float:
	var left := maxf(state_time_left, 0.0)
	match state:
		State.BITTEN:
			return left + convulsion_time + collapse_time
		State.CONVULSING:
			return left + collapse_time
		State.COLLAPSED:
			return left
		State.TURNED:
			return 0.0
	return INF


## Kolik s uplynulo od kousnutí. V `TURNED` se přičítá `since_turned` (zombie vstává).
static func time_since_bite(state: State, state_time_left: float, shock_time: float,
		convulsion_time: float, collapse_time: float, since_turned: float) -> float:
	var left := maxf(state_time_left, 0.0)
	match state:
		State.BITTEN:
			return shock_time - left
		State.CONVULSING:
			return shock_time + convulsion_time - left
		State.COLLAPSED:
			return shock_time + convulsion_time + collapse_time - left
		State.TURNED:
			return shock_time + convulsion_time + collapse_time + since_turned
	return 0.0


## Celá proměna od kousnutí po zombie, která se pohne (šok + křeče + ztuhnutí + vstání).
static func total_time(shock: float, convulsion: float, collapse: float, rise: float) -> float:
	return shock + convulsion + collapse + rise


## Je varování férové? Ztuhnutí aspoň 2 s a celkové varování aspoň 4 s.
static func warning_is_fair(shock: float, convulsion: float, collapse: float) -> bool:
	return collapse >= MIN_COLLAPSE_TIME and shock + convulsion + collapse >= MIN_WARNING_TIME


## Vodorovná výchylka kapsle při křečích v čase `t` (s): dvě nesouměřitelné sinusovky,
## aby třesení nepůsobilo jako kyvadlo. Délka je vždy <= `amplitude` (m).
static func convulsion_offset(t: float, amplitude: float, rate: float) -> Vector2:
	if amplitude <= 0.0 or rate <= 0.0:
		return Vector2.ZERO
	var phase := TAU * rate * t
	var raw := Vector2(sin(phase), sin(phase * 1.37 + 0.8) * 0.7)
	return raw.limit_length(1.0) * amplitude


## Jde zombie po vstání rovnou do `CHASE`? Jen když je hráč do `aware_radius` m (včetně).
static func turn_awareness(player_dist: float, aware_radius: float) -> bool:
	return player_dist <= aware_radius


## Výsledek pokusu po proměně. `caught` = první chycení po proměně, `was_chase` = zombie byla
## aspoň jednou v CHASE, `now_wander_after_chase` = po CHASE je zpátky ve WANDER.
## Přednost: CAUGHT, pak ESCAPED (jen po CHASE), pak UNNOTICED (timeout bez CHASE).
static func evaluate_attempt(caught: bool, was_chase: bool, now_wander_after_chase: bool,
		time_since_turn: float, timeout: float) -> Outcome:
	if caught:
		return Outcome.CAUGHT
	if was_chase:
		return Outcome.ESCAPED if now_wander_after_chase else Outcome.RUNNING
	if time_since_turn >= timeout:
		return Outcome.UNNOTICED
	return Outcome.RUNNING


## Viděl hráč souseda (kousnutí / proměnu)? Do `watch_radius` m a bez zdi mezi nimi.
static func watched(player_dist: float, wall_between: bool, watch_radius: float) -> bool:
	return player_dist <= watch_radius and not wall_between


## Utíkal hráč předem? Mezi kousnutím a začátkem ztuhnutí se vzdálil aspoň o `threshold` m.
static func fled_early(dist_at_bite: float, dist_at_collapse: float, threshold: float) -> bool:
	return dist_at_collapse - dist_at_bite >= threshold


## Souhrn dokončených pokusů pro F3. Pokus je Dictionary s klíči `outcome` (Outcome),
## `saw_bite`, `watched_turn`, `fled_early` (bool). Chybějící klíč = false.
static func summarize(attempts: Array) -> Dictionary:
	var s := {"total": 0, "caught": 0, "escaped": 0, "unnoticed": 0,
		"saw_bite": 0, "watched_turn": 0, "fled_early": 0}
	for a: Dictionary in attempts:
		s["total"] += 1
		match int(a.get("outcome", Outcome.RUNNING)):
			Outcome.CAUGHT:
				s["caught"] += 1
			Outcome.ESCAPED:
				s["escaped"] += 1
			Outcome.UNNOTICED:
				s["unnoticed"] += 1
		for flag: String in ["saw_bite", "watched_turn", "fled_early"]:
			if a.get(flag, false):
				s[flag] += 1
	return s
