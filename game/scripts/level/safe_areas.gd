extends RefCounted
## Bezpečná místa, kde nikdo nevznikne a kam bloudění necílí (sireni.md `safe_home`, start_a_finale.md 28):
## domov ve skupině `safe_home` (meta `rect`) a okruh evakuace ve skupině `safe_area` (meta `center`, `radius`),
## který existuje jen ve stavu OPEN. Jedno místo pro ředitele šíření i bloudění zombie.

const HOME_GROUP: StringName = &"safe_home"
const AREA_GROUP: StringName = &"safe_area"


## Bod (x, z) v některém obdélníku `rects` (Rect2) nebo kruhu `circles` (Vector3: střed x, z a poloměr).
static func point_in(rects: Array, circles: Array, p: Vector2) -> bool:
	for r: Rect2 in rects:
		if r.has_point(p):
			return true
	for c: Vector3 in circles:
		if p.distance_to(Vector2(c.x, c.y)) <= c.z:
			return true
	return false


## Leží bod ve světě v bezpečném místě podle uzlů ve skupinách?
static func contains(tree: SceneTree, pos: Vector3) -> bool:
	var rects: Array = []
	for n in tree.get_nodes_in_group(HOME_GROUP):
		rects.append(n.get_meta("rect", Rect2()))
	var circles: Array = []
	for n in tree.get_nodes_in_group(AREA_GROUP):
		var c: Vector2 = n.get_meta("center", Vector2.ZERO)
		circles.append(Vector3(c.x, c.y, float(n.get_meta("radius", 0.0))))
	return point_in(rects, circles, Vector2(pos.x, pos.z))
