extends RefCounted
## Napětí z vnímajících zombií (docs/design/zivost_z_knih.md, bod 4). Čistá logika, nic z toho nejde
## hráči ukázat ani pustit (kamera, UI, zvuk). Nemění zombie ani režiséra šíření: jen měří.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Váha stavu: kolik napětí zombie přidá zblízka (CHASE plná, hledání a zvědavost menší).
const STATE_WEIGHT_CHASE: float = 1.0
const STATE_WEIGHT_SEARCH: float = 0.7
const STATE_WEIGHT_INVESTIGATE: float = 0.5
## Zeď mezi zombií a hráčem váhu sníží na tento podíl.
const WALL_FACTOR: float = 0.5


## Váha jedné zombie 0–1: stav × lineárně klesající s vzdáleností do `range_m`, za zdí polovina.
## Jen INVESTIGATE, SEARCH, CHASE; bloudící, útočící a žeroucí nevnímají.
static func aware_weight(state: int, dist: float, range_m: float, behind_wall: bool) -> float:
	var base := 0.0
	match state:
		Brain.State.CHASE:
			base = STATE_WEIGHT_CHASE
		Brain.State.SEARCH:
			base = STATE_WEIGHT_SEARCH
		Brain.State.INVESTIGATE:
			base = STATE_WEIGHT_INVESTIGATE
		_:
			return 0.0
	if range_m <= 0.0 or dist >= range_m:
		return 0.0
	var w := base * (1.0 - maxf(dist, 0.0) / range_m)
	return w * WALL_FACTOR if behind_wall else w


## Cíl napětí 0–1: součet `max_count` nejvyšších vah (ne lavina), oříznutý na 1.
static func target(weights: Array[float], max_count: int) -> float:
	var sorted := weights.duplicate()
	sorted.sort()
	var sum := 0.0
	for i in mini(max_count, sorted.size()):
		sum += float(sorted[sorted.size() - 1 - i])
	return clampf(sum, 0.0, 1.0)


## Vyhlazení: k cíli `target` jde lineárně, nahoru za `attack` s (0→1), dolů za `release` s.
static func tension_step(t: float, target_value: float, dt: float, attack: float, release: float) -> float:
	if target_value > t:
		var up := 1.0 if attack <= 0.0 else dt / attack
		return minf(t + up, target_value)
	var down := 1.0 if release <= 0.0 else dt / release
	return maxf(t - down, target_value)
