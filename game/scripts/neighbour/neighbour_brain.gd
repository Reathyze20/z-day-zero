extends RefCounted
## Čistá logika souseda a pokusu (milník 0.0.3c): stavy proměny, spouštěč kousnutí,
## odpočty, třesení, vyhodnocení a souhrn pokusů. Bez scény, jen `static func`.
## Pravidla jsou v docs/design/promena_a_utek.md.

## DOWN = soused leží a kousač ho žere (0.0.3c po úpravě režiséra).
enum State { HEALTHY, BITTEN, DOWN, CONVULSING, COLLAPSED, TURNED }
## Výsledek pokusu; RUNNING = pokus ještě běží.
## KILLED (0.0.3d Obrana) = hráč zombii zabil; přidáno na konec, ať se nemění čísla starších.
## ESCAPED_GRAB, WOUNDED, DEAD: rvačka při chycení (docs/design/rvacka_pri_chyceni.md, pravidlo 27),
## přidané na konec, čísla stávajících se nemění.
## STAYED (0.0.10): hráč sám ukončil běh z pauzy („Zůstal ve městě“), není to smrt ani chycení.
## EVACUATED (0.0.10): hráč vešel do průchodu evakuace ve stavu OPEN (start_a_finale.md 29), na konci.
enum Outcome { RUNNING, CAUGHT, ESCAPED, UNNOTICED, KILLED, ESCAPED_GRAB, WOUNDED, DEAD, STAYED, EVACUATED }

## Výsledek pokusu ukončeného z pauzy (start_a_finale.md pravidlo 32).
static func abandon_outcome() -> Outcome:
	return Outcome.STAYED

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
## je v záběru kamery (`on_screen`, BUG-7: kousnutí nikdy mimo obraz), nebo (b) od startu
## pokusu uplynulo `delay` s (pojistka, hráč u kousnutí být nemusí).
static func should_trigger_bite(player_dist: float, wall_between: bool, on_screen: bool,
		elapsed: float, radius: float, delay: float) -> bool:
	if elapsed >= delay:
		return true
	return player_dist <= radius and not wall_between and on_screen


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
## `killed` = hráč zombii zabil (obrana 0.0.3d).
## Přednost: CAUGHT (kdykoli), KILLED, pak až po vstání ESCAPED (jen po CHASE) a UNNOTICED (BUG-13).
static func evaluate_attempt(caught: bool, settled: bool, any_chase_seen: bool,
		all_calm_after_chase: bool, time_since_turn: float, timeout: float,
		killed: bool = false) -> Outcome:
	if caught:
		return Outcome.CAUGHT
	if killed:
		return Outcome.KILLED
	if not settled:
		return Outcome.RUNNING
	if any_chase_seen:
		return Outcome.ESCAPED if all_calm_after_chase else Outcome.RUNNING
	if time_since_turn >= timeout:
		return Outcome.UNNOTICED
	return Outcome.RUNNING


## Rvačka, pravidlo 27: horší ze dvou výsledků rvaček (DEAD > WOUNDED > ESCAPED_GRAB > ostatní).
static func worse_grapple(a: Outcome, b: Outcome) -> Outcome:
	return a if _grapple_rank(a) >= _grapple_rank(b) else b


## Rvačka, pravidlo 27: výsledek pokusu z výsledku podmínek (`evaluate_attempt`) a nejhoršího výsledku
## rvaček v pokusu. DEAD končí pokus hned, zranění ani vyproštění pokus neukončí, jen přebijí výsledek.
static func attempt_outcome(base: Outcome, grapple_worst: Outcome) -> Outcome:
	if grapple_worst == Outcome.DEAD:
		return Outcome.DEAD
	if base == Outcome.RUNNING:
		return Outcome.RUNNING
	return worse_grapple(base, grapple_worst)


static func _grapple_rank(o: Outcome) -> int:
	match o:
		Outcome.DEAD:
			return 3
		Outcome.WOUNDED:
			return 2
		Outcome.ESCAPED_GRAB:
			return 1
	return 0


## Ukončí chycení pokus jako CAUGHT? S `grab_ends_attempt` (aréna, obrana 12.5) vždy, i zombií z F5
## před kousnutím souseda (BUG-27). Bez něj (chycení z 0.0.3) jen zombie scénáře (kousač nebo
## zombie ze souseda) po začátku pokusu (`started` = kousnutí nebo proměna, 0.0.3c).
static func grab_counts(started: bool, by_scenario_zombie: bool, grab_ends_attempt: bool) -> bool:
	return grab_ends_attempt or (started and by_scenario_zombie)


## Vyhodnocovat pokus? Od kousnutí nebo proměny (`started`, 0.0.3c), nebo když už byl hráč chycen
## (BUG-27: chycení před kousnutím má skončit CAUGHT hned, ne až později jiným výsledkem).
static func should_evaluate(started: bool, caught: bool) -> bool:
	return started or caught


