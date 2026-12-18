class_name RunRecorder
extends Node
## Záznam testovacích pokusů (jen debug build, bez klávesy, nahrává pořád). Jeden soubor na
## spuštění hry: `user://runs/<YYYY-MM-DD_HH-MM-SS>.jsonl`, řádek = vzorek (`k: "s"`, každých
## `tune_record_interval` s) nebo událost z `Events`. Každý řádek má čas `t` (herní s od startu
## záznamu, pauza F2 se nepočítá) a číslo pokusu `a` (hranice dává `TurnScenario`: start, F4, Shift+F4).
## Po každém řádku `flush`, takže pád hry záznam nesmaže. Rozbor: `tools/analyze_runs.py`.

const RunRecord := preload("res://scripts/debug/run_record.gd")
const ZombieBrain := preload("res://scripts/zombie/zombie_brain.gd")
const NeighbourBrain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")
## Paprsek „přes zeď“ u události `glimpse`: výška očí a vrstva zdí jako u zraku zombie.
const GLIMPSE_EYE_HEIGHT: float = ZombieScript.SENSE_HEIGHT
const GLIMPSE_WALL_MASK: int = ZombieScript.WALL_MASK

## Jak často se zapisuje vzorek hráčů, zombií a sousedů, s. Události se zapisují hned.
@export_range(0.05, 1.0, 0.05) var tune_record_interval: float = 0.1
## Kam se zapisuje (smoke běh `tests/run_recorder_smoke.gd` ho přesměruje).
@export var output_dir: String = "user://runs"

## Cesta k souboru tohoto spuštění ("" = nezapisuje se).
var path: String = ""
## Pole navíc do každého řádku `attempt` (bot `tests/bot_runner.gd`: `scenario`, `sid`, `seed`, `rep`).
var attempt_tags: Dictionary = {}
var _file: FileAccess
var _attempt: int = 1
## Herní čas záznamu (součet kroků fyziky), s.
var _clock: float = 0.0
var _since_sample: float = 0.0
var _zombie_ids: Dictionary = {}
var _player_ids: Dictionary = {}
## Hluk bez jasného zdroje čeká do konce snímku na signál, který ho vysvětlí (zásah, rozbití, upuštění).
var _pending_noise: Dictionary = {}
const CHASE_DROP_WINDOW: float = 3.0
const HOME_RADIUS: float = 5.0
## Čas posledního CHASE jakékoli zombie (s záznamu) a nejdál, kam hráč od domova došel (m).
var _last_chase_at: float = -1000.0
var _far_from_home: float = 0.0
var _wounded_with_load: int = 0
## Hráči čekající na reakci na ohlášení výpadu (smysly, pravidlo 24): pid → {zid, t0, move_yaw, view_yaw}.
var _pending_reaction: Dictionary = {}
## Reakce se po tolika s bez změny přestane čekat.
const REACTION_TIMEOUT: float = 3.0
## Změna směru pohybu (°) a pohledu (°), která se počítá za reakci.
const REACTION_MOVE_DEG: float = 30.0
const REACTION_VIEW_DEG: float = 60.0


func _enter_tree() -> void:
	# Připojení už v `_enter_tree`: `TurnScenario` hlásí první pokus ve svém `_ready`.
	if _file != null:
		return
	if not OS.is_debug_build():
		set_physics_process(false)
		queue_free()
		return
	add_to_group("tunable")
	# Hodiny se posunou dřív než ostatní uzly, události ze stejného snímku mají jeho čas.
	process_physics_priority = -100
	if not _open():
		set_physics_process(false)
		return
	_connect_events()


func _exit_tree() -> void:
	if _file == null:
		return
	_flush_noise()
	_write("end", {})
	_file.close()
	_file = null


func _physics_process(delta: float) -> void:
	_clock += delta
	_check_reactions()
	_since_sample += delta
	if _since_sample < tune_record_interval:
		return
	_since_sample = fmod(_since_sample, maxf(tune_record_interval, 0.01))
	_write_sample()


