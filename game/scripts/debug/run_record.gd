extends RefCounted
## Záznam testovacích pokusů (ladicí, jen debug build): čistá logika pro `RunRecorder`.
## Jeden řádek JSON Lines = vzorek (`k: "s"`) nebo událost; rozbor dělá `tools/analyze_runs.py`.

const Stamina := preload("res://scripts/player/stamina.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")
const MoveMetrics := preload("res://scripts/player/move_metrics.gd")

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
## `vx`, `vz` = vodorovná rychlost (m/s), `ix`, `iz` = směr vstupu z kláves vůči kameře (0 = bez vstupu).
const PLAYER_FIELDS: Array[String] = ["id", "x", "z", "yaw", "mode", "stamina", "item", "grabbed", "swinging",
	"vx", "vz", "ix", "iz"]


## Vzorek hráče jako pole podle `PLAYER_FIELDS`. `item` = id předmětu v ruce, "" = prázdné ruce.
static func player_row(id: int, pos: Vector3, yaw: float, mode: String, stamina: float, item: String,
		grabbed: bool, swinging: bool, vel: Vector3, input: Vector3) -> Array:
	return [id, r2(pos.x), r2(pos.z), r2(yaw), mode, roundf(stamina * 10.0) / 10.0,
		opt(not item.is_empty(), item), int(grabbed), int(swinging), r2(vel.x), r2(vel.z), r2(input.x), r2(input.z)]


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


## `tune_*` hráče, které mění presety pro A/B (`game/presets/feel_p*.json`), ve stejném pořadí.
const FEEL_TUNES: Array[String] = ["tune_accel_initial", "tune_accel", "tune_decel", "tune_reverse_accel",
	"tune_input_buffer", "tune_vault_buffer", "tune_lean_max", "tune_view_sense_radius", "tune_view_shade_alpha",
	"tune_view_shade_soft", "tune_view_memory_time", "tune_view_memory_dots", "tune_view_shadow_soft",
	"tune_view_shadow_rate", "tune_sound_cue_radius", "tune_sound_cue_time", "tune_sound_cue_spread",
	"tune_sound_cue_alpha", "tune_walk_speed", "tune_run_speed", "tune_sprint_scheme", "tune_look_back_factor"]


## `tune_*` boje (uzel `Melee` hráče), které mění presety A/B od pravidla 102, ve stejném pořadí.
const FEEL_MELEE_TUNES: Array[String] = ["tune_light_hits", "tune_followup_window", "tune_followup_step",
	"tune_hit_ends_swing", "tune_hit_rebound", "tune_windup_light", "tune_rearm_light",
	"tune_rearm_light_per_inertia", "tune_miss_recovery"]


## `tune_*` rvačky (uzel `Grapple` hráče, 0.0.3e+), v presetech A/B se stejnou hodnotou (rvačka není A/B).
const FEEL_GRAPPLE_TUNES: Array[String] = ["tune_bite_time", "tune_bite_lean", "tune_bite_approach",
	"tune_breakout_time", "tune_breakout_tired_time", "tune_breakout_stamina", "tune_grab_hit_interval",
	"tune_grab_hit_base", "tune_grab_hit_sharp", "tune_grab_hit_stamina", "tune_grab_hit_damage_scale",
	"tune_grab_noise", "tune_grab_noise_interval", "tune_breakfree_knockback", "tune_breakfree_stagger",
	"tune_breakfree_recover", "tune_post_wound_daze", "tune_wounded_speed_mult", "tune_wounded_noise_mult"]


## Aktuální hodnoty `FEEL_TUNES` hráčů, `FEEL_MELEE_TUNES` jejich boje (`player.melee`) a `FEEL_GRAPPLE_TUNES`
## rvačky (`player.grapple`) s klíči jako
## v presetech (`<jméno uzlu>.tune_*`), na tisíciny.
static func feel_tune(players: Array) -> Dictionary:
	var tune := {}
	for player: Node in players:
		for prop in FEEL_TUNES:
			tune["%s.%s" % [player.name, prop]] = roundf(float(player.get(prop)) * 1000.0) / 1000.0
		var melee: Variant = player.get("melee")
		if melee is Node:
			for prop in FEEL_MELEE_TUNES:
				tune["%s.%s" % [(melee as Node).name, prop]] = roundf(float((melee as Node).get(prop)) * 1000.0) / 1000.0
		var grapple: Variant = player.get("grapple")
		if grapple is Node:
			for prop in FEEL_GRAPPLE_TUNES:
				tune["%s.%s" % [(grapple as Node).name, prop]] = roundf(float((grapple as Node).get(prop)) * 1000.0) / 1000.0
	return tune


## Pole presetu do hlavičky `run`, do `attempt` a do události `preset`: jméno souboru presetu ladicího
## panelu a `feel_tune`. Prázdný preset (ještě nepoužitý, nebo panel ve scéně není) = nic, ať
## tools/feel_curves.py nezaloží skupinu z hodnot před použitím presetu; bez hráčů bez `tune`.
static func preset_fields(preset: String, players: Array) -> Dictionary:
	if preset.is_empty():
		return {}
	var fields := {"preset": preset}
	if not players.is_empty():
		fields["tune"] = feel_tune(players)
	return fields


## Událost `press` (pravidlo 89): osud jednoho stisku s časem řádku. `act` = `Buf.ACTION_NAMES`,
## `out` = klíč počitadla (`MoveMetrics.OUTCOME_KEYS`), `st` = řádek tabulky 67 (`Buf.State`) v době
## stisku, `lock` = za kolik s skončí zámek (null = neznámo, držený nápřah).
static func press_fields(pid: int, action: int, outcome: int, state: int, lock_left: float) -> Dictionary:
	var act := Buf.ACTION_NAMES[action] if action >= 0 and action < Buf.ACTION_NAMES.size() else str(action)
	var out := MoveMetrics.OUTCOME_KEYS[outcome] if outcome >= 0 and outcome < MoveMetrics.OUTCOME_KEYS.size() \
		else str(outcome)
	var st := str(Buf.State.keys()[state]).to_lower() if state >= 0 and state < Buf.State.size() else str(state)
	return {"pid": pid, "act": act, "out": out, "st": st, "lock": opt(is_finite(lock_left), r2(lock_left))}


## Vodorovná vzdálenost dvou bodů (m).
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## Úhel (°, 0–180) mezi směrem pohledu `yaw` (0 = do −Z) a směrem z `from` k `to`.
static func angle_to_view(from: Vector3, yaw: float, to: Vector3) -> float:
	var d := Vector2(to.x - from.x, to.z - from.z)
	if d.length() < 0.001:
		return 0.0
	return rad_to_deg(absf(Vector2(-sin(yaw), -cos(yaw)).angle_to(d)))
