extends RefCounted
## Zóny výřezu (0.0.4b, docs/design/mesto.md, pravidla 28, 29 a sekce 6): mřížka `ZONE_GRID` ×
## `ZONE_GRID`, id `z_<sloupec>_<řádek>` (sloupec roste na východ, řádek na jih). Rozhraní pro
## šíření (0.0.9a): `zones()`, `zone_of()`, `neighbors()`. Stav zóny město nedrží.

const CityMetrics := preload("res://scripts/city/city_metrics.gd")
const CityData := preload("res://scripts/city/city_data.gd")


static func zone_id(col: int, row: int) -> StringName:
	return StringName("z_%d_%d" % [col, row])


## Zóna bodu výřezu; bod na hranici patří zóně s nižším indexem, bod mimo výřez = &"".
static func zone_of(slice: Rect2, pos: Vector2, grid: int = CityMetrics.ZONE_GRID) -> StringName:
	var eps := 1e-6
	if pos.x < slice.position.x - eps or pos.y < slice.position.y - eps \
			or pos.x > slice.end.x + eps or pos.y > slice.end.y + eps:
		return &""
	var col := _cell(pos.x - slice.position.x, slice.size.x / grid, grid)
	var row := _cell(pos.y - slice.position.y, slice.size.y / grid, grid)
	return zone_id(col, row)


static func _cell(offset: float, size: float, grid: int) -> int:
	return clampi(ceili(offset / size - 1e-9) - 1, 0, grid - 1)


## Sousední zóny se sdílenou hranou (4-sousednost), seřazené podle id.
static func neighbors(id: StringName, grid: int = CityMetrics.ZONE_GRID) -> Array[StringName]:
	var out: Array[StringName] = []
	var parts := String(id).split("_")
	if parts.size() != 3 or parts[0] != "z" or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return out
	var col := parts[1].to_int()
	var row := parts[2].to_int()
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0)]:
		var c := col + d.x
		var r := row + d.y
		if c >= 0 and r >= 0 and c < grid and r < grid:
			out.append(zone_id(c, r))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Zóny výřezu ve formátu ze sekce 6 (pořadí podle id). `building_ids` = indexy budov v souboru
## města, `dwellings` = součet bytů.
static func zones(slice: Rect2, city: Dictionary, building_ids: PackedInt32Array,
		grid: int = CityMetrics.ZONE_GRID) -> Array[Dictionary]:
	var size := slice.size / grid
	var by_zone: Dictionary = {}
	var buildings: Array = city.get("buildings", [])
	for i in building_ids:
		var z := zone_of(slice, CityData.centroid(CityData.ring_of(buildings[i])), grid)
		if z != &"":
			(by_zone.get_or_add(z, []) as Array).append(i)
	var out: Array[Dictionary] = []
	for col in grid:
		for row in grid:
			var id := zone_id(col, row)
			var p0 := slice.position + size * Vector2(col, row)
			var p1 := p0 + size
			var ids: Array = by_zone.get(id, [])
			var dwellings := 0
			for i: int in ids:
				dwellings += int((buildings[i] as Dictionary).get("flats", 0))
			out.append({
				"id": id,
				"polygon": [[p0.x, p0.y], [p1.x, p0.y], [p1.x, p1.y], [p0.x, p1.y]],
				"center": [(p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5],
				"neighbors": neighbors(id, grid),
				"dwellings": dwellings,
				"building_ids": ids,
			})
	return out