func _open() -> bool:
	DirAccess.make_dir_recursive_absolute(output_dir)
	path = output_dir.path_join(RunRecord.file_name(Time.get_datetime_dict_from_system()))
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("Záznam pokusů: nejde otevřít %s (%s)" % [path, FileAccess.get_open_error()])
		path = ""
		return false
	var parent := get_parent()
	var header := {
		"version": ProjectSettings.get_setting("application/config/version", "?"),
		"scene": parent.scene_file_path if parent != null else "",
		# Zombie volí náhodu přes `randomize()`, záznam proto nese scénu, ne semínko.
		"seed": null,
		"started": Time.get_datetime_string_from_system(),
		"interval": tune_record_interval,
		# Kvádry zdí z konstanty `WALLS` skriptu úrovně, pro mapu v `analyze_runs.py --html`.
		"walls": RunRecord.walls(_level_walls(parent)),
		"player_fields": RunRecord.PLAYER_FIELDS,
		"zombie_fields": RunRecord.ZOMBIE_FIELDS,
	}
	# Hlavička: preset, který panel použije v prvním snímku (hodnoty ještě neplatí, `tune` až v `preset`).
	var panel := get_tree().get_first_node_in_group("tuning_panel")
	header.merge(RunRecord.preset_fields(String(panel.get("preset_name")) if panel != null else "", []))
	_write("run", header)
	return true


## Použitý preset ladicího panelu a hodnoty, které mění (A/B P1 a P2, pro tools/feel_curves.py).
func _preset_fields() -> Dictionary:
	var panel := get_tree().get_first_node_in_group("tuning_panel")
	var preset := String(panel.get("applied_preset")) if panel != null else ""
	return RunRecord.preset_fields(preset, Actors.players(get_tree()))


func _on_tuning_preset_applied(_preset: String) -> void:
	_write("preset", _preset_fields())