## Viděl hráč souseda (kousnutí / proměnu)? Do `watch_radius` m, bez zdi mezi nimi
## a soused v záběru kamery (`on_screen`).
static func watched(player_dist: float, wall_between: bool, on_screen: bool, watch_radius: float) -> bool:
	return player_dist <= watch_radius and not wall_between and on_screen


## Utíkal hráč předem? Během krmení a křečí (od kousnutí do začátku ztuhnutí) se vzdálil aspoň o `threshold` m.
static func fled_early(dist_at_bite: float, dist_at_collapse: float, threshold: float) -> bool:
	return dist_at_collapse - dist_at_bite >= threshold


## Proplížil se hráč kolem žeroucího kousače? Během krmení byl blíž než `distance` m
## (`tune_sneak_past_distance`, jen statistika) a kousače nevyrušil.
static func sneaked_past(min_dist: float, disturbed: bool, distance: float) -> bool:
	return min_dist < distance and not disturbed


## Souhrn dokončených pokusů pro F3. Pokus je Dictionary s klíči `outcome` (Outcome),
## `saw_bite`, `watched_turn`, `fled_early`, `disturbed`, `sneaked` (bool). Chybějící klíč = false.
## Obrana (0.0.3d, pravidlo 29): navíc `fought` (bool), `swings`, `hits`, `interrupted`, `broken` (int),
## `items` (Array id použitých předmětů), `max_hit_noise` (float).
## Rychlý reset (Shift+F4): `quick` (bool) = pokus začal rovnou proměněnou zombie, bez kousnutí
## a fází proměny; `quick` v souhrnu je jejich počet (ve výsledcích a boji jsou započtené).
static func summarize(attempts: Array) -> Dictionary:
	var s := {"total": 0, "quick": 0, "caught": 0, "escaped": 0, "unnoticed": 0, "killed": 0,
		"escaped_grab": 0, "wounded": 0, "dead": 0, "saw_bite": 0, "watched_turn": 0, "fled_early": 0, "disturbed": 0, "sneaked": 0,
		"fought": 0, "avoided": 0, "swings": 0, "hits": 0, "interrupted": 0, "broken": 0,
		"max_hit_noise": 0.0,
		"hit_and_run": 0, "fought_killed": 0, "fought_caught": 0, "items_used": 0}
	var items := {}
	for a: Dictionary in attempts:
		s["total"] += 1
		if a.get("quick", false):
			s["quick"] += 1
		var outcome := int(a.get("outcome", Outcome.RUNNING))
		var fought: bool = a.get("fought", false)
		match outcome:
			Outcome.CAUGHT:
				s["caught"] += 1
			Outcome.ESCAPED:
				s["escaped"] += 1
			Outcome.UNNOTICED:
				s["unnoticed"] += 1
			Outcome.KILLED:
				s["killed"] += 1
			Outcome.ESCAPED_GRAB:
				s["escaped_grab"] += 1
			Outcome.WOUNDED:
				s["wounded"] += 1
			Outcome.DEAD:
				s["dead"] += 1
		for flag: String in ["saw_bite", "watched_turn", "fled_early", "disturbed", "sneaked"]:
			if a.get(flag, false):
				s[flag] += 1
		s["swings"] += int(a.get("swings", 0))
		s["hits"] += int(a.get("hits", 0))
		s["interrupted"] += int(a.get("interrupted", 0))
		s["broken"] += int(a.get("broken", 0))
		s["max_hit_noise"] = maxf(s["max_hit_noise"], float(a.get("max_hit_noise", 0.0)))
		for id: Variant in a.get("items", []):
			items[id] = true
		if fought:
			s["fought"] += 1
			if outcome == Outcome.KILLED:
				s["fought_killed"] += 1
			elif outcome == Outcome.CAUGHT:
				s["fought_caught"] += 1
		elif outcome == Outcome.ESCAPED or outcome == Outcome.UNNOTICED:
			s["avoided"] += 1
		if outcome == Outcome.ESCAPED and int(a.get("hits", 0)) > 0:
			s["hit_and_run"] += 1
	s["items_used"] = items.size()
	return s


## Poměr zásahů k úderům (obrana kolo 2, pravidlo 73): „50 %“, bez úderů „-“.
static func hit_ratio_text(swings: int, hits: int) -> String:
	if swings <= 0:
		return "-"
	return "%d %%" % roundi(100.0 * float(hits) / float(swings))


