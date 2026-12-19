class_name BuildingDiff
extends RefCounted
## Změny budov proti seedu (Interiéry, pravidlo 46): stav dveří a postup páčení podle plného id dveří.
## Drží se mimo interiér, takže po zániku a novém vzniku jsou dveře stejné. Od 0.0.7 (Domov, pravidla 4
## a 20) i barikády otvorů (poškození, prkna, sklo okna) a poloha nábytku. Od 0.0.12 (Pilot ve městě,
## pravidlo 10) prohledané kontejnery a předměty položené v budově, když interiér zanikl.

var _doors: Dictionary = {}
## id otvoru (dveře nebo okno) → {damage, boards, glass}.
var _openings: Dictionary = {}
## id okna → zakryté závěsem (0.0.9b, pravidlo 38).
var _curtains: Dictionary = {}
## id nábytku → {pos, yaw}.
var _furniture: Dictionary = {}
## id kontejneru → {state, items (cesty ItemData)}.
var _containers: Dictionary = {}
## id budovy → [{path, pos (svět), yaw, hits}], předměty z interiéru, který zanikl.
var _items: Dictionary = {}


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


func record_container(container_id: String, state: int, items: Array) -> void:
	_containers[container_id] = {"state": state, "items": items.duplicate()}


func has_container(container_id: String) -> bool:
	return _containers.has(container_id)


func container(container_id: String) -> Dictionary:
	return (_containers[container_id] as Dictionary).duplicate(true)


## Předměty, které ležely v budově, když její interiér zanikl (nahradí předchozí záznam budovy).
func record_items(building_id: String, items: Array[Dictionary]) -> void:
	if items.is_empty():
		_items.erase(building_id)
	else:
		_items[building_id] = items.duplicate(true)


## Vrátí předměty budovy a vyjme je (při vzniku interiéru se položí zpět a dál žijí jako uzly).
func take_items(building_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it: Dictionary in _items.get(building_id, []):
		out.append(it)
	_items.erase(building_id)
	return out


func to_dict() -> Dictionary:
	return {"doors": _doors.duplicate(true), "openings": _openings.duplicate(true),
		"furniture": _furniture.duplicate(true), "curtains": _curtains.duplicate(true),
		"containers": _containers.duplicate(true), "items": _items.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	_doors = (data.get("doors", {}) as Dictionary).duplicate(true)
	_openings = (data.get("openings", {}) as Dictionary).duplicate(true)
	_furniture = (data.get("furniture", {}) as Dictionary).duplicate(true)
	_curtains = (data.get("curtains", {}) as Dictionary).duplicate(true)
	_containers = (data.get("containers", {}) as Dictionary).duplicate(true)
	_items = (data.get("items", {}) as Dictionary).duplicate(true)
