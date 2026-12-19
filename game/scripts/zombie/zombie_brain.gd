extends RefCounted
## Čistá logika zombie (smysly, stavový automat, rychlosti, náhodné cíle). Bez scény,
## jen `static func`, ať jde testovat. Pravidla jsou v docs/design/infikovany.md.

## FEEDING (0.0.3c) = kousač žere souseda; je na konci, ať se nemění pořadí stavů 0.0.3/0.0.3b.
enum State { WANDER, INVESTIGATE, CHASE, SEARCH, ATTACK, FEEDING }

## Barvy stavů (kapsle zombie a debug): šedá, žlutá, červená, oranžová, tmavě červená, fialová.
const STATE_COLORS: Dictionary = {
	State.WANDER: Color(0.6, 0.6, 0.62),
	State.INVESTIGATE: Color(0.95, 0.85, 0.2),
	State.CHASE: Color(0.9, 0.12, 0.1),
	State.SEARCH: Color(0.95, 0.5, 0.1),
	State.ATTACK: Color(0.45, 0.02, 0.04),
	State.FEEDING: Color(0.55, 0.2, 0.5),
}

## Příčina vyrušení žeroucí zombie (`feeding_disturbed`, výsledek `next_state` „disturbed“).
## `Events.biter_disturbed` posílá příčinu o 1 menší (0 blízkost, 1 zrak, 2 hluk).
const DISTURB_NONE: int = 0
const DISTURB_PROXIMITY: int = 1
const DISTURB_SIGHT: int = 2
const DISTURB_NOISE: int = 3


## Omámení po chycení z 0.0.3 (`Zombie.POST_GRAB_DAZE_LEGACY`, s); musí být >= `min_post_grab_daze` pro výchozí hodnoty.
const POST_GRAB_DAZE_DEFAULT: float = 2.0


## Nejkratší omámení po uvolnění, aby plížící se hráč stihl odejít mimo blízký smysl
## a dosah útoku (+ rezerva `margin` m), než zombie zase uvidí.
static func min_post_grab_daze(sense_radius: float, attack_distance: float, margin: float, sneak_speed: float) -> float:
	return (sense_radius + attack_distance + margin) / sneak_speed


## Slyší zombie hluk? Vzdálenost je vodorovná (výška se ignoruje). Zeď mezi nimi zmenší poloměr.
static func can_hear(listener_pos: Vector3, noise_pos: Vector3, radius: float,
		hearing_factor: float, wall_between: bool, wall_muffle: float) -> bool:
	if radius <= 0.0:
		return false
	var effective := radius * hearing_factor
	if wall_between:
		effective *= wall_muffle
	var d := Vector2(noise_pos.x - listener_pos.x, noise_pos.z - listener_pos.z).length()
	return d <= effective


## Důvod přechodu stavu (Tělo a útěk, pravidlo 88) pro F3, záznam pokusů a nález „kmitání“.
## Přechody z `next_state` a vstupy zvenku (zásah, skript, reset, žraní). Živý svět (zivy_svet.md):
## IRRITATED = druhý podnět (pravidlo 13), PULLED = strhla ji běžící sousedka (pravidlo 18).
enum Reason { NONE, SAW, TOUCH, HEARD_STEP, HEARD_NOISE, LOST, ARRIVED, SEARCH_EXPIRED, GRAB, RELEASED,
	DISTURBED, HIT, SCRIPT, RESET, IRRITATED, PULLED }

const REASON_NAMES: PackedStringArray = ["", "viděla", "dotek", "krok", "hluk", "ztratila", "došla",
	"hledání vypršelo", "chycení", "pustila", "vyrušení", "zásah", "skript", "reset", "podráždění", "strhnutí"]


## Krátký český název důvodu (F3, záznam pokusů).
static func reason_name(reason: int) -> String:
	return REASON_NAMES[reason] if reason >= 0 and reason < REASON_NAMES.size() else "?"


## Čím byla zombie přilákána do INVESTIGATE (den_noc.md pravidlo 28, háček pro barikády 0.0.7).
enum Lure { NONE, NOISE, LIGHT }


static func lure_name(lure: int) -> String:
	return ["", "hluk", "světlo"][clampi(lure, 0, 2)]


## Zdroj hluku z pohledu posluchače (Tělo a útěk, pravidlo 87): svět (`source` = null), sama
## posluchačka, hráč, jiná zombie, nebo jiný uzel (dveře).
enum NoiseSource { WORLD, SELF, PLAYER, ZOMBIE, OTHER }


