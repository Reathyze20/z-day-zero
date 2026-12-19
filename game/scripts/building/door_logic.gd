extends RefCounted
## Čistá logika dveří (Tělo a útěk 32–40, Interiéry 15–23): stav, časová osa otevření, zabouchnutí,
## tichého zavření a páčení, blokování zabouchnutí zombií a výběr dveří (nebo okna) k bouchání.
## Uzel `Door` jen drží stav, volá tyhle funkce a hraje tělo dveří a hluk.

## BROKEN (0.0.7 Domov, pravidlo 5): povolené dveře, průchozí, už nejdou zavřít.
enum State { OPEN, CLOSED, LOCKED, BROKEN }

## Rozdělaná akce hráče u dveří.
enum Action { NONE, OPENING, SLAMMING, QUIET, PRYING }

## Výsledek kroku akce (`step`): nic, dveře se otevřely, zabouchly, zavřely potichu, praskly.
enum Result { NONE, OPENED, SLAMMED, QUIET_CLOSED, PRIED }

## Druh dveří pro počáteční stav (Interiéry 16).
enum Kind { ENTRY, INNER, FLAT }

## Pravidlo 27 interiérů: zombie dosáhne na okno, jehož spodní hrana je nejvýš 1,5 m nad jejíma nohama.
const ZOMBIE_REACH: float = 1.5


## Výchozí ladění dveří (hodnoty ze specifikací; uzel `Door` je přepíše svými `tune_*`).
static func default_tune() -> Dictionary:
	return {
		"reach": 1.5, "angle": 60.0, "open_time": 0.3, "slam_time": 0.25, "slam_noise": 10.0,
		"block_radius": 0.8, "quiet_close": 0, "quiet_hold": 0.4, "quiet_time": 1.0, "quiet_noise": 2.0,
		"pry_time": 4.0, "pry_noise": 15.0, "pry_break_noise": 22.0, "pry_rattle_noise": 3.0,
	}


## Pravidlo 32: hráč je do `reach` od dveří (plocha) a dívá se na ně do ±`angle_deg`.
static func can_use(actor_pos: Vector3, facing_yaw: float, door_pos: Vector3, reach: float,
		angle_deg: float) -> bool:
	var to := Vector3(door_pos.x - actor_pos.x, 0.0, door_pos.z - actor_pos.z)
	var dist := to.length()
	if dist > reach:
		return false
	if dist < 0.05:
		return true
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	return forward.angle_to(to) <= deg_to_rad(angle_deg) + 0.0001


## Stisk E u dveří ve stavu `state`: jakou akci spustí (pravidla 33, 34, 19).
static func press_action(state: State) -> Action:
	match state:
		State.CLOSED:
			return Action.OPENING
		State.OPEN:
			return Action.SLAMMING
		State.LOCKED:
			return Action.PRYING
	return Action.NONE


## Nová akce. `pry_progress` = uložený postup páčení (pravidlo 20).
static func start(action: Action, pry_progress: float = 0.0) -> Dictionary:
	return {"action": action, "t": 0.0, "released": false, "progress": pry_progress, "done": false}


## Jeden krok akce `act` o `delta` s E drženým (`held`). Vrací nový stav akce a navíc `result`
## (`Result`), `noise` (poloměr jednorázového hluku, 0 = žádný) a `ticks` (celé sekundy páčení
## v tomto kroku, každá = hluk páčení). Nemění `act`.
static func step(act: Dictionary, delta: float, held: bool, tune: Dictionary) -> Dictionary:
	var out := act.duplicate()
	out["result"] = Result.NONE
	out["noise"] = 0.0
	out["ticks"] = 0
	if bool(act["done"]):
		return out
	if not held:
		out["released"] = true
	var t := float(act["t"]) + delta
	out["t"] = t
	match int(act["action"]):
		Action.OPENING:
			if t >= float(tune["open_time"]):
				out["result"] = Result.OPENED
				out["done"] = true
		Action.SLAMMING:
			# Pravidlo 40 (P2): E držené přes `quiet_hold` = tiché zavření; puštění dřív dokončí zabouchnutí.
			var waiting := int(tune["quiet_close"]) != 0 and not bool(out["released"])
			if waiting and t >= float(tune["quiet_hold"]):
				out["action"] = Action.QUIET
				return _step_quiet(out, t, tune)
			if t >= float(tune["slam_time"]) and not waiting:
				out["result"] = Result.SLAMMED
				out["noise"] = float(tune["slam_noise"])
				out["done"] = true
		Action.QUIET:
			return _step_quiet(out, t, tune)
		Action.PRYING:
			if not held:
				# Pravidlo 20: puštění páčení přeruší, postup zůstává.
				out["done"] = true
				return out
			var p := pry_step(float(act["progress"]), delta, float(tune["pry_time"]))
			out["progress"] = p["progress"]
			out["ticks"] = p["ticks"]
			if bool(p["broke"]):
				out["result"] = Result.PRIED
				out["noise"] = float(tune["pry_break_noise"])
				out["done"] = true
	return out


