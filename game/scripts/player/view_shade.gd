extends RefCounted
## Ztmavení mimo zorné pole (docs/design/smysly.md, pravidla 28–30): čistá geometrie plochy kolem hráče.
## Tři prstence po `steps` úsecích: vnitřní na hranici pohledu (čirý), vnější o `soft` dál (plná alfa)
## a daleký (plná alfa). Alfa vrcholu je 0 až 1, skutečná síla ztmavení je v materiálu
## (`tune_view_shade_alpha`). Bez scény, ať jde testovat.

## Šířka vyhlazení úhlových hran kuželů (°, na každou stranu).
const EDGE_SOFT_DEG: float = 3.0


## Poloměr hranice pohledu (m) pro úhel `phi_deg` od `view_yaw` (0–180, znaménko se ignoruje):
## větší z dosahu středu, dosahu periferie a doteku; hrany kuželů jsou vyhlazené (smoothstep).
static func boundary_radius(phi_deg: float, params: Dictionary) -> float:
	var phi := absf(phi_deg)
	var center := float(params["range"]) * (1.0 - _smooth(float(params["half"]), phi))
	var periph := float(params["peripheral_range"]) * (1.0 - _smooth(float(params["peripheral"]), phi))
	return maxf(float(params["sense"]), maxf(center, periph))


static func _smooth(edge_deg: float, phi: float) -> float:
	return smoothstep(edge_deg - EDGE_SOFT_DEG, edge_deg + EDGE_SOFT_DEG, phi)


## Vrcholy, barvy (jen alfa) a indexy plochy kolem počátku (hráče) pro `view_yaw`.
## Úsek `i` míří na světový úhel `2π·i/steps` (0 = -Z).
static func build_arrays(view_yaw: float, params: Dictionary, soft: float, steps: int, far: float) -> Dictionary:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(steps * 3)
	colors.resize(steps * 3)
	for i in steps:
		var a := TAU * float(i) / float(steps)
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var phi := rad_to_deg(absf(angle_difference(view_yaw, a)))
		var r := boundary_radius(phi, params)
		verts[i] = dir * r
		verts[steps + i] = dir * (r + soft)
		verts[2 * steps + i] = dir * far
		colors[i] = Color(1.0, 1.0, 1.0, 0.0)
		colors[steps + i] = Color(1.0, 1.0, 1.0, 1.0)
		colors[2 * steps + i] = Color(1.0, 1.0, 1.0, 1.0)
	return {"vertices": verts, "colors": colors, "indices": indices(steps)}


## Indexy dvou pásů (vnitřní–vnější, vnější–daleký), trojúhelníky obrácené nahoru (+Y).
static func indices(steps: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for ring in 2:
		for i in steps:
			var j := (i + 1) % steps
			var a := ring * steps + i
			var b := ring * steps + j
			var c := (ring + 1) * steps + i
			var d := (ring + 1) * steps + j
			# Úhel roste proti směru hodin při pohledu shora; pořadí dává normálu +Y (materiál navíc bez cullingu).
			idx.append_array([a, c, b, b, c, d])
	return idx
