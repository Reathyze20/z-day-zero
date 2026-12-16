extends RefCounted
## Čistá logika souseda a pokusu (milník 0.0.3c): stavy proměny, spouštěč kousnutí,
## odpočty, třesení, vyhodnocení a souhrn pokusů. Bez scény, jen `static func`.
## Pravidla jsou v docs/design/promena_a_utek.md.

## DOWN = soused leží a kousač ho žere (0.0.3c po úpravě režiséra).
enum State { HEALTHY, BITTEN, DOWN, CONVULSING, COLLAPSED, TURNED }
## Výsledek pokusu; RUNNING = pokus ještě běží.
enum Outcome { RUNNING, CAUGHT, ESCAPED, UNNOTICED }
## Reakce zombie po vstání z proměny (pravidlo 9).
enum RiseReaction { CHASE, INVESTIGATE, WANDER }

## Barvy stavů (kapsle souseda a text v F3): světle modrá, žlutá (šok i krmení),
## zelenošedá, tmavá, bílá.
const STATE_COLORS: Dictionary = {
	State.HEALTHY: Color(0.55, 0.76, 0.95),
	State.BITTEN: Color(0.95, 0.85, 0.3),
	State.DOWN: Color(0.95, 0.85, 0.3),
	State.CONVULSING: Color(0.5, 0.58, 0.42),
	State.COLLAPSED: Color(0.22, 0.27, 0.2),
	State.TURNED: Color(1.0, 1.0, 1.0),
}

## Výchozí časy fází (s), sdílí je `tune_*` souseda a test (součet 15 s).
const SHOCK_TIME_DEFAULT: float = 1.5
const FEED_TIME_DEFAULT: float = 7.5
const CONVULSION_TIME_DEFAULT: float = 2.5
const COLLAPSE_TIME_DEFAULT: float = 2.5
const RISE_TIME_DEFAULT: float = 1.0
## Krmení (pravidlo 7): kousač se nakloní nad souseda o FEED_LEAN_DEG a rytmicky se zvedá
## a sklání (FEED_BOB_RATE Hz, FEED_BOB_AMPLITUDE m). Soused trhne ve stejném rytmu.
const FEED_LEAN_DEG: float = 50.0
const FEED_BOB_RATE: float = 2.5
const FEED_BOB_AMPLITUDE: float = 0.25
## Nejkratší ztuhnutí a nejkratší celkové varování (šok + krmení + křeče + ztuhnutí), s.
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
		State.BITTEN, State.DOWN, State.CONVULSING, State.COLLAPSED:
			if float(inputs["state_time_left"]) <= 0.0:
				next = (state + 1) as State
	return {"state": next, "changed": next != state}


## Fáze, kterými soused projde od kousnutí až do `target` včetně (scénáře F6 skáčou do fáze
## přes všechny mezi, aby měření pokusu dostalo stejné události jako při hraní). Zdravý = nic.
static func path_to(target: State) -> Array[State]:
	var result: Array[State] = []
	for s in range(State.BITTEN, int(target) + 1):
		result.append(s as State)
	return result


## Spustí se kousnutí? (a) hráč je do `radius` m, mezi ním a sousedem není zeď a soused
## je v záběru kamery (`in_view`, BUG-7: kousnutí nikdy mimo obraz), nebo (b) od startu
## pokusu uplynulo `delay` s (pojistka, hráč u kousnutí být nemusí).
static func should_trigger_bite(player_dist: float, wall_between: bool, in_view: bool,
		elapsed: float, radius: float, delay: float) -> bool:
	if elapsed >= delay:
		return true
	return player_dist <= radius and not wall_between and in_view


