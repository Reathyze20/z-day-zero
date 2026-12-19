extends RefCounted
## Měření šíření pro F3, záznam pokusů a boty (sireni.md pravidlo 58): nejmenší vzdálenost hlavy a nejbližšího
## člena fronty od hráče a průměrný počet rezidentů v kruhu 50 m podle stavu zóny hráče. Čistá data, bez scény.


static func new_stats() -> Dictionary:
	return {"head_min": INF, "member_min": INF, "sums": {}, "counts": {}}


## Jeden vzorek: v zóně hráče ve stavu `state` bylo v kruhu `residents` rezidentů.
static func add_circle(stats: Dictionary, state: int, residents: int) -> void:
	var sums: Dictionary = stats["sums"]
	var counts: Dictionary = stats["counts"]
	sums[state] = int(sums.get(state, 0)) + residents
	counts[state] = int(counts.get(state, 0)) + 1


## Průměry `{stav: rezidentů}`, jen stavy se vzorky.
static func averages(stats: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var counts: Dictionary = stats["counts"]
	for state: int in counts:
		out[state] = float(stats["sums"][state]) / float(counts[state])
	return out


## Vzdálenost hlavy a nejbližšího člena-uzlu od hráče (INF = žádný); drží minimum.
static func add_closest(stats: Dictionary, head_d: float, member_d: float) -> void:
	stats["head_min"] = minf(float(stats["head_min"]), head_d)
	stats["member_min"] = minf(float(stats["member_min"]), member_d)


## Kolik bodů leží v kruhu `radius` kolem `center` (včetně hranice).
static func count_in_circle(points: PackedVector2Array, center: Vector2, radius: float) -> int:
	var n: int = 0
	for p in points:
		if p.distance_squared_to(center) <= radius * radius:
			n += 1
	return n
