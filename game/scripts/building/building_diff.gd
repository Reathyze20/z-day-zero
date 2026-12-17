extends RefCounted
## Změny budov proti seedu (Interiéry, pravidlo 46): stav dveří a postup páčení podle plného id dveří.
## Drží se mimo interiér, takže po zániku a novém vzniku jsou dveře stejné. Další milníky přidají okna,
## loot a barikády (stejné id, pravidlo 14).

var _doors: Dictionary = {}


func record(door_id: String, state: int, pried: bool, progress: float) -> void:
	_doors[door_id] = {"state": state, "pried": pried, "progress": progress}


func has_door(door_id: String) -> bool:
	return _doors.has(door_id)


func door(door_id: String) -> Dictionary:
	return (_doors[door_id] as Dictionary).duplicate()


func door_count() -> int:
	return _doors.size()


func to_dict() -> Dictionary:
	return {"doors": _doors.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	_doors = (data.get("doors", {}) as Dictionary).duplicate(true)
