extends "res://tests/test_case.gd"
## Poznámky z hraní (F2): tvar záznamu a přidávání do souboru.

const PlaytestNotes := preload("res://scripts/debug/playtest_notes.gd")


func test_note_holds_text_time_position_and_version() -> void:
	var note: Dictionary = PlaytestNotes.make_note("sprint je moc hlučný", 12.5, Vector3(1.0, 0.0, -2.5), "0.0.2")
	assert_eq(note["text"], "sprint je moc hlučný")
	assert_almost_eq(note["time"], 12.5, 0.0001)
	assert_eq(note["position"], [1.0, 0.0, -2.5])
	assert_eq(note["version"], "0.0.2")


func test_append_adds_to_existing_notes_and_survives_broken_file() -> void:
	var first: String = PlaytestNotes.append("", PlaytestNotes.make_note("a", 1.0, Vector3.ZERO, "0.0.2"))
	var second: String = PlaytestNotes.append(first, PlaytestNotes.make_note("b", 2.0, Vector3.ZERO, "0.0.2"))
	var notes: Array = JSON.parse_string(second)
	assert_eq(notes.size(), 2)
	assert_eq(notes[1]["text"], "b")
	var recovered: String = PlaytestNotes.append("rozbitý soubor", PlaytestNotes.make_note("c", 3.0, Vector3.ZERO, "0.0.2"))
	assert_eq((JSON.parse_string(recovered) as Array).size(), 1)
