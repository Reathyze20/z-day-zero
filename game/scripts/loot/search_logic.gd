extends RefCounted
## Hledání v kontejneru (0.0.6, pravidla 11–12). Postup se při přerušení drží (žádný skrytý práh).


## Doba hledání (s) druhu s násobkem `mult`.
static func duration(base_time: float, mult: float) -> float:
	return base_time * mult


## Hluk hledání (m) druhu s násobkem `noise_mult`.
static func noise_radius(base_noise: float, noise_mult: float) -> float:
	return base_noise * noise_mult


## Krok hledání. `active` = hráč drží E v dosahu a stojí. Vrací {progress (0–1), done, started}:
## `started` = tento krok poprvé posunul postup nad 0 (hluk na začátku, pravidlo 12), `done` = dokončeno.
static func step(progress: float, delta: float, active: bool, total_time: float) -> Dictionary:
	if not active or progress >= 1.0:
		return {"progress": progress, "done": false, "started": false}
	var now := minf(progress + delta / maxf(total_time, 0.001), 1.0)
	return {"progress": now, "done": now >= 1.0, "started": progress <= 0.0 and now > 0.0}


## Je pohyb dost velký na pozastavení hledání (rychlost vodorovně v m/s)?
static func moving(speed: float, threshold: float = 0.4) -> bool:
	return speed > threshold


## Index nejbližšího bodu do `radius` (m), −1 = žádný. Vodorovně.
static func nearest(origin: Vector3, points: Array[Vector3], radius: float) -> int:
	var best := -1
	var best_d := radius
	for i in points.size():
		var d := Vector2(points[i].x - origin.x, points[i].z - origin.z).length()
		if d <= best_d:
			best_d = d
			best = i
	return best


## Patří držené E hledání kontejneru? Přednost mají dveře v dosahu a natočení (Interiéry, pravidlo 32)
## a bližší volný předmět (sebrání), hledání nesmí běžet, když je hráč zablokovaný.
static func e_searches(holding: bool, blocked: bool, item_nearer: bool, door_in_use: bool) -> bool:
	return holding and not blocked and not item_nearer and not door_in_use
