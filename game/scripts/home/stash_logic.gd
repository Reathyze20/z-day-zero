extends RefCounted
## Čistá logika police doma (docs/design/zivost_z_knih.md, bod 5). Greybox: sloty v mřížce na zemi / polici.

## Počet sloupců mřížky slotů.
const COLUMNS: int = 6


## Střed slotu `index` z `slots` v mřížce vystředěné na `origin`; `dims` = (šířka, –, hloubka) police v metrech.
static func slot_pos(index: int, slots: int, origin: Vector3, dims: Vector3) -> Vector3:
	var rows := maxi(ceili(float(slots) / float(COLUMNS)), 1)
	var col := index % COLUMNS
	var row := index / COLUMNS
	var cell_x := dims.x / float(COLUMNS)
	var cell_z := dims.z / float(rows)
	var x := origin.x + (float(col) + 0.5) * cell_x - dims.x * 0.5
	var z := origin.z + (float(row) + 0.5) * cell_z - dims.z * 0.5
	return Vector3(x, origin.y, z)


## První volný slot (`occupied[i]` = slot obsazen; kratší pole = zbytek volný), -1 když je plno.
static func next_free(occupied: Array, slots: int) -> int:
	for i in slots:
		if i >= occupied.size() or not bool(occupied[i]):
			return i
	return -1


## Je `pos` do `radius` m od domova (vodorovně)? Bez domova (INF) nikdy.
static func near_home(pos: Vector3, home: Vector3, radius: float) -> bool:
	if not is_finite(home.x) or not is_finite(home.z):
		return false
	return Vector2(pos.x - home.x, pos.z - home.z).length() <= radius


## Kolik věcí se na polici nevešlo (jen v počtu).
static func overflow(count: int, slots: int) -> int:
	return maxi(count - slots, 0)
