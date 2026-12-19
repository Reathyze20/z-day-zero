extends "res://scenes/building/interior_street.gd"
## Scénář F6 „Proud padá“ (0.0.9b): testovací byt (`dum1`) v noci, hráč uvnitř, síť zhasne za `BLACKOUT_S` s
## (posledních 8 s bliká). V bytě je závěs v oknech, agregát (greybox `UtilityDirector`), skříň a pár tlačitelných
## věcí, o které se potmě dá zavadit, venku bloudí zombie. Účel: zhasnutí, závěs, agregát a náraz ve tmě
## za minutu, bez hledání ve městě. Bez šíření: výpadek řídí `UtilityDirector.schedule_blackout`.
## F4 scénář načte znovu (nový odpočet).

const SHELF_DATA := "res://data/furniture/skrin.tres"
## Za jak dlouho proud spadne (s); pro rychlé zkoušení se dá přepsat před startem.
const BLACKOUT_S: float = 60.0
const PLAYER_START := Vector3(-21.0, 0.1, -4.2)
## Kam se smí postavit přidaná skříň (první volná místa v bytě, pořadí = priorita).
const EXTRA_SPOTS: Array = [
	Vector2(-24.4, -5.0), Vector2(-18.0, -9.6), Vector2(-23.6, -9.4), Vector2(-17.6, -4.6), Vector2(-21.0, -8.0),
]
const EXTRA_COUNT: int = 3


func _ready() -> void:
	super()
	_add_home_marker()
	_start_scenario.call_deferred()


## Domov pro agregát a stropní světlo (`UtilityDirector` je hledá ve skupině `safe_home`).
func _add_home_marker() -> void:
	var b: Array = BUILDINGS[0]
	var marker := Marker3D.new()
	marker.name = "SafeHome_%s" % b[0]
	var x0: float = b[3]
	var z0: float = b[4]
	var w: float = b[5]
	var d: float = b[6]
	marker.position = Vector3(x0 + w * 0.5, 0.0, z0 + d * 0.5)
	marker.set_meta("rect", Rect2(x0, z0, w, d))
	marker.set_meta("door", Vector2(x0 + w * 0.5, z0 + d))
	marker.add_to_group("safe_home")
	add_child(marker)


func _start_scenario() -> void:
	var day_night := get_tree().get_first_node_in_group("day_night") as DayNight
	if day_night != null:
		day_night.jump_to(DayClock.Phase.NIGHT)
	var utility := get_tree().get_first_node_in_group("utility_director") as UtilityDirector
	if utility != null:
		utility.schedule_blackout(BLACKOUT_S)
	for node in Actors.players(get_tree()):
		var pl := node as Player
		if pl != null:
			pl.reset_to(PLAYER_START)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_place_extra_furniture()
	print("[scénář] Proud padá: byt v noci, výpadek za %d s, závěs (E u okna), agregát (E u kvádru)" % roundi(BLACKOUT_S))


## Pár tlačitelných skříní do bytu na volná místa (kontrola kolizí jako u `_settle_furniture`).
func _place_extra_furniture() -> void:
	var data := load(SHELF_DATA) as ItemData
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(data.size.x + 0.1, data.size.y - 0.1, data.size.z + 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = WORLD_LAYER | WALL_MASK
	var placed := 0
	for spot: Vector2 in EXTRA_SPOTS:
		if placed >= EXTRA_COUNT:
			break
		q.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, data.size.y * 0.5 + 0.05, spot.y))
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var cab := (load(PUSHABLE_SCENE) as PackedScene).instantiate() as Pushable
		cab.name = "ExtraSkrin%d" % placed
		add_child(cab)
		cab.global_position = Vector3(spot.x, 0.0, spot.y)
		cab.home = cab.global_transform
		placed += 1


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event.is_action_pressed("scenario_restart"):
		get_tree().reload_current_scene()
