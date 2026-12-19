extends "res://tests/test_case.gd"
## Seed města (0.0.4b, docs/design/mesto.md, pravidla 8, 9, 38).

const CitySeed := preload("res://scripts/city/city_seed.gd")


func test_normalize_accepts_crockford_and_rejects_rest() -> void:
	assert_eq(CitySeed.normalize("cz-1a2b3"), "CZ-1A2B3")
	assert_eq(CitySeed.normalize(" 1a2b3 "), "CZ-1A2B3", "předpona se doplní")
	assert_eq(CitySeed.normalize("CZ-OIL00"), "CZ-01100", "O → 0, I a L → 1 (Crockford)")
	assert_eq(CitySeed.normalize("CZ-1234U"), "", "U v abecedě není")
	assert_eq(CitySeed.normalize("CZ-1234"), "", "krátký")
	assert_eq(CitySeed.normalize("CZ-123456"), "", "dlouhý")
	assert_true(CitySeed.is_valid("CZ-ZZZZZ"))
	assert_true(not CitySeed.is_valid("cz-zzzzz"), "is_valid chce kanonický tvar")


func test_int_roundtrip_and_streams_are_deterministic() -> void:
	assert_eq(CitySeed.to_int("CZ-00000"), 0)
	assert_eq(CitySeed.to_int("CZ-ZZZZZ"), (1 << 25) - 1)
	assert_eq(CitySeed.from_int(CitySeed.to_int("CZ-7K3QX")), "CZ-7K3QX")
	var a := CitySeed.rng_for("CZ-7K3QX", &"cars")
	var b := CitySeed.rng_for("CZ-7K3QX", &"cars")
	var c := CitySeed.rng_for("CZ-7K3QX", &"zombies")
	var d := CitySeed.rng_for("CZ-7K3QY", &"cars")
	var sa: Array[int] = []
	var sb: Array[int] = []
	var sc: Array[int] = []
	var sd: Array[int] = []
	for i in 5:
		sa.append(a.randi())
		sb.append(b.randi())
		sc.append(c.randi())
		sd.append(d.randi())
	assert_eq(sa, sb, "stejný seed a proud = stejná čísla")
	assert_true(sa != sc, "jiný proud = jiná čísla")
	assert_true(sa != sd, "sousední seed = jiná čísla")


func test_center_follows_seed_and_attempt() -> void:
	var centers := PackedVector2Array([Vector2(0, 0), Vector2(50, 0), Vector2(100, 0), Vector2(0, 50)])
	var first := CitySeed.center_index("CZ-7K3QX", centers.size(), 0)
	assert_eq(CitySeed.center_index("CZ-7K3QX", centers.size(), 0), first)
	assert_true(first >= 0 and first < centers.size())
	assert_eq(CitySeed.center_index("CZ-7K3QX", centers.size(), 1), (first + 1) % centers.size(), "další pokus = další střed")
	assert_eq(CitySeed.center_index("CZ-7K3QX", 0, 0), -1, "bez platných středů nic")
	# Náhodný seed z čísla je platný a kanonický.
	assert_true(CitySeed.is_valid(CitySeed.from_int(123456789)))


## Pilot: boti šíření posílají `--seed=1` (seed šíření); neplatný seed města z příkazové řádky se ignoruje
## a platí `seed_code` scény, jinak by se výřez nepostavil.
func test_code_from_args_skips_invalid_city_seed() -> void:
	assert_eq(CitySeed.from_args(PackedStringArray(["--seed=cz-1a2b3"]), "CZ-7K3QX"), "CZ-1A2B3")
	assert_eq(CitySeed.from_args(PackedStringArray(["--bot=B1", "--seed=1"]), "CZ-7K3QX"), "CZ-7K3QX")
	assert_eq(CitySeed.from_args(PackedStringArray(["--seed=1"]), ""), "", "nic platného = náhodný seed volajícího")