## Druh zdroje hluku podle uzlu `source` (skupiny `player` a `zombie`) pro posluchače `listener`.
static func noise_source_kind(source: Node, listener: Node) -> NoiseSource:
	if source == null:
		return NoiseSource.WORLD
	if source == listener:
		return NoiseSource.SELF
	if source.is_in_group("player"):
		return NoiseSource.PLAYER
	if source.is_in_group("zombie"):
		return NoiseSource.ZOMBIE
	return NoiseSource.OTHER


## Poloměr hluku, jak ho posluchačka bere (pravidlo 87): vlastní hluk 0 (neslyší), hluk jiné zombie
## × `zombie_factor`, ostatní beze změny.
static func heard_radius(radius: float, kind: NoiseSource, zombie_factor: float) -> float:
	match kind:
		NoiseSource.SELF:
			return 0.0
		NoiseSource.ZOMBIE:
			return radius * zombie_factor
	return radius


## Bere zombie ve stavu `state` hluk tohoto druhu jako slyšený (pravidlo 87)? Vlastní nikdy. Hluk jiné
## zombie v CHASE ne: honičku neudrží ani nepřesměruje, takže z něj CHASE nikdy nevznikne ani nepokračuje.
static func noise_counts(state: State, kind: NoiseSource) -> bool:
	if kind == NoiseSource.SELF:
		return false
	return not (kind == NoiseSource.ZOMBIE and state == State.CHASE)


## Pravidlo 82: krok hráče slyšený do `step_range` spustí CHASE. Krok = hluk se zdrojem hráč přímo
## u hráče (`at_source`; úder a rozbití jsou jinde), ne plížení. 0 = vypnuto.
static func step_starts_chase(kind: NoiseSource, at_source: bool, sneaking: bool, distance: float,
		step_range: float) -> bool:
	return kind == NoiseSource.PLAYER and at_source and not sneaking and step_range > 0.0 \
		and distance <= step_range


## Pravidlo 87: může hluk zombii vůbec ovlivnit? Nejdelší dosah bez zdi = poloměr × sluch × pásmo
## „tuší“ (`glance_factor`, 1 = pásmo se nevyhodnocuje, pod 1 dosah nezmenší). Kontroluje se dřív
## než paprsek zdi, ať se paprsek nepočítá pro hluk, který je stejně moc daleko.
static func noise_in_reach(listener_pos: Vector3, noise_pos: Vector3, radius: float, hearing_factor: float,
		glance_factor: float) -> bool:
	if radius <= 0.0:
		return false
	var reach := radius * hearing_factor * maxf(glance_factor, 1.0)
	return Vector2(noise_pos.x - listener_pos.x, noise_pos.z - listener_pos.z).length() <= reach


## Dosah vidění; plížení ho násobí `sneak_factor`.
static func sight_range(base: float, sneaking: bool, sneak_factor: float) -> float:
	return base * sneak_factor if sneaking else base


## Poloměr „blízkého smyslu“ (BUG-16, 0.0.3d): plížícího se hráče zombie zblízka cítí jen do
## `sneak_radius` (pod dosahem nože, aby šlo zaútočit zezadu), jinak do `base`. Plížení ho nikdy nezvětší.
static func close_sense_radius(base: float, sneaking: bool, sneak_radius: float) -> float:
	return minf(base, sneak_radius) if sneaking else base


## Výškový rozdíl, do kterého jsou dva body ve stejném patře (Interiéry, pravidlo 29).
const SAME_LEVEL_DY: float = 1.5


## Vodorovná vzdálenost pro dotek, chycení a dojití k cíli; v jiném patře (|dy| ≥ 1,5 m) nekonečno.
static func level_distance(a: Vector3, b: Vector3) -> float:
	if absf(a.y - b.y) >= SAME_LEVEL_DY:
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


## Dotek (Tělo a útěk, pravidlo 79): do `touch_range` cítí hráče bez paprsku, přes sloup i roh.
## Plížícího jen do menší z hodnot `touch_range` a `sneak_radius`. 0 = vypnuto.
static func touches(distance: float, sneaking: bool, touch_range: float, sneak_radius: float) -> bool:
	var r := close_sense_radius(touch_range, sneaking, sneak_radius)
	return r > 0.0 and distance <= r


## Vidí zombie cíl? Zeď mezi nimi vylučuje zrak vždy. „Blízký smysl“ (`sense_radius`) vidí
## bez ohledu na úhel. Jinak platí dosah a kužel kolem směru pohledu (yaw 0 = do -Z).
## Dosah (plížení, tma) se předává parametrem.
static func can_see(eye_pos: Vector3, facing_yaw: float, target_pos: Vector3, range_m: float,
		half_angle_rad: float, sense_radius: float, wall_between: bool) -> bool:
	if wall_between:
		return false
	var to := Vector2(target_pos.x - eye_pos.x, target_pos.z - eye_pos.z)
	var d := to.length()
	if d <= sense_radius:
		return true
	if d > range_m:
		return false
	var forward := Vector2(-sin(facing_yaw), -cos(facing_yaw))
	return absf(forward.angle_to(to)) <= half_angle_rad


