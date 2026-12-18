extends RefCounted
## Smysly hráče (docs/design/smysly.md, 0.0.4a): cena ohlédnutí, zorné pole (co se kreslí), slyšitelnost
## zdrojů a ochrana výpadu zombie za zády. Bez scény, jen `static func`, ať jde testovat.
## „Výhled“ (`view_*`) je to, co vidí hráč; periferie zombie (`peripheral_*`) je jiná věc.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Proč je postava vidět, nebo proč ne (F3 duchové, záznam pokusů). Pořadí: vidět první, skrytá za nimi.
enum Reason { SEEN_CENTER, SEEN_PERIPHERAL, SEEN_TOUCH, ANGLE, RANGE, WALL, TMA }

const REASON_NAMES: PackedStringArray = ["střed", "periferie", "dotek", "ÚHEL", "DOSAH", "ZEĎ", "TMA"]

## Co hráč slyší: nic, čistě, nebo přes akustickou zeď (ztlumené).
enum Hearing { NONE, CLEAR, MUFFLED }

## Výška očí hráče pro paprsek zorného pole (m).
const EYE_HEIGHT: float = 1.0


static func reason_name(reason: int) -> String:
	return REASON_NAMES[reason] if reason >= 0 and reason < REASON_NAMES.size() else "?"


static func is_seen(reason: int) -> bool:
	return reason <= Reason.SEEN_TOUCH


## Násobič rychlosti podle toho, kam se hráč dívá vůči směru pohybu (pravidlo 3): do `free_deg` odklonu
## zadarmo, od `free_deg` do 180° klesá lineárně na `back_factor`. Stání a pohyb bez kláves netrestá.
## Platí pro všechny režimy pohybu (pravidlo 4).
static func look_slow_factor(direction: Vector3, view_yaw: float, free_deg: float, back_factor: float) -> float:
	if direction.length_squared() <= 0.001:
		return 1.0
	var move_yaw := atan2(-direction.x, -direction.z)
	var off := rad_to_deg(absf(angle_difference(view_yaw, move_yaw)))
	if off <= free_deg or free_deg >= 180.0:
		return 1.0
	var t := clampf((off - free_deg) / (180.0 - free_deg), 0.0, 1.0)
	return lerpf(1.0, back_factor, t)


## Otočí `current` ke `target` nejvýš o `turn_speed_deg` °/s (pravidlo 2); začne hned v prvním snímku.
static func step_view_yaw(current: float, target: float, turn_speed_deg: float, delta: float) -> float:
	var diff := angle_difference(current, target)
	var max_step := deg_to_rad(maxf(turn_speed_deg, 0.0)) * delta
	if absf(diff) <= max_step:
		return wrapf(current + diff, -PI, PI)
	return wrapf(current + signf(diff) * max_step, -PI, PI)


## Čísla zorného pole (stupně a metry) pro `view_zone`.
static func view_params(half_angle_deg: float, peripheral_angle_deg: float, view_range: float,
		peripheral_range: float, sense_radius: float) -> Dictionary:
	return {"half": half_angle_deg, "peripheral": peripheral_angle_deg, "range": view_range,
		"peripheral_range": peripheral_range, "sense": sense_radius}


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## Kde v zorném poli postava leží, bez zdi (pravidla 7–9, 11): `ZombieBrain.can_see` dvakrát (střed,
## periferie) plus blízký dotek. Vrací SEEN_* nebo ANGLE / RANGE (důvod skrytí).
static func view_zone(eye: Vector3, view_yaw: float, target: Vector3, params: Dictionary) -> Reason:
	var d := _flat(eye, target)
	if d <= float(params["sense"]):
		return Reason.SEEN_TOUCH
	if Brain.can_see(eye, view_yaw, target, float(params["range"]), deg_to_rad(float(params["half"])), 0.0, false):
		return Reason.SEEN_CENTER
	if Brain.can_see(eye, view_yaw, target, float(params["peripheral_range"]),
			deg_to_rad(float(params["peripheral"])), 0.0, false):
		return Reason.SEEN_PERIPHERAL
	if d > float(params["range"]):
		return Reason.RANGE
	return Reason.ANGLE


## Den / noc (den_noc.md pravidlo 31): postava, kterou noční zkrácení dosahu skrylo (ve dne by byla vidět), má důvod
## TMA místo DOSAH. `zone_dark` je zóna s nočním dosahem, `zone_day` tatáž s denním.
static func night_zone(zone_dark: int, zone_day: int) -> Reason:
	if not is_seen(zone_dark) and is_seen(zone_day):
		return Reason.TMA
	return zone_dark as Reason


## Zda postava prošla úhlem a dosahem a má smysl pouštět paprsek zdi (pravidlo 15).
static func needs_wall_ray(zone: int) -> bool:
	return is_seen(zone)


## Konečný důvod po paprsku zdi (pravidlo 10): zeď skryje i postavu ve středu kužele.
static func view_reason(zone: int, wall_between: bool) -> Reason:
	if wall_between and is_seen(zone):
		return Reason.WALL
	return zone as Reason


static func sees_character(eye: Vector3, view_yaw: float, target: Vector3, wall_between: bool,
		params: Dictionary) -> bool:
	return is_seen(view_reason(view_zone(eye, view_yaw, target, params), wall_between))


## Stav viditelnosti jedné postavy: `shown` (kreslí se), `hidden_t` (s nepřetržité neviditelnosti),
## `alpha` (1 = plně vidět, 0 = skrytá, pro `transparency = 1 - alpha`).
static func visibility_initial() -> Dictionary:
	return {"shown": false, "hidden_t": 0.0, "alpha": 0.0}


