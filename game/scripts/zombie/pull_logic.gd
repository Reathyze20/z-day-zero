extends RefCounted
## Čistá logika strhnutí nejbližší sousedky (docs/design/zivy_svet.md, C, pravidla 18, 19, 22). Jen
## `static func`, ať jde testovat bez scény. Strhnutí nevydá hluk ani řev a neřetězí se přes víc než
## jeden skok: strhnutá (`hop`) nestrhává, dokud se nevrátí do WANDER.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")


## Smí zombie strhnout sousedku (pravidla 18 a 19)? Jen v CHASE, rychlostí aspoň `min_speed`, za honičku
## nejvýš jednou (`used`) a ne jako strhnutá (`hop`). Dosah 0 strhávání vypne.
static func can_pull(chasing: bool, speed: float, min_speed: float, radius: float, used: bool, hop: bool) -> bool:
	return chasing and radius > 0.0 and speed >= min_speed and not used and not hop


## Dá se zombie strhnout (pravidlo 18)? Jen ve WANDER, INVESTIGATE nebo SEARCH.
static func can_be_pulled(state: int) -> bool:
	return state == Brain.State.WANDER or state == Brain.State.INVESTIGATE or state == Brain.State.SEARCH


## Index sousedky ke strhnutí, nebo -1 (pravidlo 18): nejbližší (vodorovně) do `radius`, na kterou má
## běžící volný výhled. `has_view(i)` se volá líně od nejbližší, paprsek se tak počítá jen pro bližší.
static func pick_pull(runner: Vector3, positions: PackedVector3Array, radius: float, has_view: Callable) -> int:
	var order: Array[Vector2] = []  # (vzdálenost, index)
	for i in positions.size():
		var d := Vector2(positions[i].x - runner.x, positions[i].z - runner.z).length()
		if d <= radius:
			order.append(Vector2(d, i))
	order.sort()
	for item in order:
		if bool(has_view.call(int(item.y))):
			return int(item.y)
	return -1


## Náhodné zpoždění reakce strhnuté (pravidlo 18) z `u` v 0..1; prohozené meze z panelu nevadí.
static func delay(min_s: float, max_s: float, u: float) -> float:
	return lerpf(minf(min_s, max_s), maxf(min_s, max_s), clampf(u, 0.0, 1.0))