## Časovač ztráty stopy: nuluje ho zrakový kontakt i slyšený hluk, roste jen v tichu a bez zraku.
static func update_lose_timer(lost: float, sees: bool, heard: bool, delta: float) -> float:
	if sees or heard:
		return 0.0
	return lost + delta


## Fáze opakovaného výpadu v CHASE (Tělo a útěk, pravidla 19–21).
enum Burst { READY, TELEGRAPH, BURST, COOLDOWN }


## Nejkratší ohlášení výpadu (s): aspoň jeden korekční cyklus hráče (pravidlo 95, princip 24).
const BURST_TELEGRAPH_MIN: float = 0.3


## Laditelná čísla výpadu pro `burst_step` (s, s, s, m, m). Ohlášení nikdy pod `BURST_TELEGRAPH_MIN`.
## `min_distance` (smysly, pravidlo 26): blíž výpad nezačne, zombie přejde do běžného chycení.
static func burst_tune(telegraph: float, duration: float, cooldown: float, trigger_distance: float,
		min_distance: float = 0.0) -> Dictionary:
	return {"telegraph": maxf(telegraph, BURST_TELEGRAPH_MIN), "duration": duration, "cooldown": cooldown,
		"trigger_distance": trigger_distance, "min_distance": min_distance}


## Výchozí stav výpadu: připravený (první výpad nečeká na cooldown). `t` = s ve fázi.
static func burst_initial() -> Dictionary:
	return {"phase": Burst.READY, "t": 0.0}


## Jeden krok výpadu. `chasing` = zombie je v CHASE, `sees` = vidí hráče, `distance` = m k hráči,
## `audible` = hráč ohlášení slyší (smysly, pravidlo 25). Vrací nový stav {phase, t} (v ohlášení navíc
## `d0` = vzdálenost na jeho začátku a `replay` = ohlášení se musí přehrát znovu), vstup nemění.
## Pravidla 25 a 26 jsou stejná jako `ViewLogic.burst_allowed` (test je porovnává; preload by byl cyklický).
static func burst_step(state: Dictionary, chasing: bool, sees: bool, distance: float, delta: float,
		tune: Dictionary, audible: bool = true) -> Dictionary:
	var phase: int = state["phase"]
	var t: float = float(state["t"]) + delta
	if not chasing:
		if phase == Burst.TELEGRAPH:
			return {"phase": Burst.READY, "t": 0.0}
		if phase == Burst.BURST:
			return {"phase": Burst.COOLDOWN, "t": 0.0}
	match phase:
		Burst.READY:
			if chasing and sees and distance <= float(tune["trigger_distance"]) \
					and distance >= float(tune.get("min_distance", 0.0)):
				return {"phase": Burst.TELEGRAPH, "t": 0.0, "d0": distance}
		Burst.TELEGRAPH:
			if t >= float(tune["telegraph"]):
				var d0: float = float(state.get("d0", distance))
				if audible and d0 >= float(tune.get("min_distance", 0.0)):
					return {"phase": Burst.BURST, "t": 0.0}
				# Ohlášení nebylo slyšet: přehraje se znovu a výpad se o jeho délku odloží (pravidlo 25).
				return {"phase": Burst.TELEGRAPH, "t": 0.0, "d0": d0, "replay": true}
		Burst.BURST:
			if t >= float(tune["duration"]):
				return {"phase": Burst.COOLDOWN, "t": 0.0}
		Burst.COOLDOWN:
			if t >= float(tune["cooldown"]):
				return {"phase": Burst.READY, "t": 0.0}
	var out := state.duplicate()
	out["phase"] = phase
	out["t"] = t
	out.erase("replay")
	return out


## Rychlost v CHASE podle fáze výpadu: jen BURST běží `burst_speed`, ohlášení běží rychlostí CHASE.
static func burst_speed(state: Dictionary, chase_speed: float, burst: float) -> float:
	return burst if int(state["phase"]) == Burst.BURST else chase_speed


## Dosah zraku žeroucí zombie (pravidlo 12): běžný dosah (po plížení) × `feed_factor`.
static func feeding_sight_range(base: float, sneaking: bool, sneak_factor: float, feed_factor: float) -> float:
	return sight_range(base, sneaking, sneak_factor) * feed_factor


