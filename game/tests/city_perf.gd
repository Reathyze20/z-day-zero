extends SceneTree
## Měření výkonu města (0.0.4b, krok 1 a brána G3). Není to unit test (runner ho nespouští).
## Spouští se s oknem (FPS potřebuje vykreslování), vsync vypnutý:
##   godot --path game -s res://tests/city_perf.gd -- --ruian=<cesta k mesto.json> [--full] [--seconds=8]
## Krok 1: extruze dnešních dat RÚIAN (art/previews/city/mesto.json) bez Overpass a bez seedu,
## sloučená síť na dlaždici 100 × 100 m, navmesh jen výřezu 400 × 400 m kolem středu.
## Vypíše jeden řádek `[city-perf] {json}`: časy stavby a pečení, paměť, FPS průměr a 1 % low.

const CityMesh := preload("res://scripts/city/city_mesh.gd")

const SLICE: float = 400.0
const TILE: float = 100.0
const FLOOR_HEIGHT: float = 3.0
const FLOORS_BY_TYPE: Dictionary = {
	"rodinny_dum": 2, "bytovy_dum": 4, "bytovy_dum_maly": 3, "panelak": 8,
	"garaz_vedlejsi": 1, "jina": 2, "velka_jina": 2,
}

var _args: Dictionary = {}
var _frames: PackedFloat32Array = []
var _camera: Camera3D
var _t: float = 0.0
var _seconds: float = 8.0
var _result: Dictionary = {}
var _warmup: int = 30


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_seconds = float(_args.get("seconds", "8"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var mem0 := OS.get_static_memory_usage()
	var t0 := Time.get_ticks_usec()
	var text := FileAccess.get_file_as_string(String(_args.get("ruian", "")))
	var data: Dictionary = JSON.parse_string(text)
	var t_parse := Time.get_ticks_usec()
	var full := _args.has("full")
	var root := Node3D.new()
	root.name = "CityPerf"
	get_root().add_child(root)
	_add_environment(root)
	var half := SLICE * 0.5
	var slice := Rect2(-half, -half, SLICE, SLICE)
	var batches: Dictionary = {}
	var nav_src := NavigationMeshSourceGeometryData3D.new()
	var built := 0
	var tris := 0
	for b: Dictionary in data["buildings"]:
		var ring := PackedVector2Array()
		for p: Array in b["ring"]:
			ring.append(Vector2(p[0], p[1]))
		if ring.size() > 3 and ring[0].is_equal_approx(ring[ring.size() - 1]):
			ring.remove_at(ring.size() - 1)
		var c := _centroid(ring)
		var in_slice := slice.has_point(c)
		if not full and not in_slice:
			continue
		var floors: int = int(b.get("podlazi") if b.get("podlazi") != null else FLOORS_BY_TYPE.get(b.get("type", "jina"), 2))
		floors = clampi(floors, 1, 14)
		var key := Vector2i(floori(c.x / TILE), floori(c.y / TILE))
		if not batches.has(key):
			batches[key] = CityMesh.new()
		var batch: CityMesh = batches[key]
		var before := batch.verts.size()
		var shade := 0.45 + 0.1 * float(hash(b.get("kod", 0)) % 5) / 4.0
		batch.add_prism(ring, 0.0, floors * FLOOR_HEIGHT, Color(shade, shade, shade * 1.05), Color(0.35, 0.33, 0.32))
		if in_slice:
			var faces := batch.verts.slice(before)
			nav_src.add_faces(faces, Transform3D.IDENTITY)
		built += 1
	var mat := CityMesh.vertex_color_material()
	for key: Vector2i in batches:
		var batch: CityMesh = batches[key]
		tris += batch.triangle_count()
		var mi := MeshInstance3D.new()
		mi.mesh = batch.to_mesh()
		mi.material_override = mat
		root.add_child(mi)
		if full or slice.intersects(Rect2(Vector2(key) * TILE, Vector2(TILE, TILE))):
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var concave := ConcavePolygonShape3D.new()
			concave.set_faces(batch.verts)
			shape.shape = concave
			body.add_child(shape)
			root.add_child(body)
	var ground := CityMesh.new()
	var g := half + 200.0 if not full else 1600.0
	ground.add_flat(PackedVector2Array([Vector2(-g, -g), Vector2(g, -g), Vector2(g, g), Vector2(-g, g)]), 0.0, Color(0.36, 0.42, 0.30))
	var gmi := MeshInstance3D.new()
	gmi.mesh = ground.to_mesh()
	gmi.material_override = mat
	root.add_child(gmi)
	var t_build := Time.get_ticks_usec()
	# Navmesh jen výřezu: podlaha 400 × 400 m + stěny budov ve výřezu.
	var floor_faces := CityMesh.new()
	floor_faces.add_flat(PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]), 0.0, Color.WHITE)
	nav_src.add_faces(floor_faces.verts, Transform3D.IDENTITY)
	var nav := NavigationMesh.new()
	var cell := float(_args.get("cell", "0.25"))
	nav.cell_size = cell
	nav.agent_radius = ceilf(0.35 / cell - 0.001) * cell
	nav.agent_height = 1.75
	nav.cell_height = 0.25
	NavigationServer3D.bake_from_source_geometry_data(nav, nav_src)
	var t_bake := Time.get_ticks_usec()
	NavigationServer3D.map_set_cell_size(get_root().get_world_3d().navigation_map, cell)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nav
	root.add_child(region)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.far = 300.0 if not full else 3000.0
	root.add_child(_camera)
	_result = {
		"mode": "full" if full else "slice", "buildings": built, "tiles": batches.size(), "triangles": tris,
		"parse_ms": (t_parse - t0) / 1000.0, "build_ms": (t_build - t_parse) / 1000.0,
		"bake_ms": (t_bake - t_build) / 1000.0, "cell": cell, "agent_radius": nav.agent_radius, "nav_polygons": nav.get_polygon_count(),
		"static_mem_mb": (OS.get_static_memory_usage() - mem0) / 1048576.0,
	}
	process_frame.connect(_on_frame)


