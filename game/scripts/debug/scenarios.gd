extends RefCounted
## Scénáře pro hraní (F6, jen debug build): skok rovnou do situace, kterou chce režisér
## zkoušet, bez čekání na celý pokus. Tady jsou čistá data a výběr, scénu ovládá
## `scenes/debug/scenario_menu.gd`. Souřadnice jsou z arény 0.0.3 (soused stojí na [-9, -9]).

const NeighbourBrain := preload("res://scripts/neighbour/neighbour_brain.gd")
const Course := preload("res://scripts/level/movement_course.gd")

## Hřiště pohybu bez zombií (Tělo a útěk, pravidlo 76), vlastní scéna.
const MOVEMENT_SCENE := "res://scenes/level/movement_playground.tscn"
## Procedurální město (0.0.4b), vlastní scéna; start hráče si určí seed.
const CITY_SCENE := "res://scenes/level/city.tscn"
## Město se šířením nákazy (pilot: 0.0.4b + 0.0.9a, od 0.0.12 hlavní scéna s novým seedem), vlastní scéna; F6 tam má scénáře šíření.
const CITY_SPREAD_SCENE := "res://scenes/level/city_spread.tscn"
## Byt v noci, proud spadne za minutu (0.0.9b): závěs, agregát, náraz ve tmě; vlastní scéna.
const PROUD_SCENE := "res://scenes/building/proud_byt.tscn"
## Živý roh (0.0.11, docs/design/zivy_svet.md): roh budovy a hlouček 6 zombií na pád o zeď; vlastní scéna.
const LIVE_CORNER_SCENE := "res://scenes/level/zivy_roh.tscn"

## Jak scénář nastaví souseda: zdravý (běžný pokus), kousač hned vyběhne, nebo skok do fáze.
## SCENE = přepnutí na jinou scénu (`scene`), soused a pokus se tam nepoužívají.
enum Mode { HEALTHY, BITER_NOW, PHASE, SCENE }

## id, název v menu, start hráče, režim souseda, fáze (jen PHASE) a kolik z ní zbývá (s).
const LIST: Array = [
	{"id": "start", "name": "Od začátku (běžný pokus)", "player": Vector3(8.0, 0.1, 12.0),
		"mode": Mode.HEALTHY},
	{"id": "kousac", "name": "Kousač právě vybíhá, soused je na dohled", "player": Vector3(2.0, 0.1, -12.0),
		"mode": Mode.BITER_NOW},
	{"id": "promena", "name": "Soused se promění za 3 s, stojíš 8 m od něj", "player": Vector3(-1.0, 0.1, -12.0),
		"mode": Mode.PHASE, "phase": NeighbourBrain.State.COLLAPSED, "time_left": 3.0},
	{"id": "honicka", "name": "Zombie vstává 7 m od tebe a jde po tobě", "player": Vector3(-3.0, 0.1, -13.0),
		"mode": Mode.PHASE, "phase": NeighbourBrain.State.TURNED, "time_left": 0.0},
	{"id": "prochazeni", "name": "Zombie bloudí arénou, ty jsi na startu", "player": Vector3(8.0, 0.1, 12.0),
		"mode": Mode.PHASE, "phase": NeighbourBrain.State.TURNED, "time_left": 0.0},
	{"id": "pohyb", "name": "Hřiště pohybu: sloupy, auta, plot, slalom, rovinka (bez zombií)",
		"player": Course.START, "mode": Mode.SCENE, "scene": MOVEMENT_SCENE},
	{"id": "mesto", "name": "Město: výřez Dobříše podle seedu (F9 jiný seed)",
		"player": Vector3.ZERO, "mode": Mode.SCENE, "scene": CITY_SCENE},
	{"id": "mesto_sireni", "name": "Pilot: město se šířením nákazy (nový seed, F3 zóny, F6 scénáře šíření)",
		"player": Vector3.ZERO, "mode": Mode.SCENE, "scene": CITY_SPREAD_SCENE},
	# Den / noc (0.0.8, pravidlo 8): aréna skočí do noci (časy fází jsou v `DayClock`).
	{"id": "noc", "name": "Noc v aréně: tma, výhled ×0,6 (zombie bloudí, F3 ukáže TMA)", "player": Vector3(8.0, 0.1, 12.0),
		"mode": Mode.PHASE, "phase": NeighbourBrain.State.TURNED, "time_left": 0.0, "daytime": DayClock.Phase.NIGHT},
	# Proud padá (0.0.9b): byt, noc, výpadek za 60 s, závěs + agregát + náraz ve tmě (klávesa 0 = desátý scénář).
	{"id": "proud", "name": "Proud padá za 60 s: byt v noci, závěs, agregát, náraz ve tmě", "player": Vector3.ZERO,
		"mode": Mode.SCENE, "scene": PROUD_SCENE},
	# Živý svět, tělo (0.0.11): hlouček zombií rozhonit a vést kolem rohu (klávesa - = jedenáctý scénář).
	{"id": "zivy_roh", "name": "Živý roh: hlouček 6 zombií, veď je kolem rohu budovy", "player": Vector3.ZERO,
		"mode": Mode.SCENE, "scene": LIVE_CORNER_SCENE},
]


## Číslice 1–9 (i na numerické klávesnici) → index scénáře, 0 = desátý, - = jedenáctý; jinak -1.
static func index_for_key(keycode: int) -> int:
	var index := -1
	if keycode >= KEY_1 and keycode <= KEY_9:
		index = keycode - KEY_1
	elif keycode >= KEY_KP_1 and keycode <= KEY_KP_9:
		index = keycode - KEY_KP_1
	elif keycode == KEY_0 or keycode == KEY_KP_0:
		index = 9
	elif keycode == KEY_MINUS or keycode == KEY_KP_SUBTRACT:
		index = 10
	return index if index < LIST.size() else -1


## Klávesa scénáře `index` v menu („1“ až „9“, „0“, „-“).
static func key_label(index: int) -> String:
	return "-" if index == 10 else str((index + 1) % 10)


## Dá se na místě stát? Uvnitř arény (±`half` minus `margin`) a dál než `margin` od každého
## kvádru `walls` ve formátu arény ([střed X, střed Z, šířka X, hloubka Z, výška]).
static func is_walkable(pos: Vector3, walls: Array, half: float, margin: float) -> bool:
	if absf(pos.x) > half - margin or absf(pos.z) > half - margin:
		return false
	for w: Array in walls:
		if absf(pos.x - float(w[0])) < float(w[2]) * 0.5 + margin \
				and absf(pos.z - float(w[1])) < float(w[3]) * 0.5 + margin:
			return false
	return true
