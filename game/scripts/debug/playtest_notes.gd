extends RefCounted
## Poznámky z hraní (F2). Ukládají se do `user://playtest_notes.json`, skript
## `tools/export_playtest_notes.py` je převede do `docs/playtests/`.

const FILE := "user://playtest_notes.json"


static func make_note(text: String, time_seconds: float, position: Vector3, version: String) -> Dictionary:
	return {
		"text": text,
		"time": time_seconds,
		"position": [position.x, position.y, position.z],
		"version": version,
	}


## Přidá poznámku do JSON pole. Chybějící nebo rozbitý soubor = začne se od prázdného pole.
static func append(existing_json: String, note: Dictionary) -> String:
	var json := JSON.new()
	var notes: Array = []
	if json.parse(existing_json) == OK and json.data is Array:
		notes = json.data
	notes.append(note)
	return JSON.stringify(notes, "\t")
