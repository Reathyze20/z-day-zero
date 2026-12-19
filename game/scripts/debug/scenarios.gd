extends RefCounted
## Scénáře pro hraní (F6, jen debug build): skok rovnou do situace, kterou chce režisér
## zkoušet, bez čekání na celý pokus. Tady jsou čistá data a výběr, scénu ovládá
## `scenes/debug/scenario_menu.gd`. Souřadnice jsou z arény 0.0.3 (soused stojí na [-9, -9]).

const NeighbourBrain := preload("res://scripts/neighbour/neighbour_brain.gd")

## Jak scénář nastaví souseda: zdravý (běžný pokus), kousač hned vyběhne, nebo skok do fáze.
enum Mode { HEALTHY, BITER_NOW, PHASE }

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
	# Pozorování chůze a reakcí: k zombie ze souseda přibude `crowd` bloudících zombie
	# ([X, Z, typ], domov každé je místo, kde začíná). Kousač zůstává spát, proměna se nehraje.
	{"id": "pozorovani", "name": "Pozorování: 7 zombie bloudí arénou (stavbaři a základní)",
		"player": Vector3(8.0, 0.1, 12.0),
		"mode": Mode.PHASE, "phase": NeighbourBrain.State.TURNED, "time_left": 0.0,
		"crowd": [
			[10.0, -10.0, "stavbar"], [-10.0, -12.0, "zakladni"], [12.0, 0.0, "stavbar"],
			[0.0, 1.0, "zakladni"], [-9.0, 5.5, "stavbar"], [5.0, -8.0, "zakladni"],
		]},
]

## Model podle typu zombie pro zombie vytvořené kódem (v aréně má model nastavený scéna).
const TYPE_MODELS: Dictionary = {
	&"zakladni": "res://assets/models/zombie_zakladni.glb",
	&"stavbar": "res://assets/models/stavbar_zombie.glb",
}


## Cesta k modelu typu zombie; neznámý typ dostane model základní zombie.
static func model_for_type(type_id: StringName) -> String:
	return TYPE_MODELS.get(type_id, TYPE_MODELS[&"zakladni"])


## Index scénáře podle id, nebo -1.
static func index_for_id(id: String) -> int:
	for i in LIST.size():
		if String(LIST[i]["id"]) == id:
			return i
	return -1


## Scénář ze spouštěcích argumentů (`-- --scenario=<id>`), nebo -1.
static func index_from_args(args: PackedStringArray) -> int:
	for arg in args:
		if arg.begins_with("--scenario="):
			return index_for_id(arg.trim_prefix("--scenario="))
	return -1


## Číslice 1–9 (i na numerické klávesnici) → index scénáře, jinak -1.
static func index_for_key(keycode: int) -> int:
	var index := -1
	if keycode >= KEY_1 and keycode <= KEY_9:
		index = keycode - KEY_1
	elif keycode >= KEY_KP_1 and keycode <= KEY_KP_9:
		index = keycode - KEY_KP_1
	return index if index < LIST.size() else -1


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
