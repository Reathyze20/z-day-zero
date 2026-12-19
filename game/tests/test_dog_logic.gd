extends "res://tests/test_case.gd"

const DogLogic := preload("res://scripts/world/dog_logic.gd")

const BARK_TIME: float = 5.0
const COOLDOWN: float = 20.0
const MAX_SERIES: int = 3


func _tick(d: DogLogic, delta: float) -> int:
	return d.tick(delta, BARK_TIME, COOLDOWN, MAX_SERIES)


func test_dog_trigger_moving_in_radius() -> void:
	assert_true(DogLogic.triggers(7.9, 8.0, true, false))
	assert_true(not DogLogic.triggers(8.1, 8.0, true, false), "mimo poloměr")
	assert_true(not DogLogic.triggers(3.0, 8.0, false, false), "stojící postava psa nespustí")


func test_dog_sneaking_player_does_not_trigger() -> void:
	assert_true(not DogLogic.triggers(3.0, 8.0, true, true))


func test_dog_first_series_starts_and_counts() -> void:
	var d := DogLogic.new()
	assert_eq(d.try_start(MAX_SERIES), 1, "číslo série")
	assert_eq(d.phase, DogLogic.Phase.BARKING)
	assert_eq(d.try_start(MAX_SERIES), 0, "štěkající pes se nespouští znovu")


func test_dog_barks_every_interval_for_bark_time() -> void:
	var d := DogLogic.new()
	d.try_start(MAX_SERIES)
	var barks := 0
	# 5 s po 0,1 s (51 kroků kvůli zaokrouhlení): štěknutí v 0, 1,5, 3 a 4,5 s = 4.
	for i in 51:
		barks += _tick(d, 0.1)
	assert_eq(barks, 4)
	assert_eq(d.phase, DogLogic.Phase.COOLDOWN)


func test_dog_cooldown_blocks_then_allows_next_series() -> void:
	var d := DogLogic.new()
	d.try_start(MAX_SERIES)
	_tick(d, 5.0)
	assert_eq(d.try_start(MAX_SERIES), 0, "v cooldownu nezačne")
	_tick(d, 19.0)
	assert_eq(d.try_start(MAX_SERIES), 0, "ještě 1 s")
	_tick(d, 1.1)
	assert_eq(d.phase, DogLogic.Phase.IDLE)
	assert_eq(d.try_start(MAX_SERIES), 2)


func test_dog_hides_after_max_series() -> void:
	var d := DogLogic.new()
	for s in MAX_SERIES:
		assert_eq(d.try_start(MAX_SERIES), s + 1)
		_tick(d, 5.0)
		_tick(d, 21.0)
	assert_eq(d.phase, DogLogic.Phase.HIDDEN)
	assert_eq(d.try_start(MAX_SERIES), 0, "zalezlý pes mlčí")
	assert_eq(_tick(d, 100.0), 0)


func test_dog_hides_right_after_last_series_ends() -> void:
	var d := DogLogic.new()
	for s in MAX_SERIES - 1:
		d.try_start(MAX_SERIES)
		_tick(d, 5.0)
		_tick(d, 21.0)
	d.try_start(MAX_SERIES)
	_tick(d, 5.0)
	assert_eq(d.phase, DogLogic.Phase.HIDDEN, "po poslední sérii se nečeká na cooldown")


func test_dog_idle_makes_no_barks() -> void:
	assert_eq(_tick(DogLogic.new(), 3.0), 0)
