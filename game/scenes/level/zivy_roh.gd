extends ZombieArena
## Scénář F6 „Živý roh“ (0.0.11, docs/design/zivy_svet.md, nejlevnější test): aréna s budovou, jejíž roh
## hráč obíhá, a hlouček 6 zombií jižně od ní. Hráč je rozhoní a vede kolem rohu; pády o zeď, zakopnutí
## a odstrčení jdou do záznamu pokusu (souhrn `export_runs --analyze`). Za plotem na severovýchodě je místo
## pro psa a u rohu stojí auto s alarmem (markery `CarSpot`, `DogSpot` ve scéně, postaví je `WorldSpots`;
## auto podél východní zdi těsně za rohem, ať ho pád o roh spustí). Greybox: kvádry ze základní arény (`_add_box`), navmesh se peče z obvodu a budovy,
## plot ne (zombie ho přeleze). F4 načte scénu znovu.

## [střed X, střed Z, šířka X, hloubka Z, výška] jako `ZombieArena.WALLS`.
const CORNER_WALLS: Array = [
	# Obvod.
	[0.0, -HALF - 0.25, 2.0 * HALF + 1.0, 0.5, WALL_HEIGHT],
	[0.0, HALF + 0.25, 2.0 * HALF + 1.0, 0.5, WALL_HEIGHT],
	[-HALF - 0.25, 0.0, 0.5, 2.0 * HALF + 1.0, WALL_HEIGHT],
	[HALF + 0.25, 0.0, 0.5, 2.0 * HALF + 1.0, WALL_HEIGHT],
	# Budova (x -10 .. 0, z -10 .. 0): jihovýchodní roh v [0, 0] je ten, kolem kterého se běhá.
	[-5.0, -5.0, 10.0, 10.0, 6.0],
]
## Nízký plot (přelezitelný, pravidlo 52) mezi hřištěm a místem psa: pád z plotu se počítá zvlášť.
const FENCE: Array = [10.5, -6.0, 9.0, 0.2, 0.9]
## Body zájmu pro bloudění: kolem rohu, ať hlouček drží u budovy.
const CORNER_POIS: Array = [
	[-5.0, 3.0, "open"], [2.0, 2.0, "corner"], [2.0, -5.0, "open"], [-3.0, 6.0, "open"],
]
const PLAYER_START := Vector3(8.0, 0.1, 9.0)
const WorldSpots := preload("res://scenes/world/world_spots.gd")

## Místa auta s alarmem a psa (sourozenci arény ve scéně).
@export var car_spot: Marker3D
@export var dog_spot: Marker3D


func _ready() -> void:
	super()
	_start.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event.is_action_pressed("scenario_restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("debug_spawn_zombie"):
		spawn_debug_zombie()


## Obvod, budova a plot; navmesh bez plotu. Body zájmu vlastní (`CORNER_POIS`).
func build() -> void:
	if _built:
		return
	_built = true
	_region = NavigationRegion3D.new()
	_region.name = "NavigationRegion"
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.5
	nav.agent_height = 1.75
	nav.cell_size = 0.25
	nav.cell_height = 0.25
	add_child(_region)
	var source := NavigationMeshSourceGeometryData3D.new()
	_add_box("Ground", Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), Color(0.36, 0.42, 0.30), WORLD_LAYER, source)
	for i in CORNER_WALLS.size():
		var w: Array = CORNER_WALLS[i]
		_add_box("Wall%d" % i, Vector3(w[0], w[4] * 0.5, w[1]), Vector3(w[2], w[4], w[3]),
			Color(0.55, 0.55, 0.57), WORLD_LAYER | WALL_LAYER | ACOUSTIC_LAYER, source)
	var size := Vector3(FENCE[2], FENCE[4], FENCE[3])
	var fence: StaticBody3D = VaultableScript.new()
	fence.set("size", size)
	_add_box("Fence", Vector3(FENCE[0], FENCE[4] * 0.5, FENCE[1]), size, Color(0.48, 0.38, 0.26), WORLD_LAYER,
		null, fence)
	_spawn_spots(source)
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	_region.navigation_mesh = nav
	for i in CORNER_POIS.size():
		var poi: Array = CORNER_POIS[i]
		var marker := Marker3D.new()
		marker.name = "Poi%d" % i
		marker.position = Vector3(poi[0], 0.0, poi[1])
		marker.set_meta("poi_type", String(poi[2]))
		marker.add_to_group("wander_poi")
		add_child(marker)


## Auto s alarmem a pes (0.0.11 D) z markerů `CarSpot` a `DogSpot`. Auto má vlastní kvádr, jeho půdorys
## jde do navmeshe, ať ho zombie obcházejí.
func _spawn_spots(source: NavigationMeshSourceGeometryData3D) -> void:
	var spots := WorldSpots.spawn(self, {
		"alarm": [{"pos": Vector2(car_spot.position.x, car_spot.position.z), "yaw": car_spot.rotation.y}],
		"dog": [{"pos": Vector2(dog_spot.position.x, dog_spot.position.z), "yaw": dog_spot.rotation.y}],
	}, true)
	var car := spots[0] as AlarmCar
	var box := BoxMesh.new()
	box.size = car.size
	source.add_faces(box.get_faces(), Transform3D(Basis(Vector3.UP, car_spot.rotation.y),
		car_spot.position + Vector3.UP * car.size.y * 0.5))


## Kvádry úrovně pro mapu záznamu pokusů.
func level_walls() -> Array:
	return CORNER_WALLS + [FENCE]


## Hráč na start a začátek pokusu (bez něj `analyze_runs` události scény zahodí).
func _start() -> void:
	for node in Actors.players(get_tree()):
		var pl := node as Player
		if pl != null:
			pl.reset_to(PLAYER_START)
	Events.attempt_started.emit(1, false)
	print("[scénář] Živý roh: hlouček 6 zombií jižně od budovy, veď je kolem rohu [0, 0]")