func _on_frame() -> void:
	var dt := float(get_root().get_process_delta_time())
	if _warmup > 0:
		_warmup -= 1
		return
	_t += dt
	_frames.append(dt)
	# Kamera jako ve hře (pitch 55°, vzdálenost 22 m = nejvzdálenější ladění; celé město 40 m)
	# jede po kružnici přes výřez, ať se vykreslují různé dlaždice.
	var dist := 40.0 if _result["mode"] == "full" else 22.0
	var r := 150.0
	var target := Vector3(cos(_t * 0.3) * r, 0.0, sin(_t * 0.3) * r)
	var pitch := deg_to_rad(55.0)
	var yaw := deg_to_rad(45.0)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	_camera.global_position = target + offset
	_camera.look_at(target)
	if _t >= _seconds:
		var sorted := _frames.duplicate()
		sorted.sort()
		var n := sorted.size()
		var total := 0.0
		for f in sorted:
			total += f
		var worst := maxi(1, n / 100)
		var worst_sum := 0.0
		for i in range(n - worst, n):
			worst_sum += sorted[i]
		_result["frames"] = n
		_result["fps_avg"] = n / total
		_result["fps_1pct_low"] = worst / worst_sum
		_result["draw_calls"] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_result["primitives"] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_result["video_mem_mb"] = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
		_result["static_mem_total_mb"] = OS.get_static_memory_usage() / 1048576.0
		_result["adapter"] = RenderingServer.get_video_adapter_name()
		_result["process_mem_mb"] = _process_memory_mb()
		print("[city-perf] ", JSON.stringify(_result))
		quit(0)


func _add_environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.65, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)


## Pracovní sada celého procesu (MB) podle `tasklist` (jen Windows; jinde -1).
static func _process_memory_mb() -> float:
	if OS.get_name() != "Windows":
		return -1.0
	var out: Array = []
	OS.execute("tasklist", ["/FI", "PID eq %d" % OS.get_process_id(), "/FO", "CSV", "/NH"], out)
	if out.is_empty():
		return -1.0
	var cols := String(out[0]).strip_edges().split("\",\"")
	if cols.size() < 5:
		return -1.0
	var digits := ""
	for ch in cols[4]:
		if ch >= "0" and ch <= "9":
			digits += ch
	return float(digits) / 1024.0 if not digits.is_empty() else -1.0


static func _centroid(ring: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for p in ring:
		s += p
	return s / maxf(1.0, ring.size())
