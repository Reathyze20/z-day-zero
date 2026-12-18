extends "res://tests/test_case.gd"
## Rozhlas (0.0.9a, sireni.md pravidla 13–17).

const Bc := preload("res://scripts/spread/broadcast_logic.gd")


func test_gap_between_announcements() -> void:
	assert_true(Bc.can_say(10.0, -1.0, 45.0), "první hlášení smí hned")
	assert_true(not Bc.can_say(30.0, 10.0, 45.0), "20 s po minulém ne")
	assert_true(Bc.can_say(55.0, 10.0, 45.0), "45 s po minulém ano")


func test_kind_for_state_calm_is_silent() -> void:
	assert_eq(Bc.kind_for_state(0), "")
	assert_eq(Bc.kind_for_state(1), "nervous")
	assert_eq(Bc.kind_for_state(2), "chaos")
	assert_eq(Bc.kind_for_state(3), "fallen")
	assert_eq(Bc.kind_for_state(9), "")


func test_text_fills_placeholders_and_wraps() -> void:
	var data := {"mesto": "Kladno", "front": ["Z {smer} jde {zona} ({mesto})", "druhá"]}
	assert_eq(Bc.text_for(data, "front", 0, "z_1_0", "západu"), "Z západu jde z_1_0 (Kladno)")
	assert_eq(Bc.text_for(data, "front", 3, "z", "x"), "druhá", "index se zalomí")
	assert_eq(Bc.text_for(data, "nic", 0, "z", "x"), "")


func test_shipped_templates_cover_every_audible_state() -> void:
	var f := FileAccess.open("res://data/broadcast_cs.json", FileAccess.READ)
	assert_true(f != null, "soubor šablon existuje")
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	for kind in ["nervous", "chaos", "front", "fallen"]:
		assert_true(Bc.text_for(data, kind, 0, "z_0_0", "západu") != "", "šablona " + kind)
		assert_true(not Bc.text_for(data, kind, 1, "z_0_0", "západu").contains("{"), "bez nedoplněných značek " + kind)


func test_direction_word() -> void:
	assert_eq(Bc.direction_word(Vector2(-1, 0)), "západu")
	assert_eq(Bc.direction_word(Vector2(0, -1)), "severu")
	assert_eq(Bc.direction_word(Vector2(1, 1)), "jihovýchodu")


func test_fill_places() -> void:
	var t: String = Bc.fill_places("Výdej: {vydejna}. Shromaždiště {evakuace}.", {"vydejna": "Konzum", "evakuace": "nádraží"})
	assert_eq(t, "Výdej: Konzum. Shromaždiště nádraží.")
	assert_eq(Bc.fill_places("Bez míst.", {}), "Bez míst.")


func test_missing_places() -> void:
	assert_true(Bc.needs_places("Shromaždiště {evakuace}.", {}))
	assert_true(not Bc.needs_places("Shromaždiště {evakuace}.", {"evakuace": "x"}))
	assert_true(not Bc.needs_places("Cvičení.", {}))


func test_event_waits_for_gap_and_keeps_order() -> void:
	var q: Array = [{"kind": "cviceni"}, {"kind": "vydej"}]
	assert_eq(Bc.next_event(q, 20.0, 10.0, 45.0), -1, "mezera ještě neuplynula, nic se nezahodí")
	assert_eq(Bc.next_event(q, 60.0, 10.0, 45.0), 0, "první ve frontě")
	assert_eq(Bc.next_event([], 60.0, 10.0, 45.0), -1)
