extends "res://tests/test_case.gd"
## Záznam pilotu ve městě (0.0.12 pilot_ve_meste.md, pravidlo 28): návštěvy budov a honičky končící v budově.

const CityRecord := preload("res://scenes/debug/run_recorder_city.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func test_visit_counts_each_building_once_and_marks_home() -> void:
	var st := CityRecord.new_state()
	var e := CityRecord.visit_event(st, 1, "12", 0, "7")
	assert_eq(e, {"id": "12", "home": false, "first": true}, "první vstup do budovy")
	assert_eq(CityRecord.visit_event(st, 1, "12", 1, "7"), {}, "jiná místnost nebo patro téže budovy nic")
	assert_eq(CityRecord.visit_event(st, 1, "12", -1, "7"), {}, "odchod ven nic")
	assert_eq(CityRecord.visit_event(st, 1, "12", 0, "7"), {"id": "12", "home": false, "first": false},
		"druhý vstup už není první")
	CityRecord.visit_event(st, 1, "12", -1, "7")
	assert_eq(CityRecord.visit_event(st, 1, "7", 0, "7"), {"id": "7", "home": true, "first": true}, "domov")


func test_chase_ends_inside_only_when_lost_with_player_inside() -> void:
	var st := CityRecord.new_state()
	assert_eq(CityRecord.chase_end_event(st, Brain.State.CHASE, Brain.Reason.LOST), {}, "hráč venku")
	CityRecord.visit_event(st, 1, "12", 0, "7")
	assert_eq(CityRecord.chase_end_event(st, Brain.State.CHASE, Brain.Reason.LOST), {"id": "12"},
		"ztratila stopu, hráč v budově")
	assert_eq(CityRecord.chase_end_event(st, Brain.State.CHASE, Brain.Reason.GRAB), {}, "jiný důvod")
	assert_eq(CityRecord.chase_end_event(st, Brain.State.SEARCH, Brain.Reason.LOST), {}, "nebyla v honičce")
