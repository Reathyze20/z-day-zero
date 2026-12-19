extends "res://tests/test_case.gd"
## Záznam testovacích pokusů (RunRecorder): název souboru a serializace řádků JSON Lines.

const RunRecord := preload("res://scripts/debug/run_record.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const Tuning := preload("res://scripts/debug/tuning.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")
const LiveWorldRecord := preload("res://scenes/debug/run_recorder_live_world.gd")


func test_file_name_is_sortable_date_and_time() -> void:
	var dt := {"year": 2026, "month": 12, "day": 6, "hour": 9, "minute": 3, "second": 7}
	assert_eq(RunRecord.file_name(dt), "2026-12-06_09-03-07.jsonl")


## Režim pohybu ve vzorku: stání s drženým Ctrl je samostatný režim (blízký smysl zombie, BUG-16).
func test_move_mode_names_include_standing_with_ctrl() -> void:
	assert_eq(RunRecord.move_mode(Stamina.Mode.IDLE, false), "stand")
	assert_eq(RunRecord.move_mode(Stamina.Mode.IDLE, true), "stand_sneak")
	assert_eq(RunRecord.move_mode(Stamina.Mode.SNEAK, true), "sneak")
	assert_eq(RunRecord.move_mode(Stamina.Mode.WALK, false), "walk")
	assert_eq(RunRecord.move_mode(Stamina.Mode.SPRINT, false), "sprint")


## Řádek JSON Lines: nejdřív čas, pokus a druh, pak data; čas na setiny s (krátké řádky).
func test_line_starts_with_time_attempt_and_kind() -> void:
	assert_eq(RunRecord.line(12.346, 2, "note", {"text": "zombie mě ztratila"}),
		'{"t":12.35,"a":2,"k":"note","text":"zombie mě ztratila"}')


## Vzorek hráče: pole v pořadí `PLAYER_FIELDS`, pozice a yaw na cm / setiny rad, příznaky 0/1,
## na konci vodorovná rychlost (`vx`, `vz`, m/s) a směr vstupu (`ix`, `iz`) pro tools/feel_curves.py.
func test_player_row_is_compact_and_matches_schema() -> void:
	var row := RunRecord.player_row(1, Vector3(1.234, 0.1, -5.678), 0.5, "walk", 87.46, "crowbar", false, true,
		Vector3(2.345, -9.0, -0.004), Vector3(0.7071, 0.0, -0.7071))
	assert_eq(row, [1, 1.23, -5.68, 0.5, "walk", 87.5, "crowbar", 0, 1, 2.35, 0.0, 0.71, -0.71])
	assert_eq(row.size(), RunRecord.PLAYER_FIELDS.size())
	assert_eq(RunRecord.PLAYER_FIELDS.slice(-4), ["vx", "vz", "ix", "iz"])
	var empty := RunRecord.player_row(2, Vector3.ZERO, 0.0, "stand", 100.0, "", true, false, Vector3.ZERO,
		Vector3.ZERO)
	assert_eq(empty[6], null, "prázdná ruka = null")
	assert_eq(empty[7], 1, "chycen")


## Vzorek zombie: stav jménem, `last_known` a cíl pohybu (null = nemá), nekonečná vzdálenost = null.
func test_zombie_row_handles_missing_target_and_infinite_distance() -> void:
	var row := RunRecord.zombie_row(3, Vector3(2.0, 0.1, 3.456), -1.234, "CHASE", Vector3(4.0, 0.0, 5.0),
		Vector3(4.111, 0.0, 5.0), 72.04, true, 0.4567, 0.0, 2.345)
	assert_eq(row, [3, 2.0, 3.46, -1.23, "CHASE", 4.0, 5.0, 4.11, 5.0, 72.0, 1, 0.46, 0.0, 2.35])
	assert_eq(row.size(), RunRecord.ZOMBIE_FIELDS.size())
	var idle := RunRecord.zombie_row(1, Vector3.ZERO, 0.0, "WANDER", null, null, 100.0, false, 0.0, 0.0, INF)
	assert_eq(idle.slice(5, 9), [null, null, null, null], "bez last_known a cíle")
	assert_eq(idle[13], null, "bez hráče = null, ne inf (neplatné JSON)")


## Zdroj hluku: krok vychází přesně z pozice hráče; ostatní (zásah, rozbití, upuštění) páruje
## RunRecorder se signálem, který následuje ve stejném snímku, jinak „other“.
func test_noise_source_step_comes_from_player_position() -> void:
	var players: Array[Vector3] = [Vector3(1.0, 0.1, 2.0), Vector3(5.0, 0.1, 5.0)]
	assert_eq(RunRecord.noise_source(Vector3(5.0, 0.1, 5.0), players), "step")
	assert_eq(RunRecord.noise_source(Vector3(1.5, 0.1, 2.0), players), "other")
	assert_eq(RunRecord.noise_source(Vector3.ZERO, [] as Array[Vector3]), "other")


## Stabilní id (zombie, hráč) v rámci souboru: první výskyt dostane další číslo od 1, pak stejné.
func test_id_for_assigns_stable_ids_from_one() -> void:
	var ids := {}
	assert_eq(RunRecord.id_for(ids, 9001), 1)
	assert_eq(RunRecord.id_for(ids, 4242), 2)
	assert_eq(RunRecord.id_for(ids, 9001), 1)
	assert_eq(ids.size(), 2)


## Zdi úrovně do hlavičky záznamu (pro mapu v `analyze_runs.py --html`): [cx, cz, š, h] bez výšky.
func test_walls_drop_height_and_round() -> void:
	var walls: Array = [[0.0, -15.25, 31.0, 0.5, 2.5], [6.0, 4.0, 1.0, 1.0, 2.5]]
	assert_eq(RunRecord.walls(walls), [[0.0, -15.25, 31.0, 0.5], [6.0, 4.0, 1.0, 1.0]])
	assert_eq(RunRecord.walls([]), [])


## BUG-24: `opt` místo ternárního `x if c else null` (varování nekompatibilních typů).
func test_opt_returns_value_or_null() -> void:
	assert_eq(RunRecord.opt(true, 1.5), 1.5)
	assert_eq(RunRecord.opt(false, 1.5), null)
	assert_eq(RunRecord.opt(true, "crowbar"), "crowbar")


## Tělo a útěk: běh má v záznamu vlastní text (F2 `[auto]`, analýza pokusů).
func test_move_mode_run() -> void:
	assert_eq(RunRecord.move_mode(Stamina.Mode.RUN, false), "run")


## Pravidlo 58: unavený běh má v záznamu vlastní název.
func test_move_mode_tired_run() -> void:
	assert_eq(RunRecord.move_mode(Stamina.Mode.TIRED_RUN, false), "tired_run")


## Preset v záznamu (tools/feel_curves.py rozliší P1 a P2): `tune` má klíče jako soubory presetů
## (`<jméno uzlu hráče>.tune_*`, od pravidla 102 i `<jméno uzlu boje>.tune_*`) a aktuální hodnoty,
## zaokrouhlené na tisíciny.
func test_feel_tune_uses_preset_keys() -> void:
	var player: Node = (load("res://scenes/player/player.gd") as GDScript).new()
	player.name = "Player"
	player.set("tune_accel", 65.00004)
	var melee: Node = (load("res://scenes/player/melee.gd") as GDScript).new()
	melee.name = "Melee"
	player.set("melee", melee)
	melee.set("tune_followup_window", 0.0)
	var grapple: Node = (load("res://scenes/player/grapple.gd") as GDScript).new()
	grapple.name = "Grapple"
	player.set("grapple", grapple)
	grapple.set("tune_bite_time", 1.6)
	var tune := RunRecord.feel_tune([player])
	assert_eq(tune["Melee.tune_followup_window"], 0.0, "boj (pravidlo 102)")
	assert_eq(tune["Grapple.tune_bite_time"], 1.6, "rvačka (0.0.3e+)")
	var preset := Tuning.parse_preset(FileAccess.get_file_as_string("res://presets/feel_p1.json"))
	# Klíče světa (Door, Zombie: Interiéry) jsou v presetech se stejnou hodnotou, záznam pocitu je nenese.
	var player_keys := preset.keys().filter(func(k: String) -> bool:
		return k.begins_with("Player.") or k.begins_with("Melee.") or k.begins_with("Grapple."))
	assert_eq(tune.keys(), player_keys, "stejné klíče jako presety (uzly hráče)")
	assert_eq(tune["Player.tune_accel"], 65.0)
	assert_eq(tune["Player.tune_vault_buffer"], float(player.get("tune_vault_buffer")))
	assert_eq(RunRecord.preset_fields("feel_p2.json", [player]), {"preset": "feel_p2.json", "tune": tune})
	assert_eq(RunRecord.preset_fields("", [player]), {}, "preset ještě nepoužitý (nebo bez panelu): nic")
	assert_eq(RunRecord.preset_fields("feel_p2.json", []), {"preset": "feel_p2.json"}, "hráči ještě nejsou")
	player.free()
	melee.free()
	grapple.free()


## Pravidlo 89: každý odložený, z bufferu provedený a zahozený stisk má v záznamu vlastní událost
## s časem, řádkem tabulky 67 a zbývajícím zámkem (zahozený kop v pokusu 2 hraní 2026-12-17 čas neměl).
func test_press_fields_name_action_outcome_and_state() -> void:
	assert_eq(RunRecord.press_fields(1, Buf.Action.KICK, Buf.Outcome.DROPPED, Buf.State.ACTION, 0.734),
		{"pid": 1, "act": "kick", "out": "dropped", "st": "action", "lock": 0.73})
	assert_eq(RunRecord.press_fields(2, Buf.Action.VAULT, Buf.Outcome.DEFERRED, Buf.State.AIM, INF),
		{"pid": 2, "act": "vault", "out": "deferred", "st": "aim", "lock": null}, "držený nápřah = zámek neznámý")


func test_flat_distance_and_angle_to_view() -> void:
	assert_almost_eq(RunRecord.flat_distance(Vector3(0, 5, 0), Vector3(3, 0, 4)), 5.0, 0.0001)
	assert_almost_eq(RunRecord.angle_to_view(Vector3.ZERO, 0.0, Vector3(0, 0, -5)), 0.0, 0.01, "před")
	assert_almost_eq(RunRecord.angle_to_view(Vector3.ZERO, 0.0, Vector3(0, 0, 5)), 180.0, 0.01, "za zády")
	assert_almost_eq(RunRecord.angle_to_view(Vector3.ZERO, 0.0, Vector3(5, 0, 0)), 90.0, 0.01, "bokem")
	assert_almost_eq(RunRecord.angle_to_view(Vector3.ZERO, PI * 0.5, Vector3(-5, 0, 0)), 0.0, 0.01, "yaw π/2 míří na −X")


## BUG-45: posluchač Živého světa se odpojí, když záznamník opustí strom (F4), ať nevolá uvolněný uzel.
func test_live_world_listener_disconnects_when_recorder_leaves_tree() -> void:
	var rec := Node.new()
	var source := Node.new()
	var callback := func() -> void: pass
	LiveWorldRecord.link(rec, source.renamed, callback)
	assert_true(source.renamed.is_connected(callback), "napojeno")
	rec.tree_exiting.emit()
	assert_true(not source.renamed.is_connected(callback), "po odchodu záznamníku odpojeno")
	rec.free()
	source.free()
