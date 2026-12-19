extends "res://tests/test_case.gd"
## Přeskok a přelézání (Tělo a útěk, pravidla 22–31): geometrie přelezitelné překážky.

const Vault := preload("res://scripts/level/vault_logic.gd")

## Nízký plot na hřišti: střed (3, 0,45, 1,5), 4 m v X, 0,9 m vysoký, 0,2 m silný.
const FENCE_CENTER := Vector3(3.0, 0.45, 1.5)
const FENCE_SIZE := Vector3(4.0, 0.9, 0.2)


## Pravidlo 27: jen 0,8–1,2 m vysoká a nejvýš 0,5 m silná překážka.
func test_vaultable_size_is_height_and_thickness() -> void:
	assert_true(Vault.is_vaultable_size(FENCE_SIZE), "plot 0,9 m")
	assert_true(Vault.is_vaultable_size(Vector3(0.3, 1.2, 4.0)), "plot podél Z")
	assert_true(not Vault.is_vaultable_size(Vector3(4.0, 2.0, 0.4)), "zídka 2 m")
	assert_true(not Vault.is_vaultable_size(Vector3(4.0, 0.7, 0.2)), "moc nízká")
	assert_true(not Vault.is_vaultable_size(Vector3(4.2, 1.5, 1.8)), "auto")
	assert_true(not Vault.is_vaultable_size(Vector3(4.0, 1.0, 0.6)), "moc silná")


## Strana, vzdálenost od líce, rozpětí a místo dopadu: napříč tenčí osou, `LAND_CLEAR` za lícem.
func test_crossing_finds_side_distance_span_and_landing() -> void:
	var c := Vault.crossing(FENCE_CENTER, FENCE_SIZE, Vector3(3.5, 0.0, 0.5))
	assert_vec_almost_eq(c["normal"], Vector3(0.0, 0.0, -1.0), 0.0001)
	assert_almost_eq(float(c["distance"]), 0.9, 0.0001)
	assert_true(bool(c["in_span"]))
	assert_vec_almost_eq(c["landing"], Vector3(3.5, 0.0, 1.6 + Vault.LAND_CLEAR), 0.0001)
	var other := Vault.crossing(FENCE_CENTER, FENCE_SIZE, Vector3(2.0, 0.1, 2.3))
	assert_vec_almost_eq(other["normal"], Vector3(0.0, 0.0, 1.0), 0.0001)
	assert_almost_eq(float(other["distance"]), 0.7, 0.0001)
	assert_vec_almost_eq(other["landing"], Vector3(2.0, 0.1, 1.4 - Vault.LAND_CLEAR), 0.0001)
	assert_true(not bool(Vault.crossing(FENCE_CENTER, FENCE_SIZE, Vector3(5.4, 0.0, 0.5))["in_span"]), "za koncem")
	var along_z := Vault.crossing(Vector3.ZERO, Vector3(0.3, 1.0, 4.0), Vector3(-1.0, 0.0, 1.0))
	assert_vec_almost_eq(along_z["normal"], Vector3(-1.0, 0.0, 0.0), 0.0001)
	assert_almost_eq(float(along_z["distance"]), 0.85, 0.0001)


## Pravidla 28 a 29: do vzdálenosti od líce, pohyb k překážce do úhlu; ve stoje ne.
func test_can_vault_needs_distance_direction_and_movement() -> void:
	var pos := Vector3(3.5, 0.0, 0.6)  # 0,8 m před lícem
	var toward := Vector3(0.0, 0.0, 1.0)
	var angle := deg_to_rad(45.0)
	assert_true(Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, toward, 1.0, angle))
	assert_true(not Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, toward, 0.7, angle), "dál než dosah")
	assert_true(not Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, Vector3.ZERO, 1.0, angle), "ve stoje")
	assert_true(not Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, -toward, 1.0, angle), "od překážky")
	assert_true(Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, Vector3(0.6, 0.0, 1.0), 1.0, angle), "šikmo 31°")
	assert_true(not Vault.can_vault(FENCE_CENTER, FENCE_SIZE, pos, Vector3(1.2, 0.0, 1.0), 1.0, angle), "šikmo 50°")
	assert_true(not Vault.can_vault(FENCE_CENTER, FENCE_SIZE, Vector3(5.5, 0.0, 0.6), toward, 1.0, angle),
		"mimo délku plotu")
	assert_true(not Vault.can_vault(Vector3(0.0, 1.0, 0.0), Vector3(4.0, 2.0, 0.4), Vector3(0.0, 0.0, -0.8),
		toward, 1.0, angle), "zídka 2 m")


