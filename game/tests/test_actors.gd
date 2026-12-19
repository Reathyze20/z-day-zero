extends "res://tests/test_case.gd"
## Actors: jediné místo, kde se hledají hráči a zombie (docs/architektura.md §6).
## Čistá logika nad poli pozic (uzly ve stromu runner v `_initialize` nemá).


## Nejbližší se měří po zemi (XZ), výška se nepočítá (hráč v patře nad zombie není „blíž“).
func test_nearest_index_by_flat_distance() -> void:
	var at := PackedVector3Array([Vector3(5.0, 0.0, 0.0), Vector3(0.0, 9.0, 2.0), Vector3(-4.0, 0.0, -4.0)])
	assert_eq(Actors.nearest_index(at, Vector3.ZERO), 1, "druhý je po zemi 2 m, výška 9 m se nepočítá")
	assert_eq(Actors.nearest_index(at, Vector3(6.0, 0.0, 0.0)), 0)


## Vzdálenost k nejbližší pozici po zemi, bez pozic INF (stejně jako dřív `minf` přes hráče od INF).
func test_nearest_distance_or_inf() -> void:
	var at := PackedVector3Array([Vector3(3.0, 0.0, 4.0), Vector3(0.0, 5.0, -1.0)])
	assert_almost_eq(Actors.nearest_distance(at, Vector3.ZERO), 1.0)
	assert_eq(Actors.nearest_distance(PackedVector3Array(), Vector3.ZERO), INF, "žádný hráč")


## Shoda vzdálenosti: vyhrává dřívější (pořadí ve skupině, jako dřív ostré `<` ve smyčkách).
## Uzel ve skupině, který není Node3D, má pozici INF a nikdy nevyhraje.
func test_nearest_tie_keeps_order_and_inf_never_wins() -> void:
	var tie := PackedVector3Array([Vector3(0.0, 0.0, 2.0), Vector3(2.0, 0.0, 0.0)])
	assert_eq(Actors.nearest_index(tie, Vector3.ZERO), 0, "shoda: první ve skupině")
	var odd := PackedVector3Array([Vector3.INF, Vector3(1.0, 0.0, 0.0)])
	assert_eq(Actors.nearest_index(odd, Vector3.ZERO), 1)
	assert_eq(Actors.nearest_index(PackedVector3Array([Vector3.INF]), Vector3.ZERO), -1, "jen ne-Node3D")
	assert_eq(Actors.nearest_index(PackedVector3Array(), Vector3.ZERO), -1, "prázdná skupina")
