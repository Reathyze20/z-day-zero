extends RefCounted
## Základ pro testy. Test = soubor tests/test_*.gd, který dědí z tohoto
## skriptu (extends "res://tests/test_case.gd") a má metody test_*().

var failures: PackedStringArray = []
var _current := ""


func assert_true(value: bool, message := "") -> void:
	if not value:
		_fail("očekáváno true. %s" % message)


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	if actual != expected:
		_fail("očekáváno <%s>, dostal <%s>. %s" % [expected, actual, message])


func assert_almost_eq(actual: float, expected: float, eps := 0.0001, message := "") -> void:
	if absf(actual - expected) > eps:
		_fail("očekáváno ≈%s, dostal %s. %s" % [expected, actual, message])


func assert_vec_almost_eq(actual: Vector3, expected: Vector3, eps := 0.0001, message := "") -> void:
	if not actual.is_equal_approx(expected) and actual.distance_to(expected) > eps:
		_fail("očekáváno ≈%s, dostal %s. %s" % [expected, actual, message])


func _fail(message: String) -> void:
	failures.append("%s: %s" % [_current, message])
