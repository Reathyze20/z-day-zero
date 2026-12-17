extends "res://tests/test_case.gd"
## Soubor města (0.0.4b, docs/design/mesto.md, sekce 12): parser a dotaz na obdélník.

const CityData := preload("res://scripts/city/city_data.gd")
const MINI := "res://tests/data/mini.city.json"


static func _mini() -> Dictionary:
	return CityData.load_file(MINI)


func test_parses_plain_and_gzip_bytes_the_same() -> void:
	var raw := FileAccess.get_file_as_bytes(MINI)
	var plain := CityData.parse_bytes(raw)
	var packed := CityData.parse_bytes(raw.compress(FileAccess.COMPRESSION_GZIP))
	assert_eq(plain.get("city"), "mini")
	assert_eq(packed, plain, "gzip i čistý JSON dají stejná data")
	assert_eq(CityData.parse_bytes("{\"format\": 99}".to_utf8_buffer()), {}, "neznámý formát se odmítne")
	assert_eq(CityData.parse_bytes(PackedByteArray([1, 2, 3])), {}, "nesmysl se odmítne")


func test_buildings_in_rect_use_centroid() -> void:
	var city := _mini()
	# Budova w1 (0–10 × 0–8) má těžiště (5, 4); obdélník ji zachytí, i když ji nepokrývá celou.
	assert_eq(CityData.buildings_in_rect(city, Rect2(4, 3, 2, 2)), PackedInt32Array([0]))
	assert_eq(CityData.buildings_in_rect(city, Rect2(-30, -30, 200, 100)), PackedInt32Array([0, 1, 2]))
	assert_eq(CityData.buildings_in_rect(city, Rect2(6, 5, 50, 50)), PackedInt32Array(), "těžiště mimo = nestaví se")
	var ring := CityData.ring_of(city["buildings"][0])
	assert_eq(ring.size(), 4)
	assert_eq(ring[2], Vector2(10, 8))
	assert_eq(CityData.centroid(ring), Vector2(5, 4))


func test_shipped_dobris_file_loads() -> void:
	var city := CityData.load_file("res://data/cities/dobris.city.json.gz")
	assert_eq(city.get("city"), "dobris")
	assert_true((city["buildings"] as Array).size() > 2000, "Dobříš má přes 2 000 budov")
	assert_true(CityData.centers(city).size() > 100, "platné středy výřezu")


func test_lines_and_areas_touching_rect() -> void:
	var city := _mini()
	var r := Rect2(-30, -30, 200, 100)
	assert_eq(CityData.items_in_rect(city["streets"], "pts", r).size(), 1, "pěšina daleko mimo se nevezme")
	assert_eq(CityData.items_in_rect(city["barriers"], "pts", r)[0]["kind"], "fence")
	assert_eq(CityData.items_in_rect(city["areas"], "ring", r).size(), 1)
	# Ulice, která výřez jen protíná (body mimo, úsek přes), se vezme.
	assert_eq(CityData.items_in_rect(city["streets"], "pts", Rect2(50, 10, 10, 20)).size(), 1)


## Pravidlo 38: hra mapuje seedy jen na středy, které `--city-scan` označil OK; bez skenu všechny.
func test_ok_centers_filter_by_scan() -> void:
	var city := {"centers": [0.0, 0.0, 50.0, 0.0, 100.0, 50.0]}
	assert_eq(CityData.ok_centers(city, {}).size(), 3, "bez skenu všechny středy")
	var scan := {"centers": [{"x": 0.0, "y": 0.0, "verdict": "OK"}, {"x": 50.0, "y": 0.0, "verdict": "FAIL"},
		{"x": 100.0, "y": 50.0, "verdict": "OK"}]}
	assert_eq(CityData.ok_centers(city, scan), PackedVector2Array([Vector2(0, 0), Vector2(100, 50)]))
	var none := {"centers": [{"x": 0.0, "y": 0.0, "verdict": "FAIL"}]}
	assert_eq(CityData.ok_centers(city, none).size(), 3, "když neprošel žádný, radši všechny než nic")
