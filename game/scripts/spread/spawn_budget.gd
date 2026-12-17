class_name SpawnBudget
extends RefCounted
## Rozpočet a pravidla vzniku zombie (0.0.9a, sireni.md pravidla 18–24, 26). Čistá logika.

## Druh uzlu pro pořadí vracení do čísel (pravidlo 21): fronta má přednost, pak lovící, pak rezidenti.
enum Kind { FRONT, HUNTING, RESIDENT }


## Může nová zombie vzniknout v bodě? Nikdy v domově, blíž než `tune_spawn_min_dist`, v zorném poli
## (výseč kamery) ani v aktivním okruhu na místě, kam hráč přímo vidí (pravidlo 22).
## `view_dir` je směr pohledu kamery v rovině (x, z), `has_line_of_sight` předá raycast ze scény.
static func is_valid_spawn(point: Vector3, player_pos: Vector3, view_dir: Vector3, fov_deg: float,
		has_line_of_sight: bool, in_home: bool, params: Dictionary) -> bool:
	if in_home:
		return false
	var to := Vector2(point.x - player_pos.x, point.z - player_pos.z)
	var dist: float = to.length()
	if dist < float(params["tune_spawn_min_dist"]):
		return false
	if in_view(to, Vector2(view_dir.x, view_dir.z), fov_deg):
		return false
	if has_line_of_sight and dist <= float(params["tune_active_radius"]):
		return false
	return true


## Leží směr `to` ve výseči pohledu o úhlu `fov_deg`?
static func in_view(to: Vector2, view_dir: Vector2, fov_deg: float) -> bool:
	if to.length_squared() < 0.0001 or view_dir.length_squared() < 0.0001:
		return true
	return rad_to_deg(absf(view_dir.angle_to(to))) <= fov_deg * 0.5


## Počet uzlů zóny: cílový počet × podíl plochy v aktivní oblasti, zaokrouhleno (pravidlo 20).
static func zone_quota(target: int, area_share_active: float) -> int:
	return int(roundf(float(target) * clampf(area_share_active, 0.0, 1.0)))


## Sníží kvóty zón, aby součet nepřekročil `max_active` (pravidlo 21): bere vždy ze zóny s největší
## kvótou, při shodě z pozdější. Vstup `{zone: počet}`, výstup nová kopie.
static func fit_quotas(quotas: Dictionary, max_active: int) -> Dictionary:
	var result: Dictionary = quotas.duplicate()
	var total: int = 0
	for k: Variant in result:
		total += int(result[k])
	while total > max_active:
		var worst: Variant = null
		for k: Variant in result:
			if worst == null or int(result[k]) >= int(result[worst]):
				worst = k
		if worst == null or int(result[worst]) <= 0:
			break
		result[worst] = int(result[worst]) - 1
		total -= 1
	return result


## Smí vzniknout další uzel? Rozpočet se nikdy nepřekročí.
static func can_spawn(active: int, max_active: int) -> bool:
	return active < max_active


## Vrátí se uzel do čísel (pravidlo 24)? Dál než poloměr + hystereze, hráč ho nevidí a nehoní ani neověřuje hluk.
static func should_despawn(dist: float, visible: bool, hunting: bool, params: Dictionary) -> bool:
	return dist > float(params["tune_active_radius"]) + float(params["tune_active_hysteresis"]) \
		and not visible and not hunting


## Když je rozpočet plný, který uzel se vrátí do čísel: nejvzdálenější rezident, kterého hráč nevidí.
## `nodes` = `[{kind, dist, visible}]`. Vrátí index, nebo -1 (fronta a lovící se nevracejí).
static func eviction_index(nodes: Array) -> int:
	var best: int = -1
	var best_d: float = -1.0
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if int(n["kind"]) != Kind.RESIDENT or bool(n["visible"]):
			continue
		if float(n["dist"]) > best_d:
			best_d = float(n["dist"])
			best = i
	return best


## Je nová zombie pomalá (pravidlo 26)? `roll` je rovnoměrné číslo 0–1.
static func is_slow(roll: float, params: Dictionary) -> bool:
	return roll < float(params.get("tune_slow_share", 0.2))