## Je promítnutý bod v záběru kamery s rezervou od okraje (BUG-7, pravidlo 6)?
## `screen_pos` = `Camera3D.unproject_position`, `behind` = `Camera3D.is_position_behind`
## (bod za kamerou se promítne nesmyslně, proto se vylučuje). `margin` je podíl šířky
## a výšky viewportu, o který musí bod ležet dál od každého okraje.
static func in_view(screen_pos: Vector2, behind: bool, viewport_size: Vector2, margin: float) -> bool:
	if behind or viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return false
	var m := viewport_size * margin
	return screen_pos.x >= m.x and screen_pos.x <= viewport_size.x - m.x \
		and screen_pos.y >= m.y and screen_pos.y <= viewport_size.y - m.y


## Kousnutí nastane, až kousač doběhne do dosahu `reach` m od souseda.
static func bite_landed(biter_dist: float, reach: float) -> bool:
	return biter_dist <= reach


## Fáze podle času `t` (s) od kousnutí: před kousnutím HEALTHY, pak BITTEN, DOWN,
## CONVULSING, COLLAPSED a od součtu všech čtyř fází TURNED. Hranice patří další fázi.
static func phase_for_time(t: float, shock: float, feed: float, convulsion: float,
		collapse: float) -> State:
	if t < 0.0:
		return State.HEALTHY
	var ends: Array[float] = [shock, shock + feed, shock + feed + convulsion,
		shock + feed + convulsion + collapse]
	var phases: Array[State] = [State.BITTEN, State.DOWN, State.CONVULSING, State.COLLAPSED]
	for i in ends.size():
		if t < ends[i]:
			return phases[i]
	return State.TURNED


## Kolik s zbývá do proměny (`TURNED`). `state_time_left` = zbytek aktuální fáze.
## Před kousnutím INF (odpočet neběží), po proměně 0.
static func time_to_turn(state: State, state_time_left: float, feed_time: float,
		convulsion_time: float, collapse_time: float) -> float:
	var left := maxf(state_time_left, 0.0)
	match state:
		State.BITTEN:
			return left + feed_time + convulsion_time + collapse_time
		State.DOWN:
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
		feed_time: float, convulsion_time: float, collapse_time: float, since_turned: float) -> float:
	var left := maxf(state_time_left, 0.0)
	match state:
		State.BITTEN:
			return shock_time - left
		State.DOWN:
			return shock_time + feed_time - left
		State.CONVULSING:
			return shock_time + feed_time + convulsion_time - left
		State.COLLAPSED:
			return shock_time + feed_time + convulsion_time + collapse_time - left
		State.TURNED:
			return shock_time + feed_time + convulsion_time + collapse_time + since_turned
	return 0.0


## Celá proměna od kousnutí po zombie, která se pohne (šok + krmení + křeče + ztuhnutí + vstání).
static func total_time(shock: float, feed: float, convulsion: float, collapse: float,
		rise: float) -> float:
	return shock + feed + convulsion + collapse + rise


## Je varování férové? Ztuhnutí aspoň 2 s a celkové varování (šok + krmení + křeče
## + ztuhnutí) aspoň 4 s.
static func warning_is_fair(shock: float, feed: float, convulsion: float, collapse: float) -> bool:
	return collapse >= MIN_COLLAPSE_TIME and shock + feed + convulsion + collapse >= MIN_WARNING_TIME


## Vodorovná výchylka kapsle při křečích v čase `t` (s): dvě nesouměřitelné sinusovky,
## aby třesení nepůsobilo jako kyvadlo. Délka je vždy <= `amplitude` (m).
static func convulsion_offset(t: float, amplitude: float, rate: float) -> Vector2:
	if amplitude <= 0.0 or rate <= 0.0:
		return Vector2.ZERO
	var phase := TAU * rate * t
	var raw := Vector2(sin(phase), sin(phase * 1.37 + 0.8) * 0.7)
	return raw.limit_length(1.0) * amplitude


