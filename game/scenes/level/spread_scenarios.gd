class_name SpreadScenarios
extends Node
## Scénáře šíření na ploše i ve městě (F6, jen debug build): skok rovnou do situace bez čekání na celou osu.
## 1 = od začátku, 2 = fronta za 60 s, 3 = zóna hráče v chaosu, 4 = zóna hráče je padlá.
## F4 zopakuje naposledy zvolený scénář. Hra se při otevřeném menu pozastaví.
## 8 = evakuace otevřená (0.0.10); s `-- --smoke-evac` ji kouřový test projde až ke konečné obrazovce.
## 9 = hřiště, 0 = aréna (scénáře proměny): od 0.0.12 je pilot hlavní scénou a tyto scény jsou jen tady.

const Model := preload("res://scripts/spread/spread_model.gd")
const Evacuation := preload("res://scenes/level/evacuation.gd")
const Fl := preload("res://scripts/finale/finale_logic.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")

const SMOKE_EVAC_ARG: String = "--smoke-evac"
const SMOKE_EVAC_MARKER: String = "[evac-smoke] ok"
const SMOKE_FRAMES: int = 900
## Hráč ve scénáři evakuace stojí tolik metrů před průchodem (uvnitř výřezu).
const EVAC_APPROACH: float = 6.0

## id, název, zdroj vypuknutí (prázdný = podle seedu).
const LIST: Array = [
	{"id": "start", "name": "Od začátku (náhodný seed)", "source": &""},
	{"id": "fronta60", "name": "Fronta za 60 s: přichází ze západu, hlava je 60 s chůze od tebe", "source": &"z_0_0"},
	{"id": "chaos", "name": "Zóna hráče je v chaosu (zombie v ulicích)", "source": &"z_0_0"},
	{"id": "padla", "name": "Zóna hráče je padlá (tichá, hluk je tu drahý)", "source": &"z_0_0"},
	# Den / noc (0.0.8, pravidlo 8): šíření i hodiny skočí na začátek fáze (hodiny dožene model, `daytime`).
	{"id": "soumrak", "name": "Soumrak (600 s): světlo mizí, fronta vyráží", "source": &"z_0_0", "daytime": DayClock.Phase.DUSK},
	{"id": "noc", "name": "Plná noc (720 s): fronta u hráče, výhled zkrácený", "source": &"z_0_0", "daytime": DayClock.Phase.NIGHT},
	{"id": "svitani", "name": "Svítání (960 s): noc končí", "source": &"z_0_0", "daytime": DayClock.Phase.DAWN},
	# Evakuace (0.0.10, pravidla 27–29): svítání, evakuace hned otevřená, hráč před průchodem.
	{"id": "evakuace", "name": "Evakuace otevřená (svítání): průchod v zátarasu je 6 m před tebou", "source": &"z_0_0",
		"daytime": DayClock.Phase.DAWN},
	# Pilot je hlavní scéna (pilot_ve_meste.md, pravidlo 1): hřiště a aréna jsou dál po ruce (jen debug).
	{"id": "hriste", "name": "Hřiště (aréna s kryty, 3 zombie)", "scene": "res://scenes/level/playground.tscn"},
	{"id": "arena", "name": "Aréna se scénáři proměny (F6 tam má vlastní menu)",
		"scene": "res://scenes/level/zombie_arena.tscn"},
]

@export var director_path: NodePath
@export var level_path: NodePath

var last_index: int = 0
var seed_override: int = 0

var _director: SpreadDirector
var _level: Node
var _layer: CanvasLayer


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_director = get_node_or_null(director_path) as SpreadDirector
	_level = get_node_or_null(level_path)
	_build_ui()
	if SMOKE_EVAC_ARG in OS.get_cmdline_user_args():
		_run_evac_smoke.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_scenarios"):
		_open(not _layer.visible)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("scenario_restart") and not event.is_action_pressed("scenario_quick_restart"):
		apply(last_index)
	elif _layer.visible:
		if event.is_action_pressed("ui_cancel"):
			_open(false)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var index := index_for_key((event as InputEventKey).physical_keycode)
			if index >= 0:
				_open(false)
				apply(index)
				get_viewport().set_input_as_handled()


static func index_for_key(keycode: int) -> int:
	var index := -1
	if keycode >= KEY_1 and keycode <= KEY_9:
		index = keycode - KEY_1
	elif keycode >= KEY_KP_1 and keycode <= KEY_KP_9:
		index = keycode - KEY_KP_1
	elif keycode == KEY_0 or keycode == KEY_KP_0:
		index = 9
	return index if index < LIST.size() else -1