func _connect_events() -> void:
	Events.attempt_started.connect(_on_attempt_started)
	Events.tuning_preset_applied.connect(_on_tuning_preset_applied)
	Events.attempt_finished.connect(_on_attempt_finished)
	Events.run_summary.connect(func(data: Dictionary) -> void: _write("summary", data))
	Events.noise_emitted.connect(_on_noise)
	Events.melee_swing_started.connect(_on_swing_started)
	Events.melee_swing_interrupted.connect(_on_swing_interrupted)
	Events.melee_swing.connect(_on_swing)
	Events.zombie_hit.connect(_on_zombie_hit)
	Events.zombie_killed.connect(_on_zombie_killed)
	Events.zombie_lunge_started.connect(_on_zombie_lunge)
	Events.zombie_burst_telegraphed.connect(_on_zombie_burst_telegraphed)
	Events.zombie_burst_started.connect(_on_zombie_burst_started)
	Events.zombie_burst_ended.connect(_on_zombie_burst_ended)
	Events.view_changed.connect(_on_view_changed)
	Events.sound_heard_changed.connect(_on_sound_heard_changed)
	Events.zombie_climbed.connect(_on_zombie_climbed)
	Events.zombie_waypoint_returned.connect(_on_zombie_waypoint_returned)
	Events.player_vaulted.connect(_on_player_vaulted)
	Events.press_resolved.connect(_on_press_resolved)
	Events.item_picked.connect(_on_item_picked)
	Events.item_label_shown.connect(_on_item_label)
	Events.item_dropped.connect(_on_item_dropped)
	Events.item_broken.connect(_on_item_broken)
	Events.player_grabbed.connect(_on_player_grabbed)
	Events.grapple_ended.connect(_on_grapple_ended)
	Events.zombie_state_changed.connect(_on_zombie_state_changed)
	Events.neighbour_state_changed.connect(_on_neighbour_state_changed)
	Events.playtest_note_added.connect(_on_note)
	Events.zombie_glimpsed.connect(_on_zombie_glimpsed)
	Events.zombie_alerted.connect(_on_zombie_alerted)
	# Šíření nákazy (0.0.9a): předzvěst fronty a rytmus intenzity pro G5.
	Events.zone_state_changed.connect(func(zone: StringName, state: int) -> void:
		_write("zone_state", {"zone": String(zone), "state": state}))
	Events.front_started.connect(func(from_zone: StringName, to_zone: StringName) -> void:
		_write("front_started", {"from": String(from_zone), "to": String(to_zone)}))
	Events.front_heard.connect(func() -> void: _write("front_heard_at", {}))
	Events.front_at_street.connect(func() -> void: _write("front_at_street", {}))
	Events.front_passed_player.connect(func() -> void: _write("front_passed", {}))
	# Pravidlo 58 (šíření ve městě): kotva, nejbližší hlava a člen, rezidenti v kruhu podle stavu zóny hráče.
	Events.front_anchor_set.connect(func(a: Vector3) -> void:
		_write("front_anchor", {"x": RunRecord.r2(a.x), "z": RunRecord.r2(a.z)}))
	Events.front_closest.connect(func(head_m: float, member_m: float) -> void:
		_write("front_closest", {"head": RunRecord.opt(head_m != INF, RunRecord.r2(head_m)),
			"member": RunRecord.opt(member_m != INF, RunRecord.r2(member_m))}))
	Events.circle_residents_sampled.connect(func(avg: Dictionary) -> void:
		var out: Dictionary = {}
		for st: int in avg:
			out[str(st)] = RunRecord.r2(float(avg[st]))
		_write("circle_avg", out))
	Events.intensity_sampled.connect(func(value: float, phase: int) -> void:
		_write("intensity", {"i": RunRecord.r2(value), "phase": phase}))
	Events.tension_sampled.connect(func(value: float, aware: int) -> void:
		_write("tension", {"v": RunRecord.r2(value), "aware": aware}))
	Events.broadcast_said.connect(func(text: String) -> void: _write("broadcast", {"text": text}))
	Events.container_search.connect(_on_container_search)
	Events.container_spilled.connect(_on_container_spilled)
	Events.player_drank.connect(_on_player_drank)
	Events.thirst_band_changed.connect(_on_thirst_band)
	Events.player_coughed.connect(_on_player_coughed)
	# Den / noc (0.0.8, pravidlo 32): fáze, baterka a lákání světlem.
	Events.day_phase_changed.connect(func(phase: int) -> void:
		_write("phase_changed", {"phase": DayClock.phase_name(phase), "daylight": RunRecord.r2(Events.daylight)}))
	Events.flashlight_toggled.connect(func(player: Node3D, on: bool, charge: float) -> void:
		_write("light_toggle", {"pid": _player_id(player), "on": on, "charge": RunRecord.r2(charge),
			"n": RunRecord.r2(DayClock.night(Events.daylight))}))
	# Závěs a náraz ve tmě (0.0.9b, pravidlo 46).
	Events.curtain_changed.connect(func(opening_id: String, covered: bool) -> void:
		_write("curtain", {"id": opening_id, "covered": covered,
			"n": RunRecord.r2(DayClock.night(Events.daylight))}))
	Events.dark_bumped.connect(func(player: Node3D, prop: Node3D, angle: float) -> void:
		var pl := player as Player
		_write("dark_bump", {"pid": _player_id(player), "prop": String(prop.name),
			"mode": RunRecord.move_mode(pl.current_mode if pl != null else 0, false),
			"angle": RunRecord.r2(angle)}))
	Events.zombie_lured.connect(func(zombie: Node3D, lure: int, distance: float) -> void:
		_write("lure", {"zid": _zombie_id(zombie), "source": ZombieBrain.lure_name(lure),
			"dist": RunRecord.r2(distance)}))
	# Živý svět, tělo (0.0.11, pravidlo 33): pád o zeď / zakopnutím, zakopnutí o ležící, odstrčení.
	Events.zombie_fell.connect(func(zombie: Node3D, cause: StringName, info: Dictionary) -> void:
		_write("zombie_fell", {"zid": _zombie_id(zombie), "cause": String(cause),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z),
			"speed": RunRecord.r2(float(info.get("speed", 0.0))), "turn": RunRecord.r2(float(info.get("turn", 0.0))),
			"crowd": int(info.get("crowd", 0)), "in_view": bool(info.get("in_view", false))}))
	Events.zombie_body_tripped.connect(func(zombie: Node3D, over: Node3D, fell: bool) -> void:
		_write("zombie_tripped", {"zid": _zombie_id(zombie), "over": _zombie_id(over), "fell": fell,
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))
	Events.zombie_shoved.connect(func(zombie: Node3D, by: Node3D) -> void:
		_write("zombie_shoved", {"zid": _zombie_id(zombie), "by": _zombie_id(by),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))


func _write(kind: String, data: Dictionary) -> void:
	if _file == null:
		return
	_file.store_line(RunRecord.line(_clock, _attempt, kind, data))
	_file.flush()


# --- Vzorek ------------------------------------------------------------------

func _write_sample() -> void:
	var players: Array[Node3D] = []
	var prows: Array = []
	for node in Actors.players(get_tree()):
		var p := node as Player
		if p == null:
			continue
		players.append(p)
		var held := ""
		var swinging := false
		if p.melee != null:
			held = _item_id(p.melee.hand_item())
			# Boj jako volba (pravidlo 104): pole `swinging` = úder drží hráče zpomaleného (po odrazu je volný).
			swinging = p.melee.is_move_slowed()
		prows.append(RunRecord.player_row(_player_id(p), p.global_position, p.facing_yaw,
			RunRecord.move_mode(p.current_mode, p.sneak_held), float(p.stamina_state["value"]), held,
			p.is_grabbed(), swinging, p.velocity, p.input_dir))
	var zrows: Array = []
	var anchors := get_tree().get_nodes_in_group("home")
	if not anchors.is_empty():
		var hp := (anchors[0] as Node3D).global_position
		for p in players:
			_far_from_home = maxf(_far_from_home, Vector2(p.global_position.x - hp.x, p.global_position.z - hp.z).length())
	for node in Actors.zombies(get_tree()):
		var z := node as ZombieScript
		if z == null:
			continue
		if z.state == ZombieBrain.State.CHASE:
			_last_chase_at = _clock
		zrows.append(RunRecord.zombie_row(_zombie_id(z), z.global_position, z.facing_yaw,
			ZombieBrain.State.keys()[z.state], RunRecord.opt(z.has_last_known, z.last_known), z.move_target(),
			z.health, z.sees_target, z.lost_time(), z.search_time_left(), _nearest_distance(z, players)))
	var nb: Array = []
	for node in get_tree().get_nodes_in_group("neighbour"):
		var n := node as Neighbour
		if n != null:
			nb.append(NeighbourBrain.State.keys()[n.state])
	_write("s", {"p": prows, "z": zrows, "nb": nb})


static func _nearest_distance(z: Node3D, players: Array[Node3D]) -> float:
	var best := INF
	for p in players:
		best = minf(best, Vector2(p.global_position.x - z.global_position.x,
			p.global_position.z - z.global_position.z).length())
	return best


func _player_id(player: Node) -> int:
	return RunRecord.id_for(_player_ids, player.get_instance_id()) if player != null else 0


## Id zombie; první výskyt zapíše událost `zombie` se jménem uzlu (F5 zombie = `DebugZombie`).
func _zombie_id(zombie: Node) -> Variant:
	if zombie == null:
		return null
	var known := _zombie_ids.has(zombie.get_instance_id())
	var id := RunRecord.id_for(_zombie_ids, zombie.get_instance_id())
	if not known:
		_write("zombie", {"zid": id, "name": String(zombie.name)})
	return id


static func _item_id(item: Node3D) -> String:
	var pickup := item as PickupItem
	if pickup == null or pickup.data == null:
		return ""
	return String(pickup.data.id)


static func _item_or_null(item: Node3D) -> Variant:
	var id := _item_id(item)
	return RunRecord.opt(not id.is_empty(), id)


# --- Události ------------------------------------------------------------------

func _on_attempt_started(index: int, quick: bool) -> void:
	_flush_noise()
	_attempt = index
	var data := {"quick": quick}
	data.merge(attempt_tags)
	data.merge(_preset_fields())
	_write("attempt", data)
	_far_from_home = 0.0
	_wounded_with_load = 0
	_last_chase_at = -1000.0


## Vlastní událost do záznamu (bot: `bot_end` s důvodem konce pokusu).
func log_event(kind: String, data: Dictionary) -> void:
	_flush_noise()
	_write(kind, data)


func _on_attempt_finished(index: int, outcome: int) -> void:
	_flush_noise()
	_attempt = index
	_write("outcome", {"outcome": NeighbourBrain.Outcome.keys()[outcome]})
	_write_loot_summary()
	# Pohyb a stisky každého hráče za pokus (Tělo a útěk, pravidlo 89).
	for node in Actors.players(get_tree()):
		var rec: Dictionary = (node as Player).metrics_record()
		var move: Dictionary = rec["move"]
		_write("move", {"pid": _player_id(node), "t_run90": RunRecord.r2(float(move["t_run90"])),
			"t_sprint90": RunRecord.r2(float(move["t_sprint90"])),
			"brake_sprint": RunRecord.r2(float(move["brake_sprint"])),
			"t_turn180": RunRecord.r2(float(move["t_turn180"])), "presses": rec["presses"]})


## Krok hráče se pozná podle místa hned; ostatní hluk čeká na signál ve stejném snímku.
func _on_noise(position: Vector3, radius: float, _source: Node) -> void:
	var at: Array[Vector3] = []
	for node in Actors.players(get_tree()):
		at.append((node as Node3D).global_position)
	var src := RunRecord.noise_source(position, at)
	_flush_noise()
	if src == "step":
		_write("noise", {"x": RunRecord.r2(position.x), "z": RunRecord.r2(position.z), "r": RunRecord.r2(radius),
			"src": src})
		return
	_pending_noise = {"x": RunRecord.r2(position.x), "z": RunRecord.r2(position.z), "r": RunRecord.r2(radius),
		"src": src}
	_flush_noise.call_deferred()


## Zapíše čekající hluk; `src` ("hit", "break", "drop") přepíše odhad podle místa.
func _flush_noise(src: String = "") -> void:
	if _pending_noise.is_empty():
		return
	if not src.is_empty():
		_pending_noise["src"] = src
	var data := _pending_noise
	_pending_noise = {}
	_write("noise", data)


func _on_swing_started(player: Node3D, item: Node3D) -> void:
	var fields := {"pid": _player_id(player), "item": _item_or_null(item)}
	# Pravidlo 102: plánované dokročení úderu (m, 0 = žádné).
	var pl := player as Player
	var melee: PlayerMelee = pl.melee if pl != null else null
	if melee != null:
		fields["fu"] = RunRecord.r2(melee.followup_plan)
	_write("swing_start", fields)


func _on_swing_interrupted(player: Node3D, item: Node3D) -> void:
	_write("swing_int", {"pid": _player_id(player), "item": _item_or_null(item)})


func _on_swing(player: Node3D, item: Node3D, target: Node3D, aware: bool, noise: float) -> void:
	if target != null:
		_flush_noise("hit")
	_write("swing", {"pid": _player_id(player), "item": _item_or_null(item), "zid": _zombie_id(target),
		"aware": aware, "noise": RunRecord.r2(noise)})


func _on_zombie_hit(zombie: Node3D, attacker: Node3D, hit: HitInfo) -> void:
	_write("hit", {"zid": _zombie_id(zombie), "pid": _player_id(attacker), "dmg": RunRecord.r2(hit.damage),
		"stagger": RunRecord.r2(hit.stagger_applied), "kb": RunRecord.r2(hit.knockback),
		"energy": RunRecord.r2(hit.energy), "mat": hit.material, "hitstop": RunRecord.r2(hit.hitstop),
		"killed": hit.killed, "x": RunRecord.r2(hit.point.x), "z": RunRecord.r2(hit.point.z),
		# Sekce 12 obrany: reakce zombie, skutečný odhoz (0 bez zapotácení) a účinek rány S.
		"reaction": String(hit.reaction), "knockback_applied": RunRecord.r2(hit.knockback_applied),
		"effect": RunRecord.r2(hit.effect),
		# Kolo 2B (pravidlo 73): zóna (0 nohy, 1 trup, 2 hlava), srazila / podrazila, ležela předtím, kulhání.
		"zone": hit.zone, "down": hit.knocked_down, "was_down": hit.was_down, "limp": RunRecord.r2(hit.limp_after),
		# Sekce 14 (pravidlo 109): zásah kopnutím. Pravidlo 102: ušlé dokročení během úderu (m).
		"kick": hit.kick, "fu": RunRecord.r2(hit.followup)})


func _on_zombie_killed(zombie: Node3D, attacker: Node3D) -> void:
	_write("kill", {"zid": _zombie_id(zombie), "pid": _player_id(attacker),
		"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)})


func _on_zombie_lunge(zombie: Node3D) -> void:
	_write("lunge", {"zid": _zombie_id(zombie)})


## Tělo a útěk (pravidlo 56): ohlášení výpadu a jeho konec (`missed` = výpad nechytil).
## Smysly (pravidlo 24): `burst_telegraph` navíc nese vzdálenost, úhel proti pohledu hráče a zda byla zombie
## v zorném poli a slyšitelná, a spustí měření reakce.
func _on_zombie_burst_telegraphed(zombie: Node3D) -> void:
	_write("burst", {"zid": _zombie_id(zombie)})
	var player := _nearest_player(zombie)
	if player == null:
		return
	var field := player.get_node_or_null("ViewField") as ViewField
	var scape := player.get_node_or_null("SoundScape") as SoundScape
	var d := RunRecord.flat_distance(player.global_position, zombie.global_position)
	var angle := RunRecord.angle_to_view(player.global_position, float(player.get("view_yaw")), zombie.global_position)
	var in_view: bool = field != null and field.is_shown(zombie)
	var audible: bool = scape == null or scape.burst_audible(zombie)
	_write("burst_telegraph", {"zid": _zombie_id(zombie), "pid": _player_id(player), "dist": RunRecord.r2(d),
		"angle": RunRecord.r2(angle), "in_view": int(in_view), "audible": int(audible)})
	var pid := _player_id(player)
	var moving := Vector2(player.get("input_dir").x, player.get("input_dir").z)
	_pending_reaction[pid] = {"zid": _zombie_id(zombie), "t0": _clock, "player": player,
		"move_yaw": RunRecord.opt(moving.length() > 0.3, atan2(-moving.x, -moving.y)),
		"view_yaw": float(player.get("view_yaw"))}


func _on_zombie_burst_started(zombie: Node3D) -> void:
	var player := _nearest_player(zombie)
	var d := RunRecord.flat_distance(player.global_position, zombie.global_position) if player != null else INF
	_write("burst_start", {"zid": _zombie_id(zombie), "pid": _player_id(player),
		"dist": RunRecord.opt(is_finite(d), RunRecord.r2(d))})


## První změna směru pohybu o aspoň 30° nebo pohledu o aspoň 60° po `burst_telegraph` (kritérium 6).
func _check_reactions() -> void:
	for pid in _pending_reaction.keys():
		var rec: Dictionary = _pending_reaction[pid]
		var player := rec["player"] as Node3D
		var dt := _clock - float(rec["t0"])
		if player == null or not is_instance_valid(player) or dt > REACTION_TIMEOUT:
			_pending_reaction.erase(pid)
			continue
		var kind := ""
		var input: Vector3 = player.get("input_dir")
		var moving := Vector2(input.x, input.z)
		if moving.length() > 0.3:
			var now_yaw := atan2(-moving.x, -moving.y)
			if rec["move_yaw"] == null or absf(angle_difference(float(rec["move_yaw"]), now_yaw)) \
					>= deg_to_rad(REACTION_MOVE_DEG):
				kind = "move"
		if kind.is_empty() and absf(angle_difference(float(rec["view_yaw"]), float(player.get("view_yaw")))) \
				>= deg_to_rad(REACTION_VIEW_DEG):
			kind = "view"
		if not kind.is_empty():
			_write("reaction", {"pid": pid, "zid": rec["zid"], "dt": RunRecord.r2(dt), "by": kind})
			_pending_reaction.erase(pid)


func _nearest_player(node: Node3D) -> Node3D:
	return Actors.nearest_player(get_tree(), node.global_position)


## Smysly (pravidlo 24): postava vstoupila do zorného pole hráče, nebo ho opustila.
func _on_view_changed(player: Node3D, character: Node3D, seen: bool, distance: float, angle_deg: float) -> void:
	_write("view_enter" if seen else "view_leave", {"pid": _player_id(player), "zid": _zombie_id(character),
		"dist": RunRecord.r2(distance), "angle": RunRecord.r2(angle_deg)})


## Smysly (pravidlo 24): hráč začal slyšet zdroj, nebo ho přestal slyšet (jen při změně).
func _on_sound_heard_changed(player: Node3D, source: Node3D, kind: StringName, audible: bool, distance: float,
		muffled: bool) -> void:
	_write("heard", {"pid": _player_id(player), "zid": _zombie_id(source), "src": String(kind),
		"audible": int(audible), "dist": RunRecord.r2(distance), "wall": int(muffled)})


func _on_zombie_burst_ended(zombie: Node3D, missed: bool) -> void:
	_write("burst_end", {"zid": _zombie_id(zombie), "missed": missed})


## Pravidlo 56: přelezení zombie (`fell` = spadla) a přeskok hráče (`tired` = unavený).
func _on_zombie_climbed(zombie: Node3D, fell: bool) -> void:
	_write("climb", {"zid": _zombie_id(zombie), "fell": fell})


## Pravidlo 93: návrat k odškrtnutému rohu cesty (metrika bota H1, cíl 0).
func _on_zombie_waypoint_returned(zombie: Node3D, at: Vector3) -> void:
	_write("wp_return", {"zid": _zombie_id(zombie), "x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)})


func _on_player_vaulted(player: Node3D, tired: bool) -> void:
	_write("vault", {"pid": _player_id(player), "tired": tired})


## Pravidlo 89: osud stisku s časem, řádkem tabulky 67 a zbývajícím zámkem (počty za pokus nese `move`).
func _on_press_resolved(player: Node3D, kind: int, outcome: int) -> void:
	var pl := player as Player
	var state: int = pl.buffer_state() if pl != null else -1
	var lock: float = pl.lock_left() if pl != null else 0.0
	_write("press", RunRecord.press_fields(_player_id(player), kind, outcome, state, lock))


## Periferní vidění (periferni_videni.md, pravidlo 25). `wall` = vlastní paprsek záznamu ve vrstvě
## zdí mezi očima zombie a hráče (1 m), nezávislý na kódu zombie: invariant „nikdy přes zeď“.
func _on_zombie_glimpsed(zombie: Node3D, player: Node3D, angle_deg: float, distance: float, speed: float,
		sneaking: bool) -> void:
	var eye := zombie.global_position + Vector3(0.0, GLIMPSE_EYE_HEIGHT, 0.0)
	var target := player.global_position + Vector3(0.0, GLIMPSE_EYE_HEIGHT, 0.0)
	var query := PhysicsRayQueryParameters3D.create(eye, target, GLIMPSE_WALL_MASK)
	var wall := not zombie.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	_write("glimpse", {"zid": _zombie_id(zombie), "pid": _player_id(player), "angle": RunRecord.r2(angle_deg),
		"dist": RunRecord.r2(distance), "speed": RunRecord.r2(speed), "mode": "sneak" if sneaking else "move",
		"wall": wall, "x": RunRecord.r2(player.global_position.x), "z": RunRecord.r2(player.global_position.z)})


## Signál pozornosti (3F, pravidlo 30): zdroj `noise|glimpse|glance` a kam se zombie otáčí.
func _on_zombie_alerted(zombie: Node3D, source: StringName, at: Vector3) -> void:
	_write("alert", {"zid": _zombie_id(zombie), "src": String(source), "x": RunRecord.r2(at.x),
		"z": RunRecord.r2(at.z)})


func _on_item_picked(player: Node3D, item: Node3D) -> void:
	_write("pick", {"pid": _player_id(player), "item": _item_or_null(item)})


func _on_item_label(player: Node3D, text: String) -> void:
	_write("item_label", {"pid": _player_id(player), "text": text})


func _on_item_dropped(player: Node3D, item: Node3D) -> void:
	_flush_noise("drop")
	# Loot (pravidlo 38): `chase` = pustil věc do 3 s po honičce.
	_write("drop", {"pid": _player_id(player), "item": _item_or_null(item),
		"chase": _clock - _last_chase_at <= CHASE_DROP_WINDOW})


# --- Loot a potřeby (0.0.6, pravidlo 38) ----------------------------------------------------------

func _on_container_search(player: Node3D, id: String, kind: StringName, phase: StringName, noise: float) -> void:
	_write("search", {"pid": _player_id(player), "id": id, "kind": String(kind), "phase": String(phase),
		"r": RunRecord.r2(noise)})


func _on_container_spilled(player: Node3D, id: String, kind: StringName, items: Array) -> void:
	_write("spill", {"pid": _player_id(player), "id": id, "kind": String(kind), "items": items})


func _on_player_drank(player: Node3D, source: StringName, amount: float) -> void:
	_write("drink", {"pid": _player_id(player), "src": String(source), "amount": RunRecord.r2(amount)})


func _on_thirst_band(player: Node3D, band: int) -> void:
	_write("thirst", {"pid": _player_id(player), "band": band})


func _on_player_coughed(player: Node3D, noise: float) -> void:
	_write("cough", {"pid": _player_id(player), "r": RunRecord.r2(noise)})


## Souhrn loot pokusu při konci: nasbíraný a přinesený náklad, žízeň, nejdál od domova.
func _write_loot_summary() -> void:
	var home := Vector3.ZERO
	var anchors := get_tree().get_nodes_in_group("home")
	if anchors.is_empty():
		return
	home = (anchors[0] as Node3D).global_position
	for node in Actors.players(get_tree()):
		var p := node as Player
		if p == null:
			continue
		var carried: Array = []
		if p.inventory != null:
			for it: Variant in p.inventory.slots:
				if it != null:
					carried.append(_item_id(it as Node3D))
		var hand: Node3D = p.melee.hand_item() if p.melee != null else null
		if hand != null:
			carried.append(_item_id(hand))
		var home_dist := Vector2(p.global_position.x - home.x, p.global_position.z - home.z).length()
		var at_home: Array = []
		for node2 in get_tree().get_nodes_in_group("item"):
			var it2 := node2 as PickupItem
			if it2 != null and it2.data != null and it2.is_available() and Vector2(it2.global_position.x - home.x,
					it2.global_position.z - home.z).length() <= HOME_RADIUS and it2.has_meta("spilled"):
				at_home.append(String(it2.data.id))
		var rec: Dictionary = p.needs.record() if p.needs != null else {}
		_write("loot", {"pid": _player_id(p), "carried": carried, "home_dist": RunRecord.r2(home_dist),
			"far": RunRecord.r2(_far_from_home), "dropped_home": at_home, "needs": rec,
			"wounded_with_load": _wounded_with_load})


func _on_item_broken(item: Node3D, at: Vector3) -> void:
	_flush_noise("break")
	_write("break", {"item": _item_or_null(item), "x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)})


func _on_player_grabbed(player: Node3D, zombie: Node3D) -> void:
	# Smysly (pravidlo 24): kdy hráč chytající zombii naposledy viděl a slyšel (s, null = nikdy).
	var field := player.get_node_or_null("ViewField") as ViewField
	var scape := player.get_node_or_null("SoundScape") as SoundScape
	var seen_ago := field.seen_ago(zombie) if field != null else INF
	var heard_ago := scape.heard_ago(zombie) if scape != null else INF
	_write("grab", {"pid": _player_id(player), "zid": _zombie_id(zombie),
		"x": RunRecord.r2(player.global_position.x), "z": RunRecord.r2(player.global_position.z),
		"seen_ago": RunRecord.opt(is_finite(seen_ago), RunRecord.r2(seen_ago)),
		"heard_ago": RunRecord.opt(is_finite(heard_ago), RunRecord.r2(heard_ago)),
		"daylight": RunRecord.r2(Events.daylight), "lit": bool(player.get("lit")),
		"concealment": RunRecord.r2(float(player.get("concealment")))})


## Rvačka při chycení (0.0.3e+, pravidlo 28): jeden řádek za rvačku, zapíše se na jejím konci.
## `t0` = čas začátku (hodiny záznamu), `react` = od začátku po první LMB/RMB (null = nic), `method`
## rmb|lmb|combo|none, `item`, `stamina` při začátku, `dur`, `outcome`, `grip` na konci, `hits`,
## `near0` / `near1` = nejbližší další zombie na začátku / konci (m, null = žádná), `second` = druhá zombie.
func _on_grapple_ended(player: Node3D, zombie: Node3D, outcome: int, info: Dictionary) -> void:
	_flush_noise()
	var pl := player as Player
	var melee: PlayerMelee = pl.melee if pl != null else null
	if melee != null and melee.hand_item() != null:
		_wounded_with_load += 1
	var dur := float(info.get("duration", 0.0))
	var react := float(info.get("reaction", -1.0))
	var near0 := float(info.get("near_start", -1.0))
	var near1 := float(info.get("near_end", -1.0))
	var item := String(info.get("item", ""))
	_write("grapple", {"pid": _player_id(player), "zid": _zombie_id(zombie) if zombie != null else null,
		"t0": RunRecord.r2(_clock - dur), "react": RunRecord.opt(react >= 0.0, RunRecord.r2(react)),
		"method": String(info.get("method", "none")), "item": item if item != "" else null,
		"stamina": RunRecord.r2(float(info.get("stamina", 0.0))), "dur": RunRecord.r2(dur),
		"outcome": NeighbourBrain.Outcome.keys()[outcome], "grip": RunRecord.r2(float(info.get("grip", 1.0))),
		"hits": int(info.get("hits", 0)), "near0": RunRecord.opt(near0 >= 0.0, RunRecord.r2(near0)),
		"near1": RunRecord.opt(near1 >= 0.0, RunRecord.r2(near1)), "second": bool(info.get("second_zombie", false))})


func _on_zombie_state_changed(zombie: Node3D, old_state: int, new_state: int, reason: int) -> void:
	var players: Array[Node3D] = []
	for node in Actors.players(get_tree()):
		players.append(node as Node3D)
	var dist := _nearest_distance(zombie, players)
	_write("zstate", {"zid": _zombie_id(zombie), "from": ZombieBrain.State.keys()[old_state],
		"to": ZombieBrain.State.keys()[new_state], "why": ZombieBrain.reason_name(reason),
		"x": RunRecord.r2(zombie.global_position.x),
		"z": RunRecord.r2(zombie.global_position.z), "dist": RunRecord.opt(is_finite(dist), RunRecord.r2(dist))})


func _on_neighbour_state_changed(_neighbour: Node3D, old_state: int, new_state: int) -> void:
	_write("nstate", {"from": NeighbourBrain.State.keys()[old_state], "to": NeighbourBrain.State.keys()[new_state]})


func _on_note(text: String) -> void:
	_write("note", {"text": text})


## Zdi z konstanty `WALLS` skriptu scény nebo jejího přímého potomka (v aréně uzel `Arena`).
## Úroveň s metodou `level_walls()` (aréna, na hřišti i s kryty) má přednost.
func _level_walls(scene: Node) -> Array:
	if scene == null:
		return []
	var candidates: Array[Node] = [scene]
	candidates.append_array(scene.get_children())
	for node in candidates:
		if node is ZombieArena:
			return (node as ZombieArena).level_walls()
		if node is SireniPlocha:
			return (node as SireniPlocha).level_walls()
		var script := node.get_script() as Script
		if script != null and script.get_script_constant_map().has("WALLS"):
			return script.get_script_constant_map()["WALLS"] as Array
	return []