## Pravidla 30 a 31: unavený přeskok (méně výdrže než cena) trvá déle; pozice letí obloukem.
func test_vault_duration_and_arc() -> void:
	assert_almost_eq(Vault.duration(50.0, 10.0, 0.45, 0.8), 0.45)
	assert_almost_eq(Vault.duration(10.0, 10.0, 0.45, 0.8), 0.45)
	assert_almost_eq(Vault.duration(9.9, 10.0, 0.45, 0.8), 0.8)
	var a := Vector3(0.0, 0.0, 0.0)
	var b := Vector3(0.0, 0.0, 2.0)
	assert_vec_almost_eq(Vault.arc(a, b, 0.0, 1.0), a, 0.0001)
	assert_vec_almost_eq(Vault.arc(a, b, 1.0, 1.0), b, 0.0001)
	assert_vec_almost_eq(Vault.arc(a, b, 0.5, 1.0), Vector3(0.0, 1.0, 1.0), 0.0001)


## Pravidlo 24: po přelezení v CHASE spadne s pravděpodobností `chance`; mimo CHASE nikdy.
func test_climb_falls_only_in_chase_by_chance() -> void:
	assert_true(Vault.climb_falls(true, 0.29, 0.3))
	assert_true(not Vault.climb_falls(true, 0.3, 0.3))
	assert_true(not Vault.climb_falls(false, 0.0, 0.3), "mimo CHASE bez pádu")
	assert_true(not Vault.climb_falls(true, 0.0, 0.0), "šance 0")


## Pravidlo 85: los pádu jednou na přelezení z generátoru zombie. Stejný seed = stejný výsledek
## a z generátoru se vezme právě jedno číslo, i mimo CHASE (posloupnost nezávisí na stavu).
func test_climb_fall_roll_once_from_rng() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	for i in 20:
		assert_eq(Vault.climb_fall_roll(a, true, 0.3), Vault.climb_fall_roll(b, true, 0.3), "stejný seed, los %d" % i)
	var c := RandomNumberGenerator.new()
	var d := RandomNumberGenerator.new()
	c.seed = 7
	d.seed = 7
	assert_true(not Vault.climb_fall_roll(c, false, 1.0), "mimo CHASE nepadá")
	d.randf()
	assert_eq(c.randf(), d.randf(), "i mimo CHASE se vezme právě jedno číslo")
	var e := RandomNumberGenerator.new()
	e.seed = 1
	assert_true(Vault.climb_fall_roll(e, true, 1.0), "šance 1 padá vždy")


func test_rotated_fence_crossing_matches_axis_aligned_one() -> void:
	# Plot z OSM může stát šikmo (město 0.0.4b): natočený kvádr se chová jako zarovnaný v jeho rámci.
	var size := Vector3(4.0, 1.0, 0.1)
	var yaw := deg_to_rad(30.0)
	var basis := Basis(Vector3.UP, yaw)
	var center := Vector3(10.0, 0.5, -3.0)
	var local := Vector3(0.5, 0.0, 1.2)
	var c := Vault.crossing_yawed(center, size, yaw, center + basis * local)
	var ref := Vault.crossing(Vector3.ZERO, size, local)
	assert_almost_eq(c["distance"], ref["distance"])
	assert_eq(c["in_span"], ref["in_span"])
	assert_vec_almost_eq(c["normal"], basis * (ref["normal"] as Vector3))
	assert_vec_almost_eq(c["landing"], center + basis * (ref["landing"] as Vector3))
	assert_true(Vault.can_vault_yawed(center, size, yaw, center + basis * local, basis * Vector3(0, 0, -1), 1.5, 0.6))
	assert_true(not Vault.can_vault_yawed(center, size, yaw, center + basis * local, Vector3(0, 0, -1).rotated(Vector3.UP, yaw + 1.2), 1.5, 0.6))
	# Nulové natočení = původní výsledek.
	assert_eq(Vault.crossing_yawed(center, size, 0.0, center + local), Vault.crossing(center, size, center + local))
