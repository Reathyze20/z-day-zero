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


## Vrcholy, barvy (jen alfa) a indexy plochy kolem počátku (hráče) pro `view_yaw`, bez překážek.
## Úsek `i` míří na světový úhel `2π·i/steps` (0 = -Z).
static func build_arrays(view_yaw: float, params: Dictionary, soft: float, steps: int, far: float) -> Dictionary:
	var angles := PackedFloat64Array()
	var reach := PackedFloat64Array()
	for i in steps:
		angles.append(TAU * float(i) / float(steps))
		reach.append(INF)
	return build_rings(view_yaw, params, soft, angles, reach, 0.0, far)


## Plocha ztmavení se zakrytím překážkami (pravidla 28–30 a 38): pro každý seřazený směr `angles[i]`
## (0 = -Z, roste k -X) je vnitřní okraj menší z hranice pohledu a poloměru výhledu `reach[i]` (vzdálenost
## k překážce, `view_occlusion.gd`). Plná síla nastane za hranicí pohledu po `soft`, za lícem překážky po
## `shadow_soft`, podle toho, co je blíž (ztmavení nesmí prosvítat za zeď).
static func build_rings(view_yaw: float, params: Dictionary, soft: float, angles: PackedFloat64Array,
		reach: PackedFloat64Array, shadow_soft: float, far: float) -> Dictionary:
	var steps := angles.size()
	var verts := PackedVector3Array()
	verts.resize(steps * 3)
	# Čísla pohledu mimo smyčku (přepočet běží každý snímek, kdy se hráč hýbe); stejný vzorec jako boundary_radius.
	var range_c := float(params["range"])
	var range_p := float(params["peripheral_range"])
	var half := float(params["half"])
	var periph := float(params["peripheral"])
	var sense := float(params["sense"])
	for i in steps:
		var a := angles[i]
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var phi := rad_to_deg(absf(angle_difference(view_yaw, a)))
		var r := maxf(sense, maxf(range_c * (1.0 - _smooth(half, phi)), range_p * (1.0 - _smooth(periph, phi))))
		var inner := minf(r, reach[i])
		var outer := maxf(minf(r + soft, reach[i] + shadow_soft), inner + 0.01)
		verts[i] = dir * inner
		verts[steps + i] = dir * outer
		verts[2 * steps + i] = dir * far
	var colors := PackedColorArray()
	colors.resize(steps * 3)
	colors.fill(Color(1.0, 1.0, 1.0, 1.0))
	for i in steps:
		colors[i] = Color(1.0, 1.0, 1.0, 0.0)
	return {"vertices": verts, "colors": colors, "indices": indices(steps)}


## Indexy dvou pásů (vnitřní–vnější, vnější–daleký), trojúhelníky obrácené nahoru (+Y).
static func indices(steps: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	idx.resize(steps * 12)
	var n := 0
	for ring in 2:
		for i in steps:
			var j := (i + 1) % steps
			var a := ring * steps + i
			var b := ring * steps + j
			var c := (ring + 1) * steps + i
			var d := (ring + 1) * steps + j
			# Úhel roste proti směru hodin při pohledu shora; pořadí dává normálu +Y (materiál navíc bez cullingu).
			idx[n] = a
			idx[n + 1] = c
			idx[n + 2] = b
			idx[n + 3] = b
			idx[n + 4] = c
			idx[n + 5] = d
			n += 6
	return idx
