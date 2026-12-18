extends "res://tests/test_case.gd"
## Napětí z vnímajících zombií (docs/design/zivost_z_knih.md, bod 4 / pravidla 11-15). Jen pro tým.

const Tension := preload("res://scripts/spread/tension_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")


func test_aware_weight_by_state_distance_and_wall() -> void:
	var w_chase := Tension.aware_weight(Brain.State.CHASE, 0.0, 16.0, false)
	assert_almost_eq(w_chase, 1.0, 0.0001, "honí zblízka = plná váha")
	assert_almost_eq(Tension.aware_weight(Brain.State.CHASE, 8.0, 16.0, false), 0.5, 0.0001, "půl dosahu = půl váhy")
	assert_almost_eq(Tension.aware_weight(Brain.State.CHASE, 16.0, 16.0, false), 0.0, 0.0001, "na hraně dosahu nic")
	assert_almost_eq(Tension.aware_weight(Brain.State.CHASE, 20.0, 16.0, false), 0.0, 0.0001, "mimo dosah nic")
	assert_almost_eq(Tension.aware_weight(Brain.State.CHASE, 8.0, 16.0, true), 0.25, 0.0001, "za zdí polovina")
	assert_almost_eq(Tension.aware_weight(Brain.State.WANDER, 2.0, 16.0, false), 0.0, 0.0001, "bloudící nevnímá")
	assert_true(Tension.aware_weight(Brain.State.SEARCH, 4.0, 16.0, false) > 0.0, "hledá = vnímá")
	assert_true(Tension.aware_weight(Brain.State.INVESTIGATE, 4.0, 16.0, false) > 0.0, "slyšela = vnímá")


func test_target_sums_only_top_n_and_clamps() -> void:
	var w: Array[float] = [0.2, 0.9, 0.4, 0.1]
	assert_almost_eq(Tension.target(w, 3), 1.0, 0.0001, "0,9 + 0,4 + 0,2 přes 1 se ořízne")
	var small: Array[float] = [0.2, 0.1, 0.05, 0.3]
	assert_almost_eq(Tension.target(small, 2), 0.5, 0.0001, "jen dvě nejvyšší")
	assert_almost_eq(Tension.target([] as Array[float], 3), 0.0, 0.0001, "nikdo = 0")


func test_tension_step_rises_in_attack_time_and_falls_in_release_time() -> void:
	assert_almost_eq(Tension.tension_step(0.0, 1.0, 1.0, 2.0, 6.0), 0.5, 0.0001, "nárůst 0→1 za 2 s")
	assert_almost_eq(Tension.tension_step(1.0, 0.0, 3.0, 2.0, 6.0), 0.5, 0.0001, "doznění 1→0 za 6 s")
	assert_almost_eq(Tension.tension_step(0.4, 0.5, 5.0, 2.0, 6.0), 0.5, 0.0001, "nepřestřelí cíl")
	assert_almost_eq(Tension.tension_step(0.4, 0.4, 1.0, 2.0, 6.0), 0.4, 0.0001, "na cíli stojí")
	assert_almost_eq(Tension.tension_step(0.2, 1.0, 1.0, 0.0, 6.0), 1.0, 0.0001, "nulový čas = skok")
