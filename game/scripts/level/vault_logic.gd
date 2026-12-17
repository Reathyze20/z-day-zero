extends RefCounted
## Geometrie přelezitelné překážky (Tělo a útěk, pravidla 22–31): přeskok hráče, zvýraznění hrany
## a přelézání zombie. Překážka je kvádr zarovnaný s osami (`center`, `size` ve světě), přes který
## se leze napříč jeho tenčí vodorovnou osou.

## Pravidlo 27: výška 0,8–1,2 m, tloušťka nejvýš 0,5 m.
const MIN_HEIGHT: float = 0.8
const MAX_HEIGHT: float = 1.2
const MAX_THICKNESS: float = 0.5


## Dá se překážka této velikosti přeskočit (pravidlo 27)?
static func is_vaultable_size(size: Vector3) -> bool:
	return size.y >= MIN_HEIGHT - 0.001 and size.y <= MAX_HEIGHT + 0.001 \
		and minf(size.x, size.z) <= MAX_THICKNESS + 0.001


## Jak daleko za lícem na druhé straně dopadne hráč nebo zombie (m, víc než poloměr kapsle 0,35).
const LAND_CLEAR: float = 0.6


## Vztah bodu `pos` k překážce: `normal` = vodorovná normála líce na straně bodu, `distance` = m od
## líce, `in_span` = bod je v délce překážky, `landing` = místo dopadu na druhé straně (stejná výška
## a poloha podél překážky jako `pos`).
static func crossing(center: Vector3, size: Vector3, pos: Vector3) -> Dictionary:
	var across_x := size.x < size.z
	var axis := Vector3(1.0, 0.0, 0.0) if across_x else Vector3(0.0, 0.0, 1.0)
	var half_thick := (size.x if across_x else size.z) * 0.5
	var half_len := (size.z if across_x else size.x) * 0.5
	var offset := pos - center
	var across := offset.dot(axis)
	var along := offset.z if across_x else offset.x
	var normal := axis if across >= 0.0 else -axis
	var landing := pos - normal * (absf(across) + half_thick + LAND_CLEAR)
	return {
		"normal": normal,
		"distance": absf(across) - half_thick,
		"in_span": absf(along) <= half_len,
		"landing": landing,
	}


## Splňuje hráč na `pos` s pohybem `move_dir` podmínky přeskoku do `max_distance` od líce
## (pravidlo 28: dosah, pravidlo 29: zvýraznění)? Ve stoje (nulový vstup) ne.
static func can_vault(center: Vector3, size: Vector3, pos: Vector3, move_dir: Vector3, max_distance: float,
		max_angle: float) -> bool:
	if not is_vaultable_size(size):
		return false
	var flat := Vector3(move_dir.x, 0.0, move_dir.z)
	if flat.length_squared() < 0.01:
		return false
	var c := crossing(center, size, pos)
	if not bool(c["in_span"]) or float(c["distance"]) > max_distance:
		return false
	return flat.angle_to(-(c["normal"] as Vector3)) <= max_angle + 0.0001



## `crossing` pro kvádr natočený o `yaw` kolem svislé osy (šikmý plot ve městě 0.0.4b): výpočet
## v rámci kvádru, `normal` a `landing` zpět ve světě. Nulové natočení = přesně `crossing`.
static func crossing_yawed(center: Vector3, size: Vector3, yaw: float, pos: Vector3) -> Dictionary:
	if yaw == 0.0:
		return crossing(center, size, pos)
	var basis := Basis(Vector3.UP, yaw)
	var c := crossing(Vector3.ZERO, size, basis.inverse() * (pos - center))
	c["normal"] = basis * (c["normal"] as Vector3)
	c["landing"] = center + basis * (c["landing"] as Vector3)
	return c


## `can_vault` pro kvádr natočený o `yaw` (viz `crossing_yawed`).
static func can_vault_yawed(center: Vector3, size: Vector3, yaw: float, pos: Vector3, move_dir: Vector3,
		max_distance: float, max_angle: float) -> bool:
	if yaw == 0.0:
		return can_vault(center, size, pos, move_dir, max_distance, max_angle)
	var inv := Basis(Vector3.UP, yaw).inverse()
	return can_vault(Vector3.ZERO, size, inv * (pos - center), inv * move_dir, max_distance, max_angle)

## Doba přeskoku: bez dost výdrže (`stamina` < `cost`) unavený přeskok (pravidlo 31).
static func duration(stamina: float, cost: float, normal_time: float, tired_time: float) -> float:
	return normal_time if stamina >= cost else tired_time


## Poloha v čase `k` (0..1) přeskoku nebo přelezení: přímka ze `start` do `landing` a oblouk
## výšky `height` (nejvýš v půlce).
static func arc(start: Vector3, landing: Vector3, k: float, height: float) -> Vector3:
	var t := clampf(k, 0.0, 1.0)
	return start.lerp(landing, t) + Vector3(0.0, height * sin(PI * t), 0.0)


## Spadne zombie po přelezení (pravidlo 24)? `roll` = náhodné číslo 0..1, `chance` = pravděpodobnost.
static func climb_falls(chasing: bool, roll: float, chance: float) -> bool:
	return chasing and roll < chance


## Los pádu na začátku přelezení (Tělo a útěk, pravidlo 85): právě jedno číslo z `rng` (generátor
## zombie), i mimo CHASE, ať posloupnost se stejným seedem nezávisí na stavu.
static func climb_fall_roll(rng: RandomNumberGenerator, chasing: bool, chance: float) -> bool:
	return climb_falls(chasing, rng.randf(), chance)
