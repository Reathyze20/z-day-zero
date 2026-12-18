extends "res://tests/test_case.gd"
## Úzké místo (0.0.7 Domov, docs/design/domov.md 3.5, pravidla 27–29): token otvoru a geometrie průchodu.

const ChokeToken := preload("res://scripts/building/choke_token.gd")


## Pravidlo 27: v otvoru smí být jen jedna zombie; držitel token znovu dostane, cizí ne.
func test_token_capacity_one() -> void:
	var token := ChokeToken.new()
	var a := RefCounted.new()
	var b := RefCounted.new()
	assert_true(token.is_free_for(a), "volný token")
	assert_true(token.take(a), "první vezme")
	assert_true(token.take(a), "držitel znovu")
	assert_true(not token.take(b), "druhá čeká")
	assert_true(not token.is_free_for(b))
	assert_eq(token.holder(), a)


## Pravidla 27 a 29: uvolnit smí jen držitel (prošel, vyhozen ven, chytil hráče); zánik držitele uvolní sám.
func test_token_release() -> void:
	var token := ChokeToken.new()
	var a := RefCounted.new()
	var b := RefCounted.new()
	token.take(a)
	token.release(b)
	assert_eq(token.holder(), a, "cizí neuvolní")
	token.release(a)
	assert_eq(token.holder(), null, "držitel uvolní")
	assert_true(token.take(b), "další projde")
	b = null
	assert_eq(token.holder(), null, "zaniklý držitel token uvolní")
	assert_true(token.take(a))


## Pravidlo 27: „v otvoru“ = do `depth` od roviny otvoru (obě strany) a do půlky šířky od osy.
func test_in_zone() -> void:
	var c := Vector3(2.0, 0.0, 5.0)
	var n := Vector3(0.0, 0.0, 1.0)
	assert_true(ChokeToken.in_zone(c, c, n, 0.5, 1.0), "střed")
	assert_true(ChokeToken.in_zone(c + Vector3(0.4, 0.0, -0.9), c, n, 0.5, 1.0), "uvnitř u kraje")
	assert_true(ChokeToken.in_zone(c + Vector3(-0.4, 1.0, 0.9), c, n, 0.5, 1.0), "venku, výška nerozhoduje")
	assert_true(not ChokeToken.in_zone(c + Vector3(0.0, 0.0, 1.2), c, n, 0.5, 1.0), "za hloubkou")
	assert_true(not ChokeToken.in_zone(c + Vector3(0.7, 0.0, 0.0), c, n, 0.5, 1.0), "vedle otvoru ve zdi")
	var n2 := Vector3(1.0, 0.0, 0.0)
	assert_true(ChokeToken.in_zone(c + Vector3(0.9, 0.0, 0.4), c, n2, 0.5, 1.0), "otočený otvor")
	assert_true(not ChokeToken.in_zone(c + Vector3(0.4, 0.0, 0.9), c, n2, 0.5, 1.0))


## Pravidlo 27: zombie míří otvorem, když lomená čára její cesty (poloha, další body) protne rovinu
## otvoru v jeho šířce. Podél zdi ani jiným otvorem ve stejné zdi ne.
func test_path_crosses_opening() -> void:
	var c := Vector3(0.0, 0.0, 0.0)
	var n := Vector3(0.0, 0.0, 1.0)
	assert_true(ChokeToken.crosses([Vector3(0.2, 0.0, 1.3), Vector3(0.0, 0.0, -2.0)], c, n, 0.5), "rovně")
	assert_true(not ChokeToken.crosses([Vector3(0.2, 0.0, 1.3), Vector3(3.0, 0.0, 1.0)], c, n, 0.5), "podél")
	assert_true(not ChokeToken.crosses([Vector3(3.0, 0.0, 1.0), Vector3(3.0, 0.0, -1.0)], c, n, 0.5),
		"jiný otvor ve stejné zdi")
	assert_true(ChokeToken.crosses([Vector3(2.0, 0.0, 1.0), Vector3(0.3, 0.0, 0.4), Vector3(-0.3, 0.0, -1.0)],
		c, n, 0.5), "až druhým úsekem")
	assert_true(not ChokeToken.crosses([Vector3(0.0, 0.0, 1.0)], c, n, 0.5), "jeden bod")
	assert_true(not ChokeToken.crosses([Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 0.0)], c, n, 0.5),
		"dojde do roviny, neprojde")


## Pravidla 27 a 29: token potřebuje zombie v otvoru, nebo blízko před ním s cestou skrz. Kdo ho potřebuje
## a nedostal, čeká, jen ne uprostřed otvoru (zastavení ve dveřích by je ucpalo navždy). Chycení hráče
## otvor opouští: token nepotřebuje, ani když v otvoru stojí.
func test_gate_decision() -> void:
	var approach := 1.4
	assert_eq(ChokeToken.needs(true, 0.3, approach, false, false), true, "v otvoru")
	assert_eq(ChokeToken.needs(false, 1.2, approach, true, false), true, "před otvorem s cestou skrz")
	assert_eq(ChokeToken.needs(false, 1.2, approach, false, false), false, "před otvorem, jde jinam")
	assert_eq(ChokeToken.needs(false, 2.0, approach, true, false), false, "ještě daleko")
	assert_eq(ChokeToken.needs(true, 0.3, approach, true, true), false, "drží hráče")
	assert_eq(ChokeToken.gate(false, false, false), ChokeToken.Gate.FREE)
	assert_eq(ChokeToken.gate(true, true, false), ChokeToken.Gate.HOLD)
	assert_eq(ChokeToken.gate(true, false, false), ChokeToken.Gate.WAIT, "druhá čeká za ní")
	assert_eq(ChokeToken.gate(true, false, true), ChokeToken.Gate.FREE, "v otvoru se nezastaví")