## Svislá výchylka hlavy kousače při krmení v čase `t` (s): zvedá se a sklání `rate`× za
## sekundu, nejvýš o `amplitude` m na obě strany. Soused podle ní drobně trhne (pravidlo 7).
static func feed_bob(t: float, amplitude: float, rate: float) -> float:
	if amplitude <= 0.0 or rate <= 0.0:
		return 0.0
	return sin(TAU * rate * t) * amplitude


## Co udělá zombie po vstání (pravidlo 9, rozhodnutí producenta): hráč do `aware_radius` m
## (včetně) bez zdi = CHASE se sprintem, do poloměru za zdí = INVESTIGATE na jeho pozici
## (pravidlo 10, žádná všudypřítomnost, úkryt je férový), jinak WANDER.
static func rise_reaction(player_dist: float, wall_between: bool, aware_radius: float) -> RiseReaction:
	if player_dist > aware_radius:
		return RiseReaction.WANDER
	return RiseReaction.INVESTIGATE if wall_between else RiseReaction.CHASE


## Výsledek pokusu po kousnutí (pravidlo 16). `caught` = chycení kteroukoli zombií,
## `settled` = zombie ze souseda už dovstávala (před proměnou a během vstávání false),
## `any_chase_seen` = některá zombie byla aspoň jednou v CHASE, `all_calm_after_chase` =
## všechny aktivní zombie jsou po CHASE zpátky ve WANDER. `time_since_turn` = s od proměny.
## Přednost: CAUGHT (kdykoli), pak až po vstání ESCAPED (jen po CHASE) a UNNOTICED (BUG-13).
static func evaluate_attempt(caught: bool, settled: bool, any_chase_seen: bool,
		all_calm_after_chase: bool, time_since_turn: float, timeout: float) -> Outcome:
	if caught:
		return Outcome.CAUGHT
	if not settled:
		return Outcome.RUNNING
	if any_chase_seen:
		return Outcome.ESCAPED if all_calm_after_chase else Outcome.RUNNING
	if time_since_turn >= timeout:
		return Outcome.UNNOTICED
	return Outcome.RUNNING


## Viděl hráč souseda (kousnutí / proměnu)? Do `watch_radius` m, bez zdi mezi nimi
## a soused v záběru kamery (`in_view`).
static func watched(player_dist: float, wall_between: bool, in_view: bool, watch_radius: float) -> bool:
	return player_dist <= watch_radius and not wall_between and in_view


## Utíkal hráč předem? Během krmení a křečí (od kousnutí do začátku ztuhnutí) se vzdálil aspoň o `threshold` m.
static func fled_early(dist_at_bite: float, dist_at_collapse: float, threshold: float) -> bool:
	return dist_at_collapse - dist_at_bite >= threshold


## Proplížil se hráč kolem žeroucího kousače? Během krmení byl blíž než `distance` m
## (`tune_sneak_past_distance`, jen statistika) a kousače nevyrušil.
static func sneaked_past(min_dist: float, disturbed: bool, distance: float) -> bool:
	return min_dist < distance and not disturbed


## Souhrn dokončených pokusů pro F3. Pokus je Dictionary s klíči `outcome` (Outcome),
## `saw_bite`, `watched_turn`, `fled_early`, `disturbed`, `sneaked` (bool). Chybějící klíč = false.
static func summarize(attempts: Array) -> Dictionary:
	var s := {"total": 0, "caught": 0, "escaped": 0, "unnoticed": 0,
		"saw_bite": 0, "watched_turn": 0, "fled_early": 0, "disturbed": 0, "sneaked": 0}
	for a: Dictionary in attempts:
		s["total"] += 1
		match int(a.get("outcome", Outcome.RUNNING)):
			Outcome.CAUGHT:
				s["caught"] += 1
			Outcome.ESCAPED:
				s["escaped"] += 1
			Outcome.UNNOTICED:
				s["unnoticed"] += 1
		for flag: String in ["saw_bite", "watched_turn", "fled_early", "disturbed", "sneaked"]:
			if a.get(flag, false):
				s[flag] += 1
	return s
