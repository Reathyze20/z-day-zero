extends "res://tests/test_case.gd"
## Změny budov proti seedu (Interiéry, pravidlo 46): „zahodit, vytvořit, stejný stav“.

const Plan := preload("res://scripts/building/building_plan.gd")
const BuildingDiff := preload("res://scripts/building/building_diff.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const InteriorScript := preload("res://scenes/building/interior.gd")


func _plan() -> Dictionary:
	var fp := PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 9), Vector2(0, 9)])
	return Plan.make(fp, 2, [[Vector2(6, 9), Vector2(0, 1)]], "rodinny_dum", 3, "b")


func test_diff_round_trip() -> void:
	var diff := BuildingDiff.new()
	assert_true(not diff.has_door("b:0:d0"), "prázdný")
	diff.record("b:0:d0", DoorLogic.State.OPEN, true, 0.0)
	diff.record("b:1:d2", DoorLogic.State.LOCKED, false, 1.5)
	var copy := BuildingDiff.new()
	copy.from_dict(diff.to_dict())
	assert_eq(copy.door_count(), 2, "dva záznamy")
	assert_eq(int(copy.door("b:0:d0")["state"]), DoorLogic.State.OPEN, "stav")
	assert_true(bool(copy.door("b:0:d0")["pried"]), "vypáčené")
	assert_almost_eq(float(copy.door("b:1:d2")["progress"]), 1.5, 0.0001, "postup páčení")


## Nový interiér bere stav dveří z rozdílu, jinak ze seedu (stejný jako předtím).
func test_new_interior_restores_doors() -> void:
	var plan := _plan()
	var diff := BuildingDiff.new()
	var first: Node3D = InteriorScript.new()
	first.call("setup", plan, 3, diff)
	var did := Plan.door_id(plan, 0, 0)
	var kind := int(plan["doors"][0]["kind"])
	var seeded: Dictionary = first.call("initial_door", did, kind)
	assert_eq(int(seeded["state"]), Plan.door_state(3, "b", did, kind, "rodinny_dum"), "bez rozdílu = seed")
	first.free()
	diff.record(did, DoorLogic.State.LOCKED, false, 2.25)
	var second: Node3D = InteriorScript.new()
	second.call("setup", plan, 3, diff)
	var restored: Dictionary = second.call("initial_door", did, kind)
	assert_eq(int(restored["state"]), DoorLogic.State.LOCKED, "stav z rozdílu")
	assert_almost_eq(float(restored["progress"]), 2.25, 0.0001, "postup páčení z rozdílu")
	var other := Plan.door_id(plan, 1, 1)
	var other_kind := int(plan["doors"][1]["kind"])
	assert_eq(int(second.call("initial_door", other, other_kind)["state"]),
		Plan.door_state(3, "b", other, other_kind, "rodinny_dum"), "ostatní dveře ze seedu")
	second.free()


## Pilot ve městě, pravidlo 10: prohledaný kontejner a položené předměty přežijí zánik interiéru i uložení.
func test_container_and_dropped_items_round_trip() -> void:
	var diff := BuildingDiff.new()
	assert_true(not diff.has_container("b:0:r1:0"), "prázdný")
	diff.record_container("b:0:r1:0", 2, ["res://data/items/prkna.tres"])
	var dropped: Array[Dictionary] = [{"path": "res://data/items/hammer.tres", "pos": Vector3(1.0, 3.0, 2.0),
		"yaw": 0.5, "hits": 1}]
	diff.record_items("b", dropped)
	var copy := BuildingDiff.new()
	copy.from_dict(diff.to_dict())
	assert_eq(int(copy.container("b:0:r1:0")["state"]), 2, "stav kontejneru")
	assert_eq(copy.container("b:0:r1:0")["items"], ["res://data/items/prkna.tres"], "co v něm zbylo")
	var back := copy.take_items("b")
	assert_eq(back.size(), 1, "jeden předmět")
	assert_eq(String(back[0]["path"]), "res://data/items/hammer.tres", "který")
	assert_vec_almost_eq(back[0]["pos"], Vector3(1.0, 3.0, 2.0), 0.0001, "kde ležel")
	assert_almost_eq(float(back[0]["yaw"]), 0.5, 0.0001, "natočení")
	assert_eq(copy.take_items("b").size(), 0, "vrácené předměty se z rozdílu vyberou")
	assert_eq(copy.take_items("jina").size(), 0, "jiná budova nic")
