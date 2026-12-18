class_name MapLogic
extends RefCounted
## Čistá logika papírové mapy (0.0.10, start_a_finale.md D, pravidla 16–19).

## Přiloží výřez (svět, x/z; sever nahoře) do plochy `area` s okrajem `margin`, poměr stran zachová.
static func fit(slice: Rect2, area: Vector2, margin: float) -> Dictionary:
	var avail := Vector2(maxf(area.x - 2.0 * margin, 1.0), maxf(area.y - 2.0 * margin, 1.0))
	var s: float = minf(avail.x / maxf(slice.size.x, 0.001), avail.y / maxf(slice.size.y, 0.001))
	var used := slice.size * s
	var origin := (area - used) * 0.5 - slice.position * s
	return {"scale": s, "origin": origin}


static func to_screen(p: Vector2, f: Dictionary) -> Vector2:
	return p * float(f["scale"]) + (f["origin"] as Vector2)


## Značky mapy: domov od začátku (když existuje), ostatní místa až po svém hlášení (pravidlo 17).
## `announced` je kind -> {"label": String, "pos": Vector2}. Nikdy hráč, zóny ani zombie (pravidlo 18).
static func markers(has_home: bool, home: Vector2, announced: Dictionary) -> Array:
	var out: Array = []
	if has_home:
		out.append({"kind": "domov", "label": "Domov", "pos": home})
	for kind: String in announced:
		var m: Dictionary = announced[kind]
		out.append({"kind": kind, "label": String(m["label"]), "pos": m["pos"]})
	return out


## Smí se mapa otevřít? Chycený hráč mapu neotevře (pravidlo 19).
static func can_open(grabbed: bool) -> bool:
	return not grabbed