## Poloměr hluku, jak ho slyší žeroucí zombie: násobí se ještě `feed_factor`. Výsledek
## se předává do `can_hear` místo `radius` (zeď tlumí jako vždy).
static func feeding_hear_radius(radius: float, hearing_factor: float, feed_factor: float) -> float:
	return radius * hearing_factor * feed_factor


## Čím byla žeroucí zombie vyrušena (pravidlo 13)? Priorita blízkost > zrak > hluk.
## Blízkost platí bez ohledu na zeď i plížení (hráč je blíž než `disturb_distance`),
## `sees` je zrak už po `notice_time`, `heard` hluk se zmenšeným poloměrem.
static func feeding_disturbed(player_dist: float, disturb_distance: float, sees: bool, heard: bool) -> int:
	if player_dist < disturb_distance:
		return DISTURB_PROXIMITY
	if sees:
		return DISTURB_SIGHT
	if heard:
		return DISTURB_NOISE
	return DISTURB_NONE


## Pořadí rychlostí: wander < investigate < chůze hráče < chase < burst < sprint hráče.
static func speeds_are_ordered(wander: float, investigate: float, player_walk: float,
		chase: float, burst: float, player_sprint: float) -> bool:
	return wander < investigate and investigate < player_walk and player_walk < chase \
		and chase < burst and burst < player_sprint


## Výpad před chycením (BUG-17, 0.0.3d). Zombie v `CHASE` do `attack_distance` nechytí hned,
## ale `windup` s se napřahuje (dál běží za hráčem). Na konci chytí, jen když je hráč pořád do
## `attack_distance + reach_bonus` (a vidí ho, jinak `distance` = INF). Zapotácení nebo odchod
## z `CHASE` výpad zruší. `windup` 0 = chycení hned jako v 0.0.3.
## Vrací {lunge_left, grab, cancelled}.
static func lunge_step(lunge_left: float, in_chase: bool, distance: float, attack_distance: float,
		reach_bonus: float, windup: float, staggered: bool, delta: float) -> Dictionary:
	var result := {"lunge_left": 0.0, "grab": false, "cancelled": false}
	if staggered or not in_chase:
		result["cancelled"] = lunge_left > 0.0
		return result
	if lunge_left > 0.0:
		var left := lunge_left - delta
		if left > 0.0:
			result["lunge_left"] = left
		elif distance <= attack_distance + reach_bonus:
			result["grab"] = true
		else:
			result["cancelled"] = true
		return result
	if distance <= attack_distance:
		if windup <= 0.0:
			result["grab"] = true
		else:
			result["lunge_left"] = windup
	return result


## Domov (úzké místo): zombie v otvoru (drží token dveří, nebo leze oknem) je neohrabaná, nevrhne se výpadem.
## Dosah chycení (vzdálenost, na kterou výpad začne) je pak nejvýš `opening_reach`; venku platí `attack_distance`.
static func grab_reach(in_opening: bool, attack_distance: float, opening_reach: float) -> float:
	return minf(attack_distance, opening_reach) if in_opening else attack_distance


## Přídavek dosahu na konci výpadu: v otvoru žádný (tělo se nevrhne), venku `reach_bonus`.
static func grab_bonus(in_opening: bool, reach_bonus: float) -> float:
	return 0.0 if in_opening else reach_bonus


## Pustí zombie chyceného hráče? Obrana 12.5: `hold` (arénový scénář) drží až do resetu,
## jinak pustí po vypršení `GRAB_DURATION_LEGACY` (0.0.3, pravidlo 99); rvačka (0.0.3e+) drží přes `hold`.
static func grab_released(time_left: float, hold: bool) -> bool:
	return not hold and time_left <= 0.0


