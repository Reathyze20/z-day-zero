class_name BuildingDiff
extends RefCounted
## Změny budov proti seedu (Interiéry, pravidlo 46): stav dveří a postup páčení podle plného id dveří.
## Drží se mimo interiér, takže po zániku a novém vzniku jsou dveře stejné. Od 0.0.7 (Domov, pravidla 4
## a 20) i barikády otvorů (poškození, prkna, sklo okna) a poloha nábytku. Loot přidá další milník.

var _doors: Dictionary = {}
## id otvoru (dveře nebo okno) → {damage, boards, glass}.
var _openings: Dictionary = {}
## id okna → zakryté závěsem (0.0.9b, pravidlo 38).
var _curtains: Dictionary = {}
## id nábytku → {pos, yaw}.
var _furniture: Dictionary = {}


func record(door_id: String, state: int, pried: bool, progress: float) -> void:
	_doors[door_id] = {"state": state, "pried": pried, "progress": progress}


func has_door(door_id: String) -> bool:
	return _doors.has(door_id)


func door(door_id: String) -> Dictionary:
	return (_doors[door_id] as Dictionary).duplicate()


func door_count() -> int:
	return _doors.size()


## Barikáda otvoru: nasčítané poškození, počet prken, celé sklo (u dveří bez významu).
func record_opening(opening_id: String, damage: float, boards: int, glass: bool) -> void:
	_openings[opening_id] = {"damage": damage, "boards": boards, "glass": glass}


func has_opening(opening_id: String) -> bool:
	return _openings.has(opening_id)


func opening(opening_id: String) -> Dictionary:
	return (_openings[opening_id] as Dictionary).duplicate()


func record_curtain(window_id: String, covered: bool) -> void:
	_curtains[window_id] = covered


func curtain(window_id: String) -> bool:
	return bool(_curtains.get(window_id, false))


func record_furniture(furniture_id: String, pos: Vector3, yaw: float) -> void:
	_furniture[furniture_id] = {"pos": pos, "yaw": yaw}


func has_furniture(furniture_id: String) -> bool:
	return _furniture.has(furniture_id)


func furniture(furniture_id: String) -> Dictionary:
	return (_furniture[furniture_id] as Dictionary).duplicate()


func to_dict() -> Dictionary:
	return {"doors": _doors.duplicate(true), "openings": _openings.duplicate(true),
		"furniture": _furniture.duplicate(true), "curtains": _curtains.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	_doors = (data.get("doors", {}) as Dictionary).duplicate(true)
	_openings = (data.get("openings", {}) as Dictionary).duplicate(true)
	_furniture = (data.get("furniture", {}) as Dictionary).duplicate(true)
	_curtains = (data.get("curtains", {}) as Dictionary).duplicate(true)
