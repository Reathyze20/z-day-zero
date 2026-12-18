extends RefCounted
## Čistá logika hledání v okruhu kolem hluku (docs/design/zivost_z_knih.md, bod 3). Jen `static func`,
## náhoda se dodává zvenku (deterministické testy). Nezávisí na poloze hráče (pravidlo 20).


## Poloměr okruhu (pravidlo 7): `base × shrink^repeats × min(1, ref / noise_radius)`, nejméně `min_r`.
static func radius(base: float, noise_radius: float, ref: float, repeats: int, shrink: float, min_r: float) -> float:
	var loud := minf(1.0, ref / noise_radius) if noise_radius > 0.0 else 1.0
	return maxf(min_r, base * pow(shrink, float(repeats)) * loud)


## Bod rovnoměrně v disku kolem `center` (pravidlo 6): `u1`, `u2` z 0..1 dodá volající.
static func pick(center: Vector3, r: float, u1: float, u2: float) -> Vector3:
	var d := r * sqrt(clampf(u1, 0.0, 1.0))
	var a := u2 * TAU
	return center + Vector3(cos(a) * d, 0.0, sin(a) * d)


## Nejdál od předchozího hluku, aby se počítal jako opakování (pravidlo 7), m.
const REPEAT_DIST: float = 4.0
## Nejvíc pamatovaných hluků.
const HISTORY_MAX: int = 8


## Zapíše slyšený hluk do historie (nejstarší první), nejvýš HISTORY_MAX.
static func remember(history: Array[Dictionary], pos: Vector3, now: float) -> void:
	history.append({"pos": pos, "t": now})
	while history.size() > HISTORY_MAX:
		history.pop_front()


## Opakování (pravidlo 7): kolik hluků v řetězu za sebou je do `window` s a do REPEAT_DIST m od následujícího
## (počítá se od nového hluku `pos` v čase `now` zpět).
static func repeats(history: Array[Dictionary], pos: Vector3, now: float, window: float) -> int:
	var count := 0
	var cur_pos := pos
	var cur_t := now
	for i in range(history.size() - 1, -1, -1):
		var h: Dictionary = history[i]
		var hp: Vector3 = h["pos"]
		if cur_t - float(h["t"]) > window or Vector2(cur_pos.x - hp.x, cur_pos.z - hp.z).length() > REPEAT_DIST:
			break
		count += 1
		cur_pos = hp
		cur_t = float(h["t"])
	return count


## Největší celková odchylka bodu zastavení od skutečného hluku (pravidlo 6), m.
const MAX_TOTAL_DEVIATION: float = 4.0


## Okruh oříznutý tak, aby odchylka sluchu + okruh nepřesáhly MAX_TOTAL_DEVIATION (pravidlo 6).
static func fit_radius(r: float, noise_pos: Vector3, perceived: Vector3) -> float:
	var dev := Vector2(perceived.x - noise_pos.x, perceived.z - noise_pos.z).length()
	return clampf(MAX_TOTAL_DEVIATION - dev, 0.0, r)
