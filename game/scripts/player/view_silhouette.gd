extends RefCounted
## Režim viditelnosti a silueta (docs/design/zivy_svet.md, pravidla 29–32). Čistá logika: jak se má
## postava vykreslit podle režimu `tune_view_mode` (0 = zorné pole, 1 = normální viditelnost).

## NORMAL = vlastní vzhled (případně průhledný při mizení), SILHOUETTE = tmavá silueta, HIDDEN = skrytá i se stínem.
enum Look { NORMAL, SILHOUETTE, HIDDEN }

## Rozsah jasu a neprůhlednosti siluety (§4): nikdy černá, nikdy neviditelná.
const MIN_LUMA: float = 0.1
const MAX_LUMA: float = 0.4
const MIN_ALPHA: float = 0.3


## Vzhled postavy. `alpha` je plynulá viditelnost z `View.visibility_step` (1 = v zorném poli),
## `covered` = postavu skrývá průhled budov (`Interior.covers`), `ghost` = F3.
## V režimu 1 je silueta hned, jak postava začne z pole mizet (bez prolínání), a drží se až do plného návratu.
static func look(mode: int, alpha: float, covered: bool, ghost: bool) -> Look:
	if ghost:
		return Look.NORMAL
	if mode == 1 and not covered and alpha < 1.0:
		return Look.SILHOUETTE
	if alpha <= 0.0:
		return Look.HIDDEN
	return Look.NORMAL


## Jednobarevná šedá siluety s oříznutým jasem a neprůhledností.
static func color(luma: float, alpha: float) -> Color:
	var l := clampf(luma, MIN_LUMA, MAX_LUMA)
	return Color(l, l, l, clampf(alpha, MIN_ALPHA, 1.0))


## Sdílený materiál siluety (bez stínování, průhledný s hloubkovým předprůchodem, ať se části těla
## nepřekrývají). `mat` se jen přebarví, `null` vytvoří nový.
static func material(mat: StandardMaterial3D, luma: float, alpha: float) -> StandardMaterial3D:
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	var c := color(luma, alpha)
	if mat.albedo_color != c:
		mat.albedo_color = c
	return mat


## Oblékne geometrie do siluety (volá se každý snímek). Původní `material_override` se zapamatuje v `saved`
## (id → [uzel, materiál]) jen poprvé a jen tehdy se sahá na vykreslování; záblesk zásahu (`material_overlay`)
## se zahodí, kdykoli se objeví, vrátí ho až další záblesk.
static func dress(geoms: Array, saved: Dictionary, mat: Material) -> void:
	for node: Variant in geoms:
		if not is_instance_valid(node):
			continue
		var g := node as GeometryInstance3D
		if g.material_overlay != null:
			g.material_overlay = null
		var id := g.get_instance_id()
		if saved.has(id):
			continue
		saved[id] = [g, g.material_override]
		g.material_override = mat
		g.transparency = 0.0


## Vrátí geometriím vlastní materiál (uzly mezitím uvolněné se přeskočí).
static func undress(saved: Dictionary) -> void:
	for id: int in saved.keys():
		var entry: Array = saved[id]
		if is_instance_valid(entry[0]):
			(entry[0] as GeometryInstance3D).material_override = entry[1]
	saved.clear()


## Pravidlo 31: skrývá bod průhled budov (interiér, kde hráč není)? Stejné kritérium jako obrysy v interiérech.
static func covered(tree: SceneTree, world_pos: Vector3) -> bool:
	for node in tree.get_nodes_in_group("interior"):
		var interior := node as Interior
		if interior != null and interior.covers(world_pos):
			return true
	return false
