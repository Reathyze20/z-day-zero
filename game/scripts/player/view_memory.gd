extends RefCounted
## Poslední známá poloha zmizelé postavy (docs/design/smysly.md, pravidla 31–35): čistá logika obrysu
## z kuliček (vzorkování z kapsle, pořadí mizení, průhlednost v čase). Bez scény, ať jde testovat.


## `count` bodů na povrchu kapsle (výška `height`, poloměr `radius`, nohy v y = 0) v lokálních souřadnicích,
## deterministicky ze `seed`. Rozdělení podle plochy: válec a dvě polokoule.
static func sample_points(seed_value: int, count: int, height: float, radius: float) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedVector3Array()
	var cyl_h := maxf(height - 2.0 * radius, 0.0)
	var area_cyl := TAU * radius * cyl_h
	var area_caps := 4.0 * PI * radius * radius
	var p_cyl := area_cyl / maxf(area_cyl + area_caps, 0.0001)
	for i in count:
		var a := rng.randf() * TAU
		if rng.randf() < p_cyl:
			out.append(Vector3(cos(a) * radius, radius + rng.randf() * cyl_h, sin(a) * radius))
		else:
			# Rovnoměrně na kouli: z ∈ [-1, 1]; spodní polovina patří spodní polokouli.
			var z := rng.randf_range(-1.0, 1.0)
			var s := sqrt(maxf(1.0 - z * z, 0.0))
			var y := (radius + cyl_h + z * radius) if z >= 0.0 else (radius + z * radius)
			out.append(Vector3(cos(a) * s * radius, y, sin(a) * s * radius))
	return out


## Náhodné pořadí mizení: `order[i]` = pořadí, ve kterém zmizí kulička `i` (permutace 0..count-1), ze `seed`.
static func fade_order(seed_value: int, count: int) -> PackedInt32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7919
	var order := PackedInt32Array()
	order.resize(count)
	for i in count:
		order[i] = i
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	return order


## Průhlednost kuličky s pořadím mizení `rank` z `count` v čase `t` (s od zmizení postavy) při celkové
## době `total`. Kulička s pořadím `r` zmizí v čase `total·(r+1)/count`, `soft` s předtím (nejvýš od času 0) začne slábnout.
static func dot_alpha(rank: int, count: int, t: float, total: float, soft: float) -> float:
	if total <= 0.0 or count <= 0:
		return 0.0
	var vanish := total * float(rank + 1) / float(count)
	if soft <= 0.0:
		return 1.0 if t < vanish else 0.0
	# Na začátku svítí všechny: slábnutí nikdy nezačne dřív než v čase 0.
	return clampf((vanish - t) / minf(soft, vanish), 0.0, 1.0)


## Kolik kuliček je ještě aspoň trochu vidět.
static func alive_count(count: int, t: float, total: float, soft: float) -> int:
	var n := 0
	for r in count:
		if dot_alpha(r, count, t, total, soft) > 0.0:
			n += 1
	return n


## Obrys už odezněl (nebo je vypnutý, `total` ≤ 0).
static func is_expired(t: float, total: float) -> bool:
	return total <= 0.0 or t >= total
