extends RefCounted
## Čistá logika snímání pro devlog (F12 screenshot, Shift+F12 krátký záznam snímků).
## Výstup jde do `docs/devlog/media/` v repozitáři, ne do `user://`.

const MEDIA_DIR: String = "../docs/devlog/media"
const FRAMES_DIR: String = "_frames"
const RECORD_FPS: int = 10
const RECORD_MAX_SECONDS: float = 8.0
const RECORD_WIDTH: int = 800


## `20261216_143005`, z výsledku `Time.get_datetime_dict_from_system()`.
static func stamp(dt: Dictionary) -> String:
	return "%04d%02d%02d_%02d%02d%02d" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]


## `v0.0.3_zombie_arena_20261216_143005.png`; nepovolené znaky ve jménech scény se zahodí.
static func screenshot_name(version: String, scene: String, dt: Dictionary) -> String:
	return "v%s_%s_%s.png" % [version, safe_part(scene), stamp(dt)]


static func frame_name(index: int) -> String:
	return "frame_%04d.png" % index


static func recording_dir_name(version: String, scene: String, dt: Dictionary) -> String:
	return "v%s_%s_%s" % [version, safe_part(scene), stamp(dt)]


static func max_frames() -> int:
	return int(RECORD_FPS * RECORD_MAX_SECONDS)


static func safe_part(text: String) -> String:
	var out := ""
	for i in text.length():
		var c := text[i]
		out += c if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_" else "_"
	return out if not out.is_empty() else "scene"


## Rozměr snímku pro záznam: zmenšení na `RECORD_WIDTH` se zachováním poměru, nikdy zvětšení.
static func record_size(src: Vector2i) -> Vector2i:
	if src.x <= RECORD_WIDTH or src.x <= 0:
		return src
	var h: int = maxi(int(round(float(src.y) * RECORD_WIDTH / float(src.x))), 1)
	return Vector2i(RECORD_WIDTH, h)
