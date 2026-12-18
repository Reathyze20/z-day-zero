extends RefCounted
## Průchod evakuace v karanténním zátarasu (0.0.10, start_a_finale.md pravidla 25 a 29): mezera v zátarasu,
## spouštěcí plocha v ní a kandidáti po trase od domova. Čisté funkce nad daty plánu výřezu.

const CityPlan := preload("res://scripts/city/city_plan.gd")
const SeedReport := preload("res://scripts/city/seed_report.gd")

## Šířka mezery v zátarasu (m). Konstanta, ne `tune_*`: hráč i zombie jí projdou bez zaseknutí.
const GAP_WIDTH: float = 3.0
## Kus zátarasu kratší než tohle se nepostaví (nesmyslný sloupek u kraje ulice).
const MIN_PART: float = 0.3
## Hloubka spouštěcí plochy za osou zátarasu (m); za ní už je neviditelná hranice výřezu.
const TRIGGER_DEPTH: float = 2.0


## Zátaras rozdělený mezerou `gap` uprostřed na dva kusy (kratší než `MIN_PART` vypadnou).
static func cut_gap(box: Dictionary, gap: float) -> Array:
	var out: Array = []
	var d: Vector2 = box["dir"]
	var c: Vector2 = box["pos"]
	var half: float = float(box["length"]) * 0.5
	var g: float = minf(gap, float(box["length"])) * 0.5
	for side: float in [-1.0, 1.0]:
		if half - g < MIN_PART:
			continue
		var a: Vector2 = c + d * side * g
		var b: Vector2 = c + d * side * half
		var part: Dictionary = box.duplicate()
		part.merge({"pos": (a + b) * 0.5, "length": half - g}, true)
		out.append(part)
	return out


## Popis průchodu ze zátarasu: střed `pos`, směr podél `along`, dovnitř výřezu `inward`, šířka `gap`.
static func from_box(box: Dictionary, slice: Rect2, gap: float) -> Dictionary:
	var along: Vector2 = box["dir"]
	var n := Vector2(-along.y, along.x)
	var pos: Vector2 = box["pos"]
	if n.dot(slice.get_center() - pos) < 0.0:
		n = -n
	return {"pos": pos, "along": along, "inward": n, "gap": minf(gap, float(box["length"])),
		"thickness": float(box["thickness"])}


## Pravidlo 29: spouštěcí plocha je mezera sama, hráč musí vejít mezi kusy zátarasu (za jeho osu).
static func in_trigger(gate: Dictionary, p: Vector2) -> bool:
	var rel: Vector2 = p - (gate["pos"] as Vector2)
	var depth: float = -rel.dot(gate["inward"])
	return absf(rel.dot(gate["along"])) <= float(gate["gap"]) * 0.5 and depth >= 0.0 and depth <= TRIGGER_DEPTH


## Kandidáti průchodu (pravidlo 25): zátarasy z `plan["boxes"]` s trasou od dveří domova (`dist` po ulicích).
## `index` = pořadí kvádru v `plan["boxes"]`. Bez domova nebo trasy kandidát není.
static func candidates(plan: Dictionary, astar: AStarGrid2D, grid: Dictionary) -> Array:
	var out: Array = []
	if not plan.has("home"):
		return out
	var home: Vector2 = plan["home"]
	var slice: Rect2 = plan["slice"]
	var boxes: Array = plan["boxes"]
	for i in boxes.size():
		var box: Dictionary = boxes[i]
		if box["kind"] != &"barricade":
			continue
		var gate := from_box(box, slice, GAP_WIDTH)
		var stand: Vector2 = gate["pos"] + (gate["inward"] as Vector2) * 2.0
		var route := SeedReport.find_route(astar, grid, home, stand)
		if route.is_empty():
			continue
		out.append({"id": i, "dist": SeedReport.path_length(route), "gate": gate})
	return out
