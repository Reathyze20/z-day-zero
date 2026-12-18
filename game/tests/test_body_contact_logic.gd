extends "res://tests/test_case.gd"
## Zakopnutí o padlou a odstrčení (docs/design/zivy_svet.md, pravidla 20 až 22).

const Contact := preload("res://scripts/zombie/body_contact_logic.gd")


func test_trip_needs_speed_radius_and_new_pair() -> void:
	assert_true(Contact.trips(3.0, 0.6, 0.7, false), "rychlá prošla u padlé")
	assert_true(not Contact.trips(2.5, 0.6, 0.7, false), "rychlost musí být nad 2,5 m/s")
	assert_true(not Contact.trips(3.0, 0.8, 0.7, false), "dál než trip_radius")
	assert_true(not Contact.trips(3.0, 0.6, 0.7, true), "dvojice už jednou zakopla")


func test_trip_falls_with_chance_only_when_fall_allowed() -> void:
	# S šancí `tune_body_trip_fall_chance` padá místo zapotácení; pád hlídají pravidla 4 a 5.
	assert_true(Contact.trip_falls(0.05, 0.1, true), "hod pod šancí = pád")
	assert_true(not Contact.trip_falls(0.15, 0.1, true), "hod nad šancí = zapotácení")
	assert_true(not Contact.trip_falls(0.05, 0.1, false), "cooldown nebo výjimka = jen zapotácení")


func test_blocked_time_grows_below_30_percent_of_wanted_speed() -> void:
	assert_almost_eq(Contact.blocked_time(0.2, 0.5, 3.0, 0.1), 0.3, 0.0001, "pod 30 % chtěné roste")
	assert_almost_eq(Contact.blocked_time(0.2, 1.0, 3.0, 0.1), 0.0, 0.0, "nad 30 % se nuluje")
	assert_almost_eq(Contact.blocked_time(0.2, 0.0, 0.0, 0.1), 0.0, 0.0, "nechce jít = není zablokovaná")


func test_faster_neighbour_shoves_blocked_one() -> void:
	# Pravidlo 21: dotýkají se (do 0,8 m), jedna je `block_time` zablokovaná, rychlejší ji odstrčí.
	assert_true(Contact.shoved(0.7, 0.5, 0.4, 0.3, 3.0, true, true), "zablokovaná, rychlejší sousedka")
	assert_true(not Contact.shoved(0.9, 0.5, 0.4, 0.3, 3.0, true, true), "nedotýkají se")
	assert_true(not Contact.shoved(0.7, 0.3, 0.4, 0.3, 3.0, true, true), "zablokovaná kratší dobu")
	assert_true(not Contact.shoved(0.7, 0.5, 0.4, 3.0, 2.0, true, true), "sousedka je pomalejší")
	assert_true(not Contact.shoved(0.7, 0.5, 0.4, 0.0, 0.1, true, true), "sousedka stojí")
	assert_true(not Contact.shoved(0.7, 0.5, 0.4, 0.3, 3.0, false, true), "cooldown odstrčené")
	assert_true(not Contact.shoved(0.7, 0.5, 0.4, 0.3, 3.0, true, false), "cooldown strkající")


func test_shove_pushes_sideways_from_pusher_path() -> void:
	# Odstrčená dostane boční posun `tune_shove_speed` (kolmo na pohyb strkající, na svou stranu).
	var v := Contact.shove_velocity(Vector3(0.0, 0.0, -3.0), Vector3.ZERO, Vector3(0.3, 0.0, -0.5), 2.5)
	assert_vec_almost_eq(v, Vector3(2.5, 0.0, 0.0), 0.001, "stojí vpravo od cesty → doprava")
	v = Contact.shove_velocity(Vector3(0.0, 0.0, -3.0), Vector3.ZERO, Vector3(-0.3, 0.0, -0.5), 2.5)
	assert_vec_almost_eq(v, Vector3(-2.5, 0.0, 0.0), 0.001, "vlevo → doleva")
	v = Contact.shove_velocity(Vector3(0.0, 0.0, -3.0), Vector3.ZERO, Vector3(0.0, 0.0, -0.5), 2.5)
	assert_almost_eq(v.length(), 2.5, 0.001, "přímo v cestě: pořád boční posun")
	assert_almost_eq(v.z, 0.0, 0.001, "přímo v cestě: kolmo")
