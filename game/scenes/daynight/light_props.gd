class_name LightProps
extends RefCounted
## Greybox světelné rekvizity 0.0.8 (den_noc.md pravidla 27 a 29): pouliční lampa s kalužkou, okno s vypínačem,
## podložka s baterkou. Žádné reálné světlo, jen emisní plochy; modely jsou kvádry (žádná finální grafika).

const POOL_COLOR := Color(1.0, 0.85, 0.55, 0.25)


static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Lampa: tenký sloup, svítící hlavice a plochý disk kaluže (osvětlená oblast, nelákají). Vrací kořen ve skupině
## `light_source` s meta `light_radius`.
static func make_lamp(pos: Vector3, pool_radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Lampa"
	root.position = pos
	root.add_to_group("light_source")
	root.set_meta("light_radius", pool_radius)
	root.set_meta("lures", false)
	var pole := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.15, 4.5, 0.15)
	pole.mesh = pm
	pole.position = Vector3(0.0, 2.25, 0.0)
	pole.material_override = _emissive(Color(0.25, 0.25, 0.28), 0.0)
	root.add_child(pole)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.6, 0.25, 0.6)
	head.mesh = hm
	head.position = Vector3(0.0, 4.5, 0.0)
	head.material_override = _emissive(Color(1.0, 0.85, 0.55), 3.0)
	root.add_child(head)
	var pool := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = pool_radius
	dm.bottom_radius = pool_radius
	dm.height = 0.02
	dm.radial_segments = 24
	pool.mesh = dm
	pool.position = Vector3(0.0, 0.04, 0.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = POOL_COLOR
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool.material_override = pmat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool)
	return root


## Podložka s baterkou: kvádr, který zvedne E ve vzdálenosti do 1,5 m (loot z 0.0.6 ho později nahradí).
static func make_pickup(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "BaterkaPredmet"
	root.position = pos
	root.set_script(preload("res://scenes/daynight/flashlight_pickup.gd"))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.12, 0.12)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.1, 0.0)
	mi.material_override = _emissive(Color(1.0, 0.9, 0.3), 1.5)
	root.add_child(mi)
	return root


## Okno domova s vypínačem (E do 2 m): rozsvícené v noci láká s `tune_light_lure_radius_window`.
static func make_window(pos: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.name = "OknoSvetlo"
	root.position = pos
	root.rotation.y = yaw
	root.set_script(preload("res://scenes/daynight/light_window.gd"))
	return root
