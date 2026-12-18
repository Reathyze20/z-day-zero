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


## Směr pohledu hráče na mapě (sever nahoře, y dolů) z yaw těla (při 0 hledí k -z). Pravidlo 18.
static func heading_world(facing_yaw: float) -> Vector2:
	return Vector2(-sin(facing_yaw), -cos(facing_yaw))


## Popisky ulic: jeden na jméno, uprostřed nejdelšího úseku. Ulice bez jména se nepopisují.
## Vrací [{"name": String, "pos": Vector2, "angle": float}] (angle = sklon úseku, čitelný zleva doprava).
static func street_labels(streets: Array) -> Array:
	var best: Dictionary = {}
	for s: Dictionary in streets:
		var nm := String(s.get("name", ""))
		if nm == "":
			continue
		var pts: PackedVector2Array = s["pts"]
		for i in range(pts.size() - 1):
			var seg_len := pts[i].distance_to(pts[i + 1])
			if not best.has(nm) or seg_len > float(best[nm]["seg_len"]):
				var a := (pts[i + 1] - pts[i]).angle()
				if absf(a) > PI * 0.5:
					a = wrapf(a + PI, -PI, PI)
				best[nm] = {"name": nm, "pos": (pts[i] + pts[i + 1]) * 0.5, "angle": a, "seg_len": seg_len}
	return best.values()