## Nový běh šíření ve scénáři `index`; hráč se vrátí na start úrovně (plocha `PLAYER_START`, město
## `player_start()`, ve „fronta60“ domov `home_position()`). Zdroj `z_0_0` na městě může být zónou startu, ředitel ho pak nahradí (`fit_source`).
func apply(index: int) -> void:
	var sc: Dictionary = LIST[index]
	if sc.has("scene"):
		get_tree().paused = false
		get_tree().change_scene_to_file(String(sc["scene"]))
		return
	last_index = index
	var city := _level as CityLevel
	var start: Vector3 = city.player_start() if city != null else _level.get("PLAYER_START")
	# Fronta za 60 s: hráč doma, fronta jde kolem domova po ulici (sireni.md pravidla 54–55).
	if String(sc["id"]) == "fronta60" and city != null:
		var home: Vector3 = city.home_position()
		if home != Vector3.INF:
			start = home
	for node in Actors.players(get_tree()):
		(node as Player).reset_to(start)
	_director.restart(seed_override, sc["source"])
	match String(sc["id"]):
		"fronta60":
			_director.fast_forward_until_front(60.0)
		"chaos":
			_director.fast_forward_until_state(_director.start_zone, Model.ZoneState.CHAOS)
		"padla":
			_director.fast_forward_until_state(_director.start_zone, Model.ZoneState.FALLEN)
	var day_night := get_tree().get_first_node_in_group("day_night") as DayNight
	if day_night != null:
		if sc.has("daytime"):
			# Šíření se posune na stejný čas jako hodiny (model běží v reálných sekundách, hodiny × rychlost).
			var speed := float(_director.tune_spread_speed)
			var target := DayClock.phase_start(int(sc["daytime"]), DayClock.default_params())
			if day_night.tune_clock_follows_spread == 0:
				speed = 1.0
			_director.fast_forward(maxf(target / maxf(speed, 0.01) - float(_director.model.get("t", 0.0)), 0.0))
			day_night.jump_to(int(sc["daytime"]))
		else:
			day_night.reset_clock()
	if String(sc["id"]) == "evakuace" and not _open_evacuation(EVAC_APPROACH):
		push_warning("Scénář evakuace: výřez nemá průchod")
	print("[scénář %d] %s" % [index + 1, sc["name"]])


## Rychlá cesta k evakuaci: OPEN hned a hráč `distance` m před průchodem (záporná = v mezeře). False bez průchodu.
func _open_evacuation(distance: float) -> bool:
	var evac := get_tree().get_first_node_in_group(Evacuation.GROUP) as Evacuation
	if evac == null:
		return false
	evac.force_open()
	var at: Vector3 = evac.approach_point(distance)
	if at == Vector3.INF:
		return false
	for node in Actors.players(get_tree()):
		(node as Player).reset_to(at)
	return true


## Kouřový test evakuace: počká na výřez, scénář 8, hráč do mezery → výsledek EVACUATED a konečná obrazovka (pauza).
func _run_evac_smoke() -> void:
	var result: Array[int] = [-1]
	Events.attempt_finished.connect(func(_i: int, o: int) -> void: result[0] = o)
	var evac: Evacuation = null
	for i in SMOKE_FRAMES:
		await get_tree().physics_frame
		evac = get_tree().get_first_node_in_group(Evacuation.GROUP) as Evacuation
		if evac != null and not evac.gate.is_empty():
			break
	var index: int = LIST.map(func(sc: Dictionary) -> String: return String(sc["id"])).find("evakuace")
	apply(index)
	if evac == null or evac.state != Fl.EvacState.OPEN or not _open_evacuation(-0.2):
		_smoke_fail("evakuace se neotevřela")
		return
	for i in SMOKE_FRAMES:
		await get_tree().process_frame
		if result[0] == Brain.Outcome.EVACUATED and get_tree().paused:
			print(SMOKE_EVAC_MARKER)
			get_tree().quit()
			return
	_smoke_fail("výsledek %d, pauza %s" % [result[0], get_tree().paused])


func _smoke_fail(why: String) -> void:
	push_error("[evac-smoke] %s" % why)
	get_tree().quit(1)


func _open(value: bool) -> void:
	_layer.visible = value
	get_tree().paused = value


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 96
	_layer.visible = false
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(560, 0)
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Scénáře šíření (F6) – číslo nebo klik, Esc zavře, F4 opakuje"
	box.add_child(title)
	for i in LIST.size():
		var button := Button.new()
		button.text = "%d   %s" % [(i + 1) % 10, LIST[i]["name"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void:
			_open(false)
			apply(i))
		box.add_child(button)
