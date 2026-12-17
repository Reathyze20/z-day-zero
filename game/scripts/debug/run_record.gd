extends RefCounted
## Záznam testovacích pokusů (ladicí, jen debug build): čistá logika pro `RunRecorder`.
## Jeden řádek JSON Lines = vzorek (`k: "s"`) nebo událost; rozbor dělá `tools/analyze_runs.py`.

const Stamina := preload("res://scripts/player/stamina.gd")

## Hluk blíž k hráči než tolik je jeho krok (Player ho vysílá z vlastní pozice), m.
const STEP_MATCH: float = 0.01


## `YYYY-MM-DD_HH-MM-SS.jsonl` (řadí se podle času) ze slovníku `Time.get_datetime_dict_from_system`.
static func file_name(dt: Dictionary) -> String:
	return "%04d-%02d-%02d_%02d-%02d-%02d.jsonl" % [dt["year"], dt["month"], dt["day"], dt["hour"],
		dt["minute"], dt["second"]]


## Režim pohybu hráče (`Stamina.Mode`) jako text; stání s drženým plížením = `stand_sneak`.
static func move_mode(mode: int, sneak_held: bool) -> String:
	match mode:
		Stamina.Mode.SNEAK:
			return "sneak"
		Stamina.Mode.WALK:
			return "walk"
		Stamina.Mode.RUN:
			return "run"
		Stamina.Mode.SPRINT:
			return "sprint"
		Stamina.Mode.TIRED_RUN:
			return "tired_run"
	return "stand_sneak" if sneak_held else "stand"


## Jeden řádek: `{"t": čas s, "a": pokus, "k": druh, ...data}` (pořadí klíčů zachované).
static func line(t: float, attempt: int, kind: String, data: Dictionary) -> String:
	var row := {"t": r2(t), "a": attempt, "k": kind}
	row.merge(data)
	return JSON.stringify(row, "", false)


## Pořadí polí ve vzorku hráče (zapisuje se i do hlavičky souboru, `k: "run"`).
const PLAYER_FIELDS: Array[String] = ["id", "x", "z", "yaw", "mode", "stamina", "item", "grabbed", "swinging"]


## Vzorek hráče jako pole podle `PLAYER_FIELDS`. `item` = id předmětu v ruce, "" = prázdné ruce.
static func player_row(id: int, pos: Vector3, yaw: float, mode: String, stamina: float, item: String,
		grabbed: bool, swinging: bool) -> Array:
	return [id, r2(pos.x), r2(pos.z), r2(yaw), mode, roundf(stamina * 10.0) / 10.0,
		opt(not item.is_empty(), item), int(grabbed), int(swinging)]


## `value`, nebo null (JSON `null`), když chybí. Místo ternárního `x if c else null`, který
## u typovaných hodnot hlásí varování nekompatibilních typů (BUG-24).
static func opt(present: bool, value: Variant) -> Variant:
	if present:
		return value
	return null


## Zaokrouhlení na setiny (cm, setiny s): dělení dá nejbližší double, JSON pak píše „1.23“.
static func r2(value: float) -> float:
	return roundf(value * 100.0) / 100.0


## Pořadí polí ve vzorku zombie. `lk_*` = poslední známá pozice hráče, `tgt_*` = cíl pohybu,
## `sees` = vidí hráče (0/1), `lost` = čas ztráty zraku v CHASE, `search_left` = zbývá hledání,
## `dist` = vodorovná vzdálenost k nejbližšímu hráči.
const ZOMBIE_FIELDS: Array[String] = ["id", "x", "z", "yaw", "state", "lk_x", "lk_z", "tgt_x", "tgt_z", "hp",
	"sees", "lost", "search_left", "dist"]


## Vzorek zombie jako pole podle `ZOMBIE_FIELDS`. `last_known` a `target` jsou Vector3 nebo null.
static func zombie_row(id: int, pos: Vector3, yaw: float, state: String, last_known: Variant, target: Variant,
		health: float, sees: bool, lost: float, search_left: float, dist: float) -> Array:
	var lk: Vector3 = last_known if last_known != null else Vector3.ZERO
	var tg: Vector3 = target if target != null else Vector3.ZERO
	return [id, r2(pos.x), r2(pos.z), r2(yaw), state,
		opt(last_known != null, r2(lk.x)), opt(last_known != null, r2(lk.z)),
		opt(target != null, r2(tg.x)), opt(target != null, r2(tg.z)),
		roundf(health * 10.0) / 10.0, int(sees), r2(lost), r2(search_left),
		opt(is_finite(dist), r2(dist))]


## Zdroj hluku podle místa: „step“, když vychází z pozice některého hráče (kroky), jinak „other“.
static func noise_source(noise_pos: Vector3, player_positions: Array[Vector3]) -> String:
	for p in player_positions:
		if p.distance_squared_to(noise_pos) < STEP_MATCH * STEP_MATCH:
			return "step"
	return "other"


## Stabilní krátké id pro objekt (`get_instance_id()`): první výskyt dostane další číslo od 1.
static func id_for(ids: Dictionary, instance_id: int) -> int:
	if not ids.has(instance_id):
		ids[instance_id] = ids.size() + 1
	return ids[instance_id]


## Zdi úrovně z formátu `[cx, cz, šířka x, hloubka z, výška]` na `[cx, cz, š, h]` (2D mapa).
static func walls(level_walls: Array) -> Array:
	var out: Array = []
	for w: Array in level_walls:
		out.append([r2(w[0]), r2(w[1]), r2(w[2]), r2(w[3])])
	return out