## P2 0.0.3d: jednořádkový výsledek pokusu, který se zapíše do F2 poznámek (pravidlo 29).
## Úder a útěk = ESCAPED po aspoň jednom zásahu. „Přerušeno“ = zahájené údery, které chycení
## zrušilo před zásahem (BUG-22); v `údery` jsou započtené. Pokus po rychlém resetu (Shift+F4)
## má za číslem „(quick)“, ať se dá ze statistik proměny vyřadit.
static func machine_line(index: int, record: Dictionary) -> String:
	var result: Outcome = record.get("outcome", Outcome.RUNNING)
	var items: Array = record.get("items", [])
	var hits: int = record.get("hits", 0)
	return "[auto] pokus %d%s: %s za %.1f s | bojoval %s, údery %d, zásahy %d (%s), přerušeno %d, předměty %s, rozbito %d, max hluk %.1f m, úder a útěk %s, hledání %d, nalezen při hledání %d, stop %d, chycení ve stopě %d" % [
		index, " (quick)" if record.get("quick", false) else "", Outcome.keys()[result],
		float(record.get("time_to_outcome", 0.0)),
		"ano" if record.get("fought", false) else "ne", int(record.get("swings", 0)), hits,
		hit_ratio_text(int(record.get("swings", 0)), hits), int(record.get("interrupted", 0)),
		"+".join(PackedStringArray(items)) if not items.is_empty() else "-", int(record.get("broken", 0)),
		float(record.get("max_hit_noise", 0.0)), "ano" if result == Outcome.ESCAPED and hits > 0 else "ne",
		int(record.get("searches", 0)), int(record.get("found_in_search", 0)), int(record.get("tracks", 0)),
		int(record.get("caught_tracked", 0))] + zone_text(record) + body_text(record)


## Obrana kolo 2B (pravidlo 73): započte zásah zombie do záznamu pokusu `record`. `zone` podle
## `MeleeLogic.Zone` (0 nohy, 1 trup, 2 hlava), `knocked` = zásah srazil / podrazil, `was_down` = zombie
## před zásahem ležela, `limp` = její násobič kulhání po zásahu.
static func record_zone_hit(record: Dictionary, zone: int, knocked: bool, was_down: bool, limp: float) -> void:
	var zones: Array = record.get("zone_hits", [0, 0, 0])
	zones[clampi(zone, 0, 2)] = int(zones[clampi(zone, 0, 2)]) + 1
	record["zone_hits"] = zones
	if knocked:
		var key := "trips" if zone == 0 else "knockdowns"
		record[key] = int(record.get(key, 0)) + 1
	if was_down and zone == 2:
		record["finishers"] = int(record.get("finishers", 0)) + 1
	record["limp_min"] = minf(float(record.get("limp_min", 1.0)), limp)


## Obrana kolo 2B (pravidlo 73): konec strojového řádku. `zone_hits` = zásahy podle `MeleeLogic.Zone`
## (nohy, trup, hlava), `trips` podražení (nohy), `knockdowns` sražení (hlava), `finishers` zásahy hlavy
## ležící zombie, `limp_min` nejnižší násobič kulhání. Útěk po kulhání = ESCAPED s kulháním < 1.
static func zone_text(record: Dictionary) -> String:
	var zones: Array = record.get("zone_hits", [0, 0, 0])
	var limp := float(record.get("limp_min", 1.0))
	var escaped_limping: bool = int(record.get("outcome", Outcome.RUNNING)) == Outcome.ESCAPED and limp < 1.0
	return ", zóny H%d T%d N%d, podraž. %d, sraž. %d, dorazení %d, kulhá %s, útěk po kulhání %s" % [
		int(zones[2]), int(zones[1]), int(zones[0]), int(record.get("trips", 0)),
		int(record.get("knockdowns", 0)), int(record.get("finishers", 0)),
		("%.2f" % limp).replace(".", ","), "ano" if escaped_limping else "ne"]


## Tělo a útěk 0.0.3e (pravidlo 56): konec strojového řádku. `chase_time` = sekundy, kdy byla
## některá zombie scénáře v CHASE; `bursts` výpady, `bursts_missed` výpady, které skončily bez
## chycení (přestřelení); `vaults` přeskoky hráče, `climbs` přelezení zombie, `climb_falls` pády z nich.
static func body_text(record: Dictionary) -> String:
	return ", honička %.1f s, výpady %d, minuté %d, přeskoky %d, přelezení %d, pády %d" % [
		float(record.get("chase_time", 0.0)), int(record.get("bursts", 0)),
		int(record.get("bursts_missed", 0)), int(record.get("vaults", 0)), int(record.get("climbs", 0)),
		int(record.get("climb_falls", 0))]


## Rychlý reset do boje (Shift+F4): kde se objeví proměněná zombie. `distance` m od startu hráče
## `from` vodorovně směrem k domu souseda `toward`, nejdál na jeho místě; výška z `from`.
static func quick_spawn_point(from: Vector3, toward: Vector3, distance: float) -> Vector3:
	var flat := Vector2(toward.x - from.x, toward.z - from.z)
	var step := flat.limit_length(maxf(distance, 0.0))
	return Vector3(from.x + step.x, from.y, from.z + step.y)
