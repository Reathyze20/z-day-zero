extends "res://tests/test_case.gd"

const Checklist := preload("res://scripts/debug/checklist.gd")

const SAMPLE := "# Co zkusit: 0.0.3e část 1\n\nÚvodní věta se ignoruje.\n\n- **Běh:** ťukni `Shift` a utíkej\n1. Přeskoč plot (mezerník)\n  - vnořená odrážka je taky bod\n\n## Poznámka\n- poslední\n"


func test_parse_takes_title_and_items_without_markdown() -> void:
	var p: Dictionary = Checklist.parse(SAMPLE)
	assert_eq(p["title"], "Co zkusit: 0.0.3e část 1")
	assert_eq(p["items"], PackedStringArray(["Běh: ťukni Shift a utíkej", "Přeskoč plot (mezerník)", "vnořená odrážka je taky bod", "poslední"]))


func test_parse_caps_number_of_items() -> void:
	var text := "# T\n"
	for i in 20:
		text += "- bod %d\n" % i
	assert_eq((Checklist.parse(text)["items"] as PackedStringArray).size(), Checklist.MAX_ITEMS)


func test_parse_empty_text_has_no_items() -> void:
	var p: Dictionary = Checklist.parse("")
	assert_eq(p["title"], "")
	assert_eq((p["items"] as PackedStringArray).size(), 0)


func test_format_numbers_items_and_shows_hide_key() -> void:
	var s: String = Checklist.format({"title": "T", "items": PackedStringArray(["a", "b"])})
	assert_eq(s, "T\n1. a\n2. b\n\nF8 skrýt / ukázat")
