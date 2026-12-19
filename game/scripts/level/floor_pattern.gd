extends RefCounted
## Vzor na zemi, ve kterém jde rychlost vidět (Tělo a útěk, pravidlo 74): dlaždice 1 × 1 m ve dvou
## blízkých šedých a sloupky podél okrajů. Greybox, žádný model. Čistá logika + stavba uzlů.

## Barvy z `art/palette/palette.json` (hra paletu za běhu nečte): `beton_svetly` a `beton`.
const BETON_SVETLY := Color("#c9c6bd")
const BETON := Color("#a8a59c")
## Sloupek: kvádr 0,15 × 1 × 0,15 m po 6 m, střed `POST_INSET` m od vnitřní hrany zdi.
const POST_SIZE := Vector3(0.15, 1.0, 0.15)
const POST_SPACING: float = 6.0
const POST_INSET: float = 0.3
## Dlaždice leží těsně nad zemí, ať nebliká se zemí arény.
const TILE_LIFT: float = 0.005


## Textura 2 × 2 px: šachovnice `a` (diagonála) a `b`. S filtrem nearest a `uv_scale` = 1 px na metr.
static func checker_image(a: Color, b: Color) -> Image:
	var img := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, a)
	img.set_pixel(1, 1, a)
	img.set_pixel(1, 0, b)
	img.set_pixel(0, 1, b)
	return img


## Opakování textury 2 × 2 px přes plochu `size` m, aby dlaždice měla 1 × 1 m.
static func uv_scale(size: Vector2) -> Vector3:
	return Vector3(size.x * 0.5, size.y * 0.5, 1.0)


## Středy sloupků (y = 0) podél čtyř okrajů čtverce s poloviční stranou `half` m, po `spacing` m,
## `inset` m dovnitř od okraje.
static func post_positions(half: float, spacing: float, inset: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var edge := half - inset
	var k := -floori(half / spacing)
	while k * spacing < half:
		var a := k * spacing
		if absf(a) < half:
			out.append(Vector3(a, 0.0, -edge))
			out.append(Vector3(a, 0.0, edge))
			out.append(Vector3(-edge, 0.0, a))
			out.append(Vector3(edge, 0.0, a))
		k += 1
	return out


## Postaví pod `parent` dlaždicovou plochu `size` m se středem `center` (jen vzhled, bez kolize)
## a sloupky po okrajích čtverce s poloviční stranou `half` m (kolize ve vrstvě `layer`).
static func build(parent: Node3D, center: Vector3, size: Vector2, half: float, layer: int) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(checker_image(BETON_SVETLY, BETON))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = uv_scale(size)
	mat.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = size
	var tiles := MeshInstance3D.new()
	tiles.name = "FloorTiles"
	tiles.mesh = plane
	tiles.material_override = mat
	tiles.position = center + Vector3(0.0, TILE_LIFT, 0.0)
	parent.add_child(tiles)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color.WHITE
	post_mat.roughness = 1.0
	var i := 0
	for p in post_positions(half, POST_SPACING, POST_INSET):
		var body := StaticBody3D.new()
		body.name = "Post%d" % i
		body.collision_layer = layer
		body.position = center + p + Vector3(0.0, POST_SIZE.y * 0.5, 0.0)
		var box := BoxMesh.new()
		box.size = POST_SIZE
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = post_mat
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = POST_SIZE
		shape.shape = bs
		body.add_child(mi)
		body.add_child(shape)
		parent.add_child(body)
		i += 1