## Krok viditelnosti (pravidla 13, 14): vstup do pole okamžitý, opuštění až po `hold` s, plynulý přechod
## průhlednosti za `fade` s (0 = okamžitě). `forced` = výjimky pravidla 12 (útok, rvačka, zásah).
static func visibility_step(state: Dictionary, sees: bool, forced: bool, delta: float, fade: float,
		hold: float) -> Dictionary:
	var shown: bool = state["shown"]
	var hidden_t: float = float(state["hidden_t"])
	if sees or forced:
		shown = true
		hidden_t = 0.0
	else:
		hidden_t += delta
		if hidden_t >= hold:
			shown = false
	var alpha: float = float(state["alpha"])
	var goal := 1.0 if shown else 0.0
	if fade <= 0.0:
		alpha = goal
	else:
		alpha = move_toward(alpha, goal, delta / fade)
	return {"shown": shown, "hidden_t": hidden_t, "alpha": alpha}


## Dosah slyšení kroku zombie podle stavu (pravidlo 20). `p` z `hear_params`. ATTACK nese dosah CHASE,
## žeroucí zombie jako bloudící.
static func hear_range(state: int, p: Dictionary) -> float:
	match state:
		Brain.State.CHASE, Brain.State.ATTACK:
			return float(p["chase"])
		Brain.State.INVESTIGATE, Brain.State.SEARCH:
			return float(p["investigate"])
	return float(p["wander"])


static func hear_params(wander: float, investigate: float, chase: float, burst: float, noise_factor: float) -> Dictionary:
	return {"wander": wander, "investigate": investigate, "chase": chase, "burst": burst,
		"noise_factor": noise_factor}


## Priorita zdroje (nižší číslo = důležitější, pravidlo 20): 1 řev výpadu a zachrčení, 2 krok v CHASE,
## 3 hluk události, 4 krok v INVESTIGATE / SEARCH, 5 krok ve WANDER.
static func step_priority(state: int) -> int:
	match state:
		Brain.State.CHASE, Brain.State.ATTACK:
			return 2
		Brain.State.INVESTIGATE, Brain.State.SEARCH:
			return 4
	return 5


## Slyší hráč zdroj (pravidla 18, 19, 21)? Za akustickou zdí se dosah zkrátí o `wall_factor`; `guaranteed`
## (u CHASE polovina dosahu) slyšitelný zůstane vždy, zeď ho jen ztlumí.
static func hearing(distance: float, range_m: float, behind_wall: bool, wall_factor: float,
		guaranteed: float = 0.0) -> Hearing:
	var reach := range_m * (wall_factor if behind_wall else 1.0)
	if distance > reach and distance > guaranteed:
		return Hearing.NONE
	return Hearing.MUFFLED if behind_wall else Hearing.CLEAR


static func audible(distance: float, range_m: float, behind_wall: bool, wall_factor: float,
		guaranteed: float = 0.0) -> bool:
	return hearing(distance, range_m, behind_wall, wall_factor, guaranteed) != Hearing.NONE


## Smí výpad začít (pravidla 25, 26)? Jen po dokončeném ohlášení, které hráč slyšel, a ne blíž než
## `min_distance` (měřeno na začátku ohlášení).
static func burst_allowed(telegraph_done: bool, is_audible: bool, distance: float, min_distance: float) -> bool:
	return telegraph_done and is_audible and distance >= min_distance


## Body výseče (vodorovně, x a z ve světě) kolem `yaw` o poloviční úhel `half_deg` a poloměru `radius`,
## od středu po oblouk, pro kreslení zorného pole ve F3. Úhel 180° a víc dá celý kruh.
static func sector_points(origin: Vector3, yaw: float, half_deg: float, radius: float, steps: int = 16) -> PackedVector3Array:
	var pts := PackedVector3Array()
	pts.append(origin)
	var half := minf(deg_to_rad(half_deg), PI)
	for i in steps + 1:
		var a := yaw - half + (2.0 * half) * float(i) / float(steps)
		pts.append(origin + Vector3(-sin(a), 0.0, -cos(a)) * radius)
	return pts


## Výsledky `voice_to_steal`: volné místo v poolu, zahodit nový zvuk, vzít hlas navíc (jen priorita 1).
const VOICE_FREE: int = -2
const VOICE_DROP: int = -1
const VOICE_EXTRA: int = -3


## Kam s novým zvukem (pravidlo 20, limit hlasů)? `active` = [{priority, distance}] právě hrajících.
## Vrací `VOICE_FREE`, index hlasu k přebití, `VOICE_DROP`, nebo `VOICE_EXTRA` (priorita 1 se nikdy nevypne
## ani nezahodí, proto smí překročit limit). Přebít jde nejhorší hlas (vyšší číslo priority, pak dál);
## stejně důležitý jen když je nový blíž. Hlas s prioritou 1 se nepřebíjí.
static func voice_to_steal(active: Array, priority: int, distance: float, max_voices: int) -> int:
	if active.size() < max_voices:
		return VOICE_FREE
	var worst := -1
	for i in active.size():
		var a: Dictionary = active[i]
		if int(a["priority"]) <= 1:
			continue
		if worst < 0:
			worst = i
			continue
		var w: Dictionary = active[worst]
		if int(a["priority"]) > int(w["priority"]) or (int(a["priority"]) == int(w["priority"])
				and float(a["distance"]) > float(w["distance"])):
			worst = i
	if worst < 0:
		return VOICE_EXTRA if priority <= 1 else VOICE_DROP
	var w2: Dictionary = active[worst]
	if priority <= 1 or priority < int(w2["priority"]) or (priority == int(w2["priority"])
			and distance < float(w2["distance"])):
		return worst
	return VOICE_DROP