static func _step_quiet(out: Dictionary, t: float, tune: Dictionary) -> Dictionary:
	if t >= float(tune["quiet_time"]):
		out["result"] = Result.QUIET_CLOSED
		out["noise"] = float(tune["quiet_noise"])
		out["done"] = true
	return out


## Postup páčení (pravidla 19, 21): `ticks` = počet celých sekund, které krok překročil (hluk každou
## 1 s), prasknutí v okamžiku dosažení `pry_time` hluk sekundy nahradí.
static func pry_step(progress: float, delta: float, pry_time: float) -> Dictionary:
	var next := minf(progress + delta, pry_time)
	var broke := next >= pry_time - 0.00001
	var ticks := int(floor(next + 0.00001)) - int(floor(progress + 0.00001))
	if broke and is_equal_approx(next, floor(next + 0.00001)):
		ticks -= 1
	return {"progress": next, "ticks": maxi(ticks, 0), "broke": broke}


## Výchylka křídla při páčení (pravidlo 22): 0 až 8° podle postupu.
static func pry_tilt_deg(progress: float, pry_time: float) -> float:
	return 8.0 * clampf(progress / maxf(pry_time, 0.001), 0.0, 1.0)


## Pravidlo 35: je tělo zombie ve dveřním otvoru nebo do `radius` od něj? Otvor je úsečka
## `a`–`b` (ve výšce podlahy), měří se plošně.
static func slam_blocked(a: Vector3, b: Vector3, bodies: Array[Vector3], radius: float) -> bool:
	for p in bodies:
		if segment_distance(a, b, p) <= radius:
			return true
	return false


## Plošná vzdálenost bodu `p` od úsečky `a`–`b`.
static func segment_distance(a: Vector3, b: Vector3, p: Vector3) -> float:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var p2 := Vector2(p.x, p.z)
	var ab := b2 - a2
	var len2 := ab.length_squared()
	var t := 0.0 if len2 < 0.000001 else clampf((p2 - a2).dot(ab) / len2, 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)


## Pravidla 37 a 26: zombie, jejíž cesta k cíli `target` končí v `path_end` (cíl nedosažitelný),
## bouchá do dveří nebo okna, které leží do `reach` od konce cesty a mají cíl na druhé straně.
## `barriers` = pole {"pos": Vector3 střed otvoru, "normal": Vector3 vodorovná normála}. Vrací
## index nejbližší takové překážky, nebo −1.
static func bang_barrier(path_end: Vector3, target: Vector3, barriers: Array, reach: float) -> int:
	var best := -1
	var best_d := INF
	for i in barriers.size():
		var b: Dictionary = barriers[i]
		var pos: Vector3 = b["pos"]
		var n: Vector3 = b["normal"]
		var d := Vector2(pos.x - path_end.x, pos.z - path_end.z).length()
		if d > reach or d >= best_d:
			continue
		var side_end := (path_end - pos).dot(n)
		var side_target := (target - pos).dot(n)
		if side_end * side_target >= 0.0:
			continue
		best = i
		best_d = d
	return best


## Pravidla 37 a 26: cíl `target` je nedosažitelný. Kterou zavřenou překážkou by k němu cesta vedla:
## nejmenší délka cesty k místu před ní (`reach_len[i]`, INF = nedojde) plus vzdušně dál k cíli. Okno
## (`"window": true`) jen, když zombie cíl vidí (`sees`). `barriers` = [{pos, normal, window}]. −1 = žádná.
static func detour_barrier(target: Vector3, barriers: Array, reach_len: Array, sees: bool) -> int:
	var best := -1
	var best_cost := INF
	for i in barriers.size():
		var b: Dictionary = barriers[i]
		if bool(b.get("window", false)) and not sees:
			continue
		var reach := float(reach_len[i])
		if not is_finite(reach):
			continue
		var pos: Vector3 = b["pos"]
		var cost := reach + Vector2(target.x - pos.x, target.z - pos.z).length()
		if cost < best_cost:
			best_cost = cost
			best = i
	return best


## Pravidlo 27 interiérů: dosáhne zombie s nohama ve výšce `feet_y` na okno se spodní hranou `sill_y`?
static func window_reachable(sill_y: float, feet_y: float) -> bool:
	return sill_y - feet_y <= ZOMBIE_REACH + 0.0001


## Bod, odkud zombie bouchá: před otvorem `pos` na straně `from` (o `offset` po normále).
static func bang_spot(pos: Vector3, normal: Vector3, from: Vector3, offset: float) -> Vector3:
	var side := 1.0 if (from - pos).dot(normal) >= 0.0 else -1.0
	var spot := pos + normal * side * offset
	return Vector3(spot.x, from.y, spot.z)
