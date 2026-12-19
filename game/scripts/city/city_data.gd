extends RefCounted
## Soubor města (0.0.4b, docs/design/mesto.md, sekce 3): `game/data/cities/<mesto>.city.json.gz`
## z `tools/prepare_city.py`. Čistá logika: načtení, polygony a dotazy na obdélník.
## Souřadnice: metry od středu města, +x východ, +y jih (= Godot x, z).

const FORMAT: int = 1
## Strop rozbaleného souboru (Dobříš má ~1,5 MB).
const MAX_SIZE: int = 64 * 1024 * 1024


## Data města z bajtů (gzip nebo čistý JSON); neplatný soubor nebo jiný formát = {}.
static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	var raw := bytes
	if bytes.size() >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b:
		raw = bytes.decompress_dynamic(MAX_SIZE, FileAccess.COMPRESSION_GZIP)
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK:
		return {}
	var data: Variant = json.data
	if not data is Dictionary or int((data as Dictionary).get("format", 0)) != FORMAT:
		return {}
	return data


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return parse_bytes(FileAccess.get_file_as_bytes(path))


## [x, y, x, y, …] → body.
static func pts_of(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(flat.size() / 2)
	for i in out.size():
		out[i] = Vector2(float(flat[2 * i]), float(flat[2 * i + 1]))
	return out


static func ring_of(building: Dictionary) -> PackedVector2Array:
	return pts_of(building["ring"])


## Těžiště plochy mnohoúhelníku (u degenerovaného průměr vrcholů).
static func centroid(ring: PackedVector2Array) -> Vector2:
	var a := 0.0
	var c := Vector2.ZERO
	var n := ring.size()
	for i in n:
		var p := ring[i]
		var q := ring[(i + 1) % n]
		var cross := p.x * q.y - q.x * p.y
		a += cross
		c += (p + q) * cross
	if absf(a) < 1e-9:
		var s := Vector2.ZERO
		for p in ring:
			s += p
		return s / maxf(n, 1)
	return c / (3.0 * a)


## Indexy budov, jejichž těžiště leží v obdélníku (pravidlo 15), vzestupně. Hledá jen v dotčených dlaždicích.
static func buildings_in_rect(city: Dictionary, rect: Rect2) -> PackedInt32Array:
	var tile := float(city.get("tile", 100.0))
	var tiles: Dictionary = city.get("tiles", {})
	var buildings: Array = city.get("buildings", [])
	var out := PackedInt32Array()
	for tx in range(floori(rect.position.x / tile), floori(rect.end.x / tile) + 1):
		for ty in range(floori(rect.position.y / tile), floori(rect.end.y / tile) + 1):
			for idx: Variant in tiles.get("%d,%d" % [tx, ty], []):
				var i := int(idx)
				if rect.has_point(centroid(ring_of(buildings[i]))):
					out.append(i)
	out.sort()
	return out


## Platné středy výřezu ze souboru (pravidla 10, 11).
static func centers(city: Dictionary) -> PackedVector2Array:
	return pts_of(city.get("centers", []))


## Středy, které sken (`<mesto>.centers.json` z `tests/city_scan.gd`) označil OK (pravidlo 38).
## Bez skenu, nebo když neprošel žádný, všechny platné středy.
static func ok_centers(city: Dictionary, scan: Dictionary) -> PackedVector2Array:
	var all := centers(city)
	var ok := {}
	for c: Dictionary in scan.get("centers", []):
		if String(c.get("verdict", "")) == "OK":
			ok[Vector2(float(c["x"]), float(c["y"]))] = true
	var out := PackedVector2Array()
	for c in all:
		if ok.has(c):
			out.append(c)
	return out if not out.is_empty() else all


## Sken středů vedle souboru města (`dobris.city.json.gz` → `dobris.centers.json`); chybí = {}.
static func load_scan(city_path: String) -> Dictionary:
	var path := city_path.get_base_dir().path_join(city_path.get_file().get_slice(".", 0) + ".centers.json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Prvky (ulice, bariéry, plochy), jejichž obálka bodů pod klíčem `key` zasahuje do obdélníku.
static func items_in_rect(items: Array, key: String, rect: Rect2) -> Array:
	var out: Array = []
	for item: Dictionary in items:
		var pts := pts_of(item[key])
		if pts.is_empty():
			continue
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		if box.intersects(rect, true):
			out.append(item)
	return out