## Čistý stavový automat (pravidla 3-13). Vstupy (Dictionary): sees_target, heard_noise,
## notice_progress, notice_time, lost_time, lose_sight_time, search_time_left, arrived,
## distance_to_target, attack_distance, attack_time_left, grab_hold (volitelný, obrana 12.5);
## pro FEEDING navíc feed_player_distance (nejbližší hráč bez ohledu na zeď) a feed_disturb_distance.
## Výstup: {"state": State, "emit_caught": bool, "disturbed": int} (emit_caught = právě začal
## ATTACK, disturbed = příčina vyrušení z FEEDING, jinak DISTURB_NONE).
static func next_state(state: State, inputs: Dictionary) -> Dictionary:
	var result := {"state": state, "emit_caught": false, "disturbed": DISTURB_NONE, "reason": Reason.NONE}
	if state == State.ATTACK:
		if grab_released(float(inputs["attack_time_left"]), bool(inputs.get("grab_hold", false))):
			result["state"] = State.SEARCH
			result["reason"] = Reason.RELEASED
		return result
	var noticed: bool = inputs["sees_target"] and float(inputs["notice_progress"]) >= float(inputs["notice_time"])
	var saw_reason := Reason.TOUCH if inputs.get("touched", false) else Reason.SAW
	if state == State.FEEDING:
		# Žere, dokud ho nic nevyruší; odchod po proměně souseda řídí scéna (pravidlo 14).
		var cause := feeding_disturbed(float(inputs.get("feed_player_distance", INF)),
			float(inputs.get("feed_disturb_distance", 0.0)), noticed, inputs["heard_noise"])
		result["disturbed"] = cause
		if cause == DISTURB_PROXIMITY or cause == DISTURB_SIGHT:
			result["state"] = State.CHASE
		elif cause == DISTURB_NOISE:
			result["state"] = State.INVESTIGATE
		if cause != DISTURB_NONE:
			result["reason"] = Reason.DISTURBED
		return result
	if state == State.CHASE:
		if float(inputs["distance_to_target"]) <= float(inputs["attack_distance"]):
			result["state"] = State.ATTACK
			result["emit_caught"] = true
			result["reason"] = Reason.GRAB
		elif float(inputs["lost_time"]) > float(inputs["lose_sight_time"]):
			result["state"] = State.SEARCH
			result["reason"] = Reason.LOST
		return result
	if noticed:
		result["state"] = State.CHASE
		result["reason"] = saw_reason
		return result
	if inputs.get("heard_step", false):
		# Krok hráče zblízka (pravidlo 82) i přes hysterezi SEARCH ↔ INVESTIGATE.
		result["state"] = State.CHASE
		result["reason"] = Reason.HEARD_STEP
		return result
	if inputs["heard_noise"]:
		result["state"] = State.INVESTIGATE
		if state != State.INVESTIGATE:
			result["reason"] = Reason.HEARD_NOISE
		return result
	if state == State.INVESTIGATE and inputs["arrived"]:
		result["state"] = State.SEARCH
		result["reason"] = Reason.ARRIVED
	elif state == State.SEARCH and float(inputs["search_time_left"]) <= 0.0:
		result["state"] = State.WANDER
		result["reason"] = Reason.SEARCH_EXPIRED
	return result


## Pozice hluku, jak ji zombie vnímá: náhodná odchylka roste s vodorovnou vzdáleností
## (`error_per_m` m na metr). Zblízka je cíl přesný. Výška zůstává ze zdroje.
static func noisy_target(noise_pos: Vector3, listener_pos: Vector3, error_per_m: float,
		rng: RandomNumberGenerator) -> Vector3:
	var d := Vector2(noise_pos.x - listener_pos.x, noise_pos.z - listener_pos.z).length()
	var max_error := d * error_per_m
	if max_error <= 0.0:
		return noise_pos
	var angle := rng.randf() * TAU
	var length := max_error * sqrt(rng.randf())
	return noise_pos + Vector3(cos(angle), 0.0, sin(angle)) * length


## Kam se zombie dívá po ztrátě stopy: bod `extrapolate` m za `last_known` ve směru útěku.
static func search_target(last_known: Vector3, last_dir: Vector3, extrapolate: float) -> Vector3:
	var flat := Vector3(last_dir.x, 0.0, last_dir.z)
	if flat.length_squared() < 0.0001:
		return last_known
	return last_known + flat.normalized() * extrapolate


## Náhodný bod uvnitř kruhu o `radius` kolem `home` (rovnoměrně, vodorovně).
static func pick_wander_target(home: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	var angle := rng.randf() * TAU
	var length := radius * sqrt(rng.randf())
	return home + Vector3(cos(angle), 0.0, sin(angle)) * length


## Index nejbližšího z viditelných hráčů (co-op), -1 když není žádný.
static func closest_visible(zombie_pos: Vector3, player_positions: Array[Vector3], visible: Array) -> int:
	var best := -1
	var best_d := INF
	for i in player_positions.size():
		if not visible[i]:
			continue
		var d := Vector2(player_positions[i].x - zombie_pos.x, player_positions[i].z - zombie_pos.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


## Kolizní vrstva a maska zombie (x, y): ve skriptovaném režimu kousače (0.0.3c) žádné, aby ho
## hráč ani nic jiného nezastavilo (cestu vede navigace kolem zdí, BUG-14); jinak `layer_on`, `mask_on`.
static func scripted_collision(scripted: bool, layer_on: int, mask_on: int) -> Vector2i:
	return Vector2i(0, 0) if scripted else Vector2i(layer_on, mask_on)
