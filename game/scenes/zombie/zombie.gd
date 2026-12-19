extends CharacterBody3D
## Infikovaný (milník 0.0.3): bloudí, slyší hluk, vidí v kuželu, pronásleduje, hledá
## a chytí hráče. Rozhodování je v ZombieBrain (čisté funkce), tady je jen scéna:
## smysly (paprsky proti zdím), pohyb po navmesh a barva kapsle podle stavu.
## Hráče bere jen přes skupinu `player`, hluk jen přes `Events.noise_emitted`.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const Wander := preload("res://scripts/zombie/wander_logic.gd")
const Turn := preload("res://scripts/neighbour/neighbour_brain.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")
const Types := preload("res://scripts/zombie/zombie_types.gd")
const TypeTuning := preload("res://scenes/zombie/zombie_type_tuning.gd")

## Podstavy procházení (0.0.3b) uvnitř WANDER; automat `next_state` je nezná.
## BACK není samostatný podstav: je to WALK na úseku zpět na předchozí POI.
enum WanderSub { WALK, PAUSE, LOOK, GLANCE }

## Jak dlouho je POI po zaseknutí zablokovaný (pravidlo 25), s.
const POI_BLOCK_TIME: float = 30.0
## Cesta „dojde“ k POI, když její konec leží nejvýš tolik od POI (jinak je nedosažitelný), m.
const POI_REACH_TOLERANCE: float = 0.5
## Předhled po cestě (zaoblení rohů, pravidlo 14), m.
const LOOKAHEAD: float = 0.8
## Pohled je „dosažený“, když se směr pohledu liší od cíle o méně (pravidlo 17), stupně.
const LOOK_REACHED_DEG: float = 5.0
## Rychlost natáčení hlavy (vede před tělem), rad/s.
const HEAD_TURN_SPEED: float = 5.0
## Zastavení za chůze (pravidlo 15), s.
const MIDLEG_STOP_MIN: float = 0.5
const MIDLEG_STOP_MAX: float = 1.5
## Krok vzorkování pozic pro detekci zaseknutí (kruhový buffer), s.
const STUCK_SAMPLE: float = 0.25
## Pod touto rychlostí se ve statistice počítá „stojí“, m/s.
const STAND_SPEED: float = Wander.STAND_SPEED
## Polovina arény pro statistiku sektorů 3 × 3 (aréna 30 × 30 m).
const STATS_ARENA_HALF: float = 15.0
## Odhození po zásahu proběhne plynule za tolik s (pravidlo 19 obrany).
const KNOCKBACK_TIME: float = 0.15
## Náklon `Visual` dozadu při zapotácení (greybox, bez animace), rad.
const STAGGER_TILT: float = 0.35
## Barva mrtvé zombie (pravidlo 22).
const DEAD_COLOR: Color = Color(0.45, 0.45, 0.45)
## Výpad před chycením (BUG-17): předklon `Visual` (rad) a natažení dopředu (m) na konci nápřahu.
const LUNGE_TILT: float = 0.45
const LUNGE_REACH_OUT: float = 0.25

## Fyzikální vrstva zdí (bit 2): paprsek zraku a sluchu se ptá jen na ni.
const WALL_MASK: int = 2
## Výška „očí“ a uší pro paprsky (zdi a překážky jsou vyšší).
const SENSE_HEIGHT: float = 1.0
## Rozhlížení v SEARCH je tolikrát pomalejší než běžné otáčení.
const LOOK_AROUND_FACTOR: float = 0.2

## Pevný domov procházení (BUG-8): úroveň ho nastaví (aréna = střed), jinak je domovem místo startu
## nebo aktivace. Po SEARCH platí dál pravidlo 10 (domov = aktuální pozice). Nejsou to `tune_*`.
@export var fixed_wander_home: bool = false
## Typ zombie (rozhodnutí 2026-12-19): určuje rychlost honičky a výpadu (`ZombieTypes`). Ladí se
## v F1 pod uzlem `Type_<typ>`, společně pro všechny zombie stejného typu. Nový typ: záznam
## v `ZombieTypes.TYPES` a jméno sem do výčtu.
@export_enum("zakladni", "stavbar") var zombie_type: String = "zakladni"
@export var wander_home: Vector3 = Vector3.ZERO
@export_range(0.5, 1.5, 0.05) var tune_wander_speed: float = 1.0
## Dosah domácí oblasti pro procházení (0.0.3b: 20 m, dřív 8).
@export_range(5.0, 40.0, 0.5) var tune_wander_radius: float = 20.0
## Pauza u cíle (0.0.3b po QA, BUG-12: 2,5-4,5 s, dřív 1-3 s; stání ~20-25 % času).
@export_range(0.0, 6.0, 0.1) var tune_wander_pause_min: float = 2.5
@export_range(0.0, 6.0, 0.1) var tune_wander_pause_max: float = 4.5
# Procházení (0.0.3b, docs/design/zombie_prochazeni.md, sekce 4).
@export_range(0.0, 0.5, 0.01) var tune_pace_variation: float = 0.3
@export_range(0.5, 6.0, 0.1) var tune_wander_accel: float = 2.0
@export_range(1.0, 6.0, 0.1) var tune_wander_turn_speed: float = 2.5
@export_range(2.0, 15.0, 0.5) var tune_leg_min: float = 5.0
@export_range(10.0, 50.0, 0.5) var tune_leg_max: float = 25.0
@export_range(1.0, 4.0, 0.1) var tune_poi_gate_bonus: float = 2.0
@export_range(20.0, 300.0, 5.0) var tune_memory_decay: float = 120.0
@export_range(0.0, 1.0, 0.05) var tune_memory_floor: float = 0.1
@export_range(0.0, 1.0, 0.05) var tune_pause_chance: float = 0.9
@export_range(0.0, 0.5, 0.01) var tune_midleg_stop_chance: float = 0.15
@export_range(30.0, 120.0, 1.0) var tune_look_angle: float = 70.0
@export_range(0.0, 80.0, 1.0) var tune_head_turn_max: float = 50.0
@export_range(0.0, 0.4, 0.01) var tune_backtrack_chance: float = 0.12
@export_range(1.0, 3.0, 0.05) var tune_distant_noise_factor: float = 1.6
## Nejslabší hluk (jeho poloměr, m), za kterým se zombie vzdáleně otočí (BUG-16 kolo 2, 0.0.3d).
## Krok plížení (2 m) pod ním je, chůze (8 m) a sprint nad ním. 0 = každý hluk jako v 0.0.3b.
@export_range(0.0, 10.0, 0.5) var tune_glance_min_radius: float = 3.0
@export_range(0.5, 5.0, 0.1) var tune_glance_time: float = 2.0
@export_range(1.0, 15.0, 0.5) var tune_glance_cooldown: float = 4.0
@export_range(1.0, 6.0, 0.1) var tune_noise_bias: float = 3.0
@export_range(5.0, 60.0, 1.0) var tune_noise_bias_time: float = 20.0
@export_range(1.0, 5.0, 0.1) var tune_stuck_time: float = 2.0
@export_range(0.1, 1.0, 0.05) var tune_stuck_min_move: float = 0.3
@export_range(1.5, 3.5, 0.05) var tune_investigate_speed: float = 2.2
# Rychlost honičky a výpadu je podle typu (`Type_<typ>.tune_chase_speed` / `tune_burst_speed`).
@export_range(1.0, 5.0, 0.1) var tune_burst_duration: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_burst_cooldown: float = 6.0
@export_range(0.0, 1.0, 0.05) var tune_notice_time: float = 0.35
@export_range(0.5, 6.0, 0.1) var tune_lose_sight_time: float = 2.5
@export_range(2.0, 15.0, 0.5) var tune_search_time: float = 6.0
@export_range(0.5, 2.0, 0.05) var tune_arrive_distance: float = 1.0
@export_range(6.0, 30.0, 0.5) var tune_sight_range: float = 14.0
@export_range(20.0, 80.0, 1.0) var tune_sight_half_angle: float = 45.0
@export_range(0.2, 1.0, 0.05) var tune_sight_sneak_factor: float = 0.5
@export_range(0.0, 4.0, 0.1) var tune_sense_radius: float = 1.5
## Blízký smysl, když se hráč plíží (BUG-16, 0.0.3d): pod dosahem nože, útok zezadu jde.
@export_range(0.0, 2.0, 0.05) var tune_close_sense_sneak: float = 0.8
@export_range(0.5, 2.0, 0.05) var tune_hearing_factor: float = 1.0
@export_range(0.0, 1.0, 0.05) var tune_wall_muffle: float = 0.5
@export_range(0.0, 0.5, 0.01) var tune_hearing_error: float = 0.15
@export_range(0.0, 8.0, 0.5) var tune_search_extrapolate: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_turn_speed: float = 6.0
@export_range(0.5, 2.0, 0.05) var tune_attack_distance: float = 1.0
@export_range(0.5, 5.0, 0.1) var tune_grab_duration: float = 2.0
## Výpad před chycením (BUG-17, 0.0.3d): jak dlouho se zombie v dosahu napřahuje, než chytí (s).
## Zásah, který ji během výpadu zapotácí, výpad zruší. 0 = chytí hned jako v 0.0.3.
@export_range(0.0, 1.0, 0.05) var tune_grab_windup: float = 0.4
## O kolik dál než `tune_attack_distance` může být hráč na konci výpadu, aby ho chytila (m).
@export_range(0.0, 1.0, 0.05) var tune_grab_lunge_reach: float = 0.3
## Po uvolnění hráče je zombie chvíli „omámená“ (nevidí), jinak by ho hned chytila znovu.
@export_range(0.0, 4.0, 0.1) var tune_post_grab_daze: float = Brain.POST_GRAB_DAZE_DEFAULT
# Obrana (0.0.3d, docs/design/obrana.md, pravidla 17–22).
## Zdraví; neobnovuje se, F4 a aktivace ho vrátí na plné.
@export_range(40.0, 250.0, 5.0) var tune_health: float = 100.0
## Jak dlouho po konci zapotácení zombie další zásah nezastaví (s).
@export_range(0.0, 2.0, 0.05) var tune_stagger_immunity: float = 0.8
## Obrana kolo 2 (pravidlo 64): jak dlouho zasažená zombie svítí bíle, s.
@export_range(0.0, 0.2, 0.01) var tune_hit_flash_time: float = 0.08

var state: Brain.State = Brain.State.WANDER
## Poslední známá pozice hráče (viděná nebo slyšená) a zda nějaká je.
var last_known: Vector3 = Vector3.ZERO
var has_last_known: bool = false
## Směr, kterým hráč naposledy utíkal (vodorovně).
var last_dir: Vector3 = Vector3.ZERO
var facing_yaw: float = 0.0
## Poslední slyšený hluk (pro debug): pozice, poloměr po zeslabení, čas v s od události.
var last_noise_pos: Vector3 = Vector3.ZERO
var last_noise_radius: float = 0.0
var last_noise_age: float = INF
## Vidí v posledním kroku nějakého hráče (záznam pokusů, F3)?
var sees_target: bool = false

## Proměna souseda (0.0.3c): zombie dovstávala po `activate()`. Soused podle toho rozhodne,
## jestli rovnou honí (`start_chase`). Lokální signál, posluchač je jen ten, kdo aktivoval.
signal risen(zombie: Node3D)
## Je zombie ve hře hned od startu scény? Aréna 0.0.3c ji nechává spát až do proměny souseda.
@export var start_active: bool = true
## Aktivní zombie je vidět, má kolizi, vnímá a hýbe se. Neaktivní je skrytá a mimo skupinu `zombie`.
var active: bool = true
var _rise_left: float = 0.0
var _rise_total: float = 0.0
var _collision_layer_on: int = 0
var _collision_mask_on: int = 0
@onready var _visual: Node3D = $Visual

## Kousač (0.0.3c): skriptovaný režim (příchod a odchod) a krmení. Skriptovaná zombie nevidí,
## neslyší, hráče ignoruje a nemá kolizní vrstvu; jen běží po navigaci k cíli.
signal scripted_arrived(zombie: Node3D)
## Smysly při krmení (pravidla 12, 13); u zombie, která nežere, se neuplatní.
@export_range(0.0, 1.0, 0.05) var tune_feed_sight_factor: float = 0.4
@export_range(0.0, 1.0, 0.05) var tune_feed_hearing_factor: float = 0.4
@export_range(1.0, 5.0, 0.1) var tune_feed_disturb_distance: float = 2.5
var scripted: bool = false
## Poslední příčina vyrušení z krmení (0 blízkost, 1 zrak, 2 hluk), -1 = nevyrušena.
var disturb_cause: int = -1
var _scripted_goal: Vector3 = Vector3.ZERO
var _scripted_speed: float = 0.0
var _scripted_reach: float = 0.0
var _scripted_arrived_sent: bool = false
var _feed_victim: Vector3 = Vector3.ZERO
var _feed_elapsed: float = 0.0

var _home: Vector3
var _rng := RandomNumberGenerator.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0
var _path_ready: bool = false
var _pending_noise_valid: bool = false
var _pending_noise: Vector3 = Vector3.ZERO
var _notice_progress: float = 0.0
var _lost_time: float = 0.0
var _search_time_left: float = 0.0
var _search_looking: bool = false
var _search_extra_target: Vector3 = Vector3.ZERO
var _search_look_elapsed: float = 0.0
var _attack_time_left: float = 0.0
var _burst_elapsed: float = INF
var _since_last_burst: float = INF
var _look_dir: float = 1.0
var _daze_left: float = 0.0
var _material: StandardMaterial3D
## Laditelné rychlosti typu (potomek `Type_<typ>`, vznikne v `_ready`).
var _type_tuning: TypeTuning

# --- Obrana (0.0.3d) ---
var health: float = 100.0
var dead: bool = false
var _stagger_left: float = 0.0
var _immunity_left: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _knockback_left: float = 0.0
## Kdo zombii naposledy zasáhl: po zapotácení ho honí bez reakční doby (pravidlo 21).
var _hit_by: Node3D = null
## Zbývající nápřah výpadu (s), 0 = žádný výpad (BUG-17).
var _lunge_left: float = 0.0
var _dead_overlay: StandardMaterial3D
## Hit-stop (obrana kolo 2, pravidlo 63): zbývající zastavení po zásahu, s.
var _freeze_left: float = 0.0
## Záblesk zásahu (pravidlo 64): zbývající čas a bílý materiál přes model i kapsli.
var _flash_left: float = 0.0
var _flash_overlay: StandardMaterial3D

## Natočení hlavy vůči tělu (rad); směr pohledu = `view_yaw()` (pravidlo 18).
var head_yaw: float = 0.0

# --- Procházení (0.0.3b) ---
var _wsub: WanderSub = WanderSub.PAUSE
## Hodiny procházení (s od startu): paměť POI, blokace.
var _clock: float = 0.0
var _pois_ready: bool = false
var _poi_pos: Array[Vector3] = []
var _poi_type: Array[String] = []
var _poi_blocked_until: Array[float] = []
var _memory: Array[Dictionary] = []
## Cíle posledních 5 úseků (kritérium 4, BUG-12: žádný POI 3× v 6 úsecích).
var _recent: Array[int] = []
var _cur_poi: int = -1
var _prev_poi: int = -1
var _last_backtrack: bool = false
## Cíl aktuálního úseku (-1 = náhradní bod bez POI) a zda je to návrat.
var _leg_poi: int = -1
var _leg_backtrack: bool = false
var _leg_speed: float = 1.0
## Plynulá rychlost procházení (m/s), mění se nejvýš o `tune_wander_accel`.
var _wander_speed: float = 0.0
var _seg: int = 0
var _remaining: float = 0.0
## Zastaví za chůze, až zbývá méně metrů (< 0 = v tomto úseku ne).
var _midleg_at: float = -1.0
var _need_leg: bool = false
var _nearest_first: bool = false
# Pauza a pohledy.
var _pause_elapsed: float = 0.0
var _pause_planned: float = 0.0
var _pause_cap: float = 0.0
var _pause_resume: bool = false
var _looks: Array[float] = []
var _look_i: int = 0
var _look_hold: float = -1.0
## Kam se má dívat hlava (a dotočit tělo), platí jen když `_look_on`.
var _look_yaw: float = 0.0
var _look_on: bool = false
# Vyrušení vzdáleným hlukem.
var _glance_requested: bool = false
var _glance_pos: Vector3 = Vector3.ZERO
var _glance_left: float = 0.0
var _glance_cooldown_left: float = 0.0
var _bias_left: float = 0.0
var _bias_pos: Vector3 = Vector3.ZERO
# Zaseknutí.
var _stuck_buf: Array[Vector3] = []
var _stuck_sample_t: float = 0.0
# Statistika pro F3 a playtest (pravidlo 29).
var _stat_stuck: int = 0
var _stat_sectors: int = 0
var _stat_time: float = 0.0
var _stat_stand: float = 0.0
var _stat_stand_run: float = 0.0
var _stat_longest_stand: float = 0.0
var _stat_speed_min: float = INF
var _stat_speed_max: float = 0.0
var _stat_octants: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]

@onready var _body: MeshInstance3D = $Visual/Body
@onready var _char_visual: CharacterVisual = get_node_or_null("Visual/ZombieVisual") as CharacterVisual


func _ready() -> void:
	add_to_group("zombie")
	add_to_group("tunable")
	_setup_type()
	_rng.randomize()
	_home = Wander.wander_home(global_position, fixed_wander_home, wander_home)
	_material = StandardMaterial3D.new()
	_body.material_override = _material
	_apply_color()
	_start_wander_pause()
	Events.noise_emitted.connect(_on_noise)
	_collision_layer_on = collision_layer
	_collision_mask_on = collision_mask
	health = tune_health
	if not start_active:
		deactivate()


## Záblesk běží ve vykreslovacím snímku, ať doběhne i během hit-stopu a po smrti.
func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left <= 0.0:
		_set_flash(false)


func _physics_process(delta: float) -> void:
	if _freeze_left > 0.0:
		# Hit-stop: pohyb, mozek, časovače i klip stojí; zbytek světa běží dál (ne `Engine.time_scale`).
		_freeze_left = maxf(_freeze_left - delta, 0.0)
		_set_anim_paused(_freeze_left > 0.0)
		return
	if _rise_left > 0.0:
		_tick_rise(delta)
		return
	var stagger_ended := _tick_stagger(delta)
	if scripted:
		_tick_scripted(delta)
		return
	last_noise_age += delta
	_burst_elapsed += delta
	_since_last_burst += delta
	_daze_left = maxf(_daze_left - delta, 0.0)
	_clock += delta
	_glance_cooldown_left = maxf(_glance_cooldown_left - delta, 0.0)
	_bias_left = maxf(_bias_left - delta, 0.0)

	var players := _player_nodes()
	var sight := _sense_players(players)
	var target: Node3D = sight["target"]
	if _daze_left > 0.0:
		target = null
	var sees: bool = target != null
	sees_target = sees
	var heard := _pending_noise_valid

	if sees:
		_notice_progress += delta
	else:
		_notice_progress = 0.0
	if state == Brain.State.CHASE:
		_lost_time = Brain.update_lose_timer(_lost_time, sees, heard, delta)
	else:
		_lost_time = 0.0

	_tick_state_timers(delta)
	if state == Brain.State.CHASE:
		_update_last_known(target, heard)

	var distance := INF
	if sees:
		distance = _flat_distance(global_position, target.global_position)
	var nearest: Node3D = null
	var nearest_d := INF
	if state == Brain.State.FEEDING:
		_feed_elapsed += delta
		for p in players:
			var d := _flat_distance(global_position, p.global_position)
			if d < nearest_d:
				nearest_d = d
				nearest = p
	# Výpad (BUG-17): do mozku jde „v dosahu chycení“ až na jeho konci. Zapotácení ho ruší
	# (zásah se vyhodnotí dřív, Melee má vyšší prioritu, pravidlo 13).
	var lunge := Brain.lunge_step(_lunge_left, state == Brain.State.CHASE, distance, tune_attack_distance,
		tune_grab_lunge_reach, tune_grab_windup, is_staggered(), delta)
	_lunge_left = lunge["lunge_left"]
	var inputs := {
		"sees_target": sees,
		"heard_noise": heard,
		"notice_progress": _notice_progress,
		"notice_time": tune_notice_time,
		"lost_time": _lost_time,
		"lose_sight_time": tune_lose_sight_time,
		"search_time_left": _search_time_left if _search_looking else tune_search_time,
		"arrived": _arrived(),
		# Zapotácená zombie nechytá (pravidla 13 a 19 obrany); chytá jen konec výpadu (BUG-17).
		"distance_to_target": 0.0 if lunge["grab"] else INF,
		"attack_distance": tune_attack_distance,
		"attack_time_left": _attack_time_left,
		"feed_player_distance": nearest_d,
		"feed_disturb_distance": tune_feed_disturb_distance,
	}
	var previous := state
	var result := Brain.next_state(state, inputs)
	var next: Brain.State = result["state"]
	var disturbed: int = result["disturbed"]
	if disturbed != Brain.DISTURB_NONE:
		# Vyrušená žeroucí zombie je normální zombie z 0.0.3, honí s úvodním sprintem.
		disturb_cause = disturbed - 1
		_since_last_burst = INF
		if disturbed == Brain.DISTURB_PROXIMITY and target == null:
			target = nearest
	if heard and next == Brain.State.INVESTIGATE:
		_update_investigate_target(_pending_noise)
	if next != previous:
		_enter_state(next, previous, target)
		if disturbed != Brain.DISTURB_NONE:
			Events.biter_disturbed.emit(self, disturb_cause)
		if result["emit_caught"] and target != null:
			_grab(target)
	_pending_noise_valid = false
	if stagger_ended:
		_chase_attacker()

	if is_staggered():
		# Stojí, neotáčí se, jen ji nese odhození (pravidlo 19 obrany). Vidí a slyší dál.
		var pushing := _knockback_left > 0.0
		velocity.x = _knockback_vel.x if pushing else 0.0
		velocity.z = _knockback_vel.z if pushing else 0.0
		_knockback_left = maxf(_knockback_left - delta, 0.0)
	else:
		_move(delta, target)
		_apply_lunge_pose()
	_apply_gravity_and_slide(delta)
	if state == Brain.State.FEEDING:
		_apply_feed_pose()


## Hráči ve skupině `player` (co-op: žádný není „ten jediný“).
func _player_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Node3D
		if p != null:
			result.append(p)
	return result


## Vybere nejbližšího hráče, kterého zombie vidí. Vrací {"target": Node3D nebo null}.
func _sense_players(players: Array[Node3D]) -> Dictionary:
	var positions: Array[Vector3] = []
	var seen: Array = []
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	for p in players:
		positions.append(p.global_position)
		var sneaking := false
		var pl := p as Player
		if pl != null:
			sneaking = pl.current_mode == Stamina.Mode.SNEAK
		var range_m := Brain.sight_range(tune_sight_range, sneaking, tune_sight_sneak_factor)
		if state == Brain.State.FEEDING:
			range_m = Brain.feeding_sight_range(tune_sight_range, sneaking, tune_sight_sneak_factor,
				tune_feed_sight_factor)
		var target_eye := p.global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
		# Blízký smysl: plížení počítá i stání s drženým plížením (BUG-16 kolo 2); dosah zraku ne.
		var close_sneak := pl.is_sneaking() if pl != null else false
		var sense_r := Brain.close_sense_radius(tune_sense_radius, close_sneak, tune_close_sense_sneak)
		var in_view := Brain.can_see(eye, view_yaw(), p.global_position, range_m,
			deg_to_rad(tune_sight_half_angle), sense_r, false)
		# Paprsek jen pro kandidáty, kteří by jinak byli vidět (šetří fyziku).
		seen.append(in_view and not _wall_between(eye, target_eye))
	var idx := Brain.closest_visible(global_position, positions, seen)
	return {"target": players[idx] if idx >= 0 else null}


func _wall_between(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_noise(noise_pos: Vector3, radius: float) -> void:
	if radius <= 0.0 or state == Brain.State.ATTACK or scripted:
		return
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var wall := _wall_between(eye, Vector3(noise_pos.x, global_position.y + SENSE_HEIGHT, noise_pos.z))
	var hearing := tune_hearing_factor
	if state == Brain.State.FEEDING:
		# Žeroucí zombie slyší zmenšený poloměr (pravidlo 12), zeď tlumí jako vždy.
		radius = Brain.feeding_hear_radius(radius, tune_hearing_factor, tune_feed_hearing_factor)
		hearing = 1.0
	var effective := radius * hearing * (tune_wall_muffle if wall else 1.0)
	if not Brain.can_hear(global_position, noise_pos, radius, hearing, wall, tune_wall_muffle):
		# Pásmo „tuší“ (pravidlo 20) se vyhodnotí před návratem a `_pending_noise` nemění.
		if Wander.glance_noise(radius, tune_glance_min_radius):
			_maybe_glance(noise_pos, effective)
		return
	last_noise_pos = noise_pos
	last_noise_radius = effective
	last_noise_age = 0.0
	var perceived := Brain.noisy_target(noise_pos, global_position, tune_hearing_error, _rng)
	# Z více hluků v jednom kroku platí ten nejbližší.
	if not _pending_noise_valid or _flat_distance(global_position, perceived) < _flat_distance(global_position, _pending_noise):
		_pending_noise = perceived
	_pending_noise_valid = true


func _tick_state_timers(delta: float) -> void:
	match state:
		Brain.State.ATTACK:
			_attack_time_left = maxf(_attack_time_left - delta, 0.0)
		Brain.State.SEARCH:
			if _search_looking:
				_search_time_left = maxf(_search_time_left - delta, 0.0)
				_search_look_elapsed += delta
			elif _arrived():
				_search_looking = true
				_search_time_left = tune_search_time
				_search_look_elapsed = 0.0
				_search_extra_target = Brain.search_target(last_known, last_dir, tune_search_extrapolate)


func _update_last_known(target: Node3D, heard: bool) -> void:
	if target != null:
		var previous := last_known
		last_known = target.global_position
		has_last_known = true
		var body := target as CharacterBody3D
		var flat := Vector3(body.velocity.x, 0.0, body.velocity.z) if body != null else Vector3.ZERO
		if flat.length() > 0.2:
			last_dir = flat.normalized()
		elif previous.distance_to(last_known) > 0.05:
			last_dir = Vector3(last_known.x - previous.x, 0.0, last_known.z - previous.z).normalized()
		_set_target(last_known)
	elif heard:
		last_known = _pending_noise
		has_last_known = true
		_set_target(last_known)


## Nový slyšený hluk přepíše cíl, když zombie nešetřila, je blíž než dosavadní cíl
## nebo je dosavadní cíl dosažen.
func _update_investigate_target(noise: Vector3) -> void:
	var replace := state != Brain.State.INVESTIGATE or not _has_target or _arrived() \
		or _flat_distance(global_position, noise) < _flat_distance(global_position, _target_pos)
	if replace:
		_set_target(noise)
		last_known = noise
		has_last_known = true


func _enter_state(next: Brain.State, previous: Brain.State, target: Node3D) -> void:
	state = next
	_apply_color()
	if previous == Brain.State.FEEDING and next != Brain.State.FEEDING:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO
	if next != previous:
		Events.zombie_state_changed.emit(self, previous, next)
	if previous == Brain.State.WANDER and next != Brain.State.WANDER:
		# BUG-9: vyrušení čekající na další snímek i zvýhodnění směru k hluku patří jen k procházení.
		_glance_requested = false
		_bias_left = 0.0
	match next:
		Brain.State.WANDER:
			# Přerušený úsek se zahodí, paměť POI zůstává (pravidlo 28).
			_cur_poi = -1
			_prev_poi = -1
			_last_backtrack = false
			if previous == Brain.State.SEARCH:
				# Pravidlo 11 z 0.0.3 + pravidlo 10: nový domov a první úsek k nejbližšímu POI.
				_home = global_position
				_nearest_first = true
				_has_target = false
				_enter_pause(0.0, 0, 0.0, false)
				_need_leg = true
			else:
				_start_wander_pause()
		Brain.State.INVESTIGATE:
			pass  # cíl nastavil _update_investigate_target (hluk vyvolal přechod)
		Brain.State.CHASE:
			_lost_time = 0.0
			if target != null:
				last_known = target.global_position
				has_last_known = true
				_set_target(last_known)
			if Brain.burst_ready(_since_last_burst, tune_burst_cooldown):
				_since_last_burst = 0.0
				_burst_elapsed = 0.0
		Brain.State.SEARCH:
			_search_looking = false
			_search_time_left = tune_search_time
			_search_look_elapsed = 0.0
			if has_last_known:
				_set_target(last_known)
			_look_dir = 1.0 if _rng.randf() < 0.5 else -1.0
		Brain.State.ATTACK:
			_attack_time_left = tune_grab_duration
			_has_target = false
	if previous == Brain.State.ATTACK:
		_daze_left = tune_post_grab_daze
		_notice_progress = 0.0


func _grab(target: Node3D) -> void:
	var player := target as Player
	if player != null:
		player.grab(tune_grab_duration)
	last_known = target.global_position
	has_last_known = true
	last_dir = Vector3.ZERO
	Events.player_grabbed.emit(target, self)


## Uzel ladění typu: výchozí rychlosti typu, nebo hodnoty už naladěné u zombie stejného typu.
func _setup_type() -> void:
	var peers: Array = get_tree().get_nodes_in_group("tunable") if is_inside_tree() else []
	_type_tuning = TypeTuning.new()
	_type_tuning.setup(StringName(zombie_type), TypeTuning.find_peer(peers, StringName(zombie_type)))
	add_child(_type_tuning)


## Rychlost v honičce teď (m/s): výpad na začátku honičky, pak běžná rychlost typu.
func chase_speed_now() -> float:
	return Brain.chase_speed(_burst_elapsed, {
		"burst_speed": _type_tuning.tune_burst_speed, "burst_duration": tune_burst_duration,
		"chase_speed": _type_tuning.tune_chase_speed,
	})


## Pauza na místě (start, návrat do WANDER, F4 reset souseda): stání s rozhlížením, pak úsek.
func _start_wander_pause() -> void:
	_has_target = false
	_need_leg = false
	_enter_pause(_rng.randf_range(tune_wander_pause_min, maxf(tune_wander_pause_min, tune_wander_pause_max)),
		Wander.look_count(false, _rng), _pause_hard_cap(tune_wander_pause_max), false)


# --- Pohyb ---------------------------------------------------------------

func _move(delta: float, target: Node3D) -> void:
	if state == Brain.State.WANDER:
		_wander_move(delta, target)
		_update_head(delta)
		rotation.y = facing_yaw
		return
	_look_on = false
	var move_dir := Vector3.ZERO
	var speed := 0.0
	var face_target := Vector3.ZERO
	var has_face_target := false
	match state:
		Brain.State.INVESTIGATE:
			if _has_target and not _arrived():
				speed = tune_investigate_speed
		Brain.State.CHASE:
			speed = chase_speed_now()
			if _has_target and _arrived() and target == null:
				speed = 0.0
		Brain.State.SEARCH:
			if not _search_looking:
				if _has_target:
					speed = tune_investigate_speed
			else:
				var third := tune_search_time / 3.0
				if _search_look_elapsed < third and _search_extra_target != last_known:
					_set_target(_search_extra_target)
					if not _arrived():
						speed = tune_investigate_speed
				else:
					facing_yaw += _look_dir * tune_turn_speed * LOOK_AROUND_FACTOR * delta
		Brain.State.ATTACK:
			if target != null:
				face_target = target.global_position
				has_face_target = true
		Brain.State.FEEDING:
			face_target = _feed_victim
			has_face_target = true
	# Reakční doba: zombie zastaví a otočí se ke zjištěnému hráči.
	if target != null and state != Brain.State.CHASE and state != Brain.State.ATTACK:
		face_target = target.global_position
		has_face_target = true
		speed = 0.0

	if speed > 0.0 and _has_target:
		_ensure_path()
		var waypoint: Variant = _advance_path()
		if waypoint != null:
			var next_pos: Vector3 = waypoint
			var flat := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
			if flat.length() > 0.01:
				move_dir = flat.normalized()
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed

	if has_face_target:
		_turn_towards(face_target.x - global_position.x, face_target.z - global_position.z, delta)
	elif move_dir != Vector3.ZERO:
		_turn_towards(move_dir.x, move_dir.z, delta)
	_wander_speed = Vector2(velocity.x, velocity.z).length()
	_update_head(delta)
	rotation.y = facing_yaw


func _turn_towards(dx: float, dz: float, delta: float) -> void:
	_turn_to_yaw(atan2(-dx, -dz), tune_turn_speed, delta)


func _turn_to_yaw(wanted: float, rate: float, delta: float) -> void:
	var diff := angle_difference(facing_yaw, wanted)
	var step := rate * delta
	facing_yaw += clampf(diff, -step, step)


func _yaw_to(pos: Vector3) -> float:
	return atan2(-(pos.x - global_position.x), -(pos.z - global_position.z))


## Směr pohledu = tělo + hlava (pravidlo 18). Kužel vidění i debug kužel.
func view_yaw() -> float:
	return facing_yaw + head_yaw


## Hlava míří na pohled dřív než tělo, nejvýš ±`tune_head_turn_max`; bez kosti hlavy je 0.
func _update_head(delta: float) -> void:
	var head_max := deg_to_rad(tune_head_turn_max) if _char_visual != null and _char_visual.has_head() else 0.0
	var wanted := 0.0
	if state == Brain.State.WANDER and _look_on:
		wanted = Wander.head_target(facing_yaw, _look_yaw, head_max)
	head_yaw = clampf(move_toward(head_yaw, wanted, HEAD_TURN_SPEED * delta), -head_max, head_max)
	if _char_visual != null:
		_char_visual.set_head_yaw(head_yaw)


# --- Procházení (0.0.3b, docs/design/zombie_prochazeni.md) ---------------

func _wander_move(delta: float, target: Node3D) -> void:
	_look_on = false
	var target_speed := 0.0
	var walking := false
	if target != null:
		# Zrak má přednost (pravidlo 24): okamžitě stojí a otáčí se k hráči jako v 0.0.3.
		_wander_speed = 0.0
		_look_on = true
		_look_yaw = _yaw_to(target.global_position)
		_turn_to_yaw(_look_yaw, tune_turn_speed, delta)
	else:
		if _glance_requested:
			_start_glance()
		match _wsub:
			WanderSub.GLANCE:
				_glance_left -= delta
				_look_on = true
				_look_yaw = _yaw_to(_glance_pos)
				_turn_to_yaw(_look_yaw, tune_wander_turn_speed, delta)
				if _glance_left <= 0.0:
					# Po vyrušení nový (zvýhodněný) úsek: zombie zamíří zhruba ke zdroji (pravidlo 23).
					_has_target = false
					_enter_pause(0.0, 0, 0.0, false)
					_need_leg = true
			WanderSub.PAUSE, WanderSub.LOOK:
				_tick_pause(delta)
			WanderSub.WALK:
				var walk := _tick_walk(delta)
				target_speed = walk.x
				walking = walk.y > 0.0
		if _need_leg:
			_need_leg = not _begin_leg()
	if target == null:
		_wander_speed = move_toward(_wander_speed, target_speed, tune_wander_accel * delta)
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	velocity.x = forward.x * _wander_speed
	velocity.z = forward.z * _wander_speed
	_tick_stuck(delta, walking and _wsub == WanderSub.WALK)
	_tick_wander_stats(delta, target)


## Chůze po úseku. Vrací (cílová rychlost, 1 = opravdu jde / 0 = stojí a otáčí se).
func _tick_walk(delta: float) -> Vector2:
	if _path.is_empty():
		_need_leg = true
		_enter_pause(0.0, 0, 0.0, false)
		return Vector2.ZERO
	var progress := Wander.path_progress(_path, _seg, global_position)
	_seg = progress["seg"]
	_remaining = progress["remaining"]
	var end := _path[_path.size() - 1]
	var to_end := _flat_distance(global_position, end)
	if to_end <= tune_arrive_distance:
		_on_leg_arrived()
		return Vector2.ZERO
	if _midleg_at >= 0.0 and _remaining <= _midleg_at:
		# Zastavení za chůze (pravidlo 15): jednou, s jedním pohledem, pak pokračuje stejným úsekem.
		_midleg_at = -1.0
		_enter_pause(_rng.randf_range(MIDLEG_STOP_MIN, MIDLEG_STOP_MAX), 1, _pause_hard_cap(MIDLEG_STOP_MAX), true)
		return Vector2.ZERO
	var carrot := Wander.path_carrot(_path, progress, LOOKAHEAD)
	var wanted := _yaw_to(carrot)
	var turn_in_place := Wander.must_turn_in_place(angle_difference(facing_yaw, wanted))
	_turn_to_yaw(wanted, tune_wander_turn_speed, delta)
	if turn_in_place:
		return Vector2.ZERO
	var to_arrival := maxf(minf(_remaining, to_end) - tune_arrive_distance, 0.0)
	return Vector2(Wander.approach_speed(_leg_speed, to_arrival), 1.0)


func _on_leg_arrived() -> void:
	_prev_poi = _cur_poi
	_cur_poi = _leg_poi
	_last_backtrack = _leg_backtrack
	if _leg_poi >= 0:
		_memory = Wander.memory_visit(_memory, _leg_poi, _clock)
		_recent = Wander.recent_after_visit(_recent, _leg_poi)
	_has_target = false
	if _rng.randf() < tune_pause_chance:
		var is_gate := _leg_poi >= 0 and _poi_type[_leg_poi] == Wander.POI_GATE
		_enter_pause(_rng.randf_range(tune_wander_pause_min, maxf(tune_wander_pause_min, tune_wander_pause_max)),
			Wander.look_count(is_gate, _rng), _pause_hard_cap(tune_wander_pause_max), false)
	else:
		_enter_pause(0.0, 0, 0.0, false)
		_need_leg = true


## Tvrdý strop pauzy včetně rezervy na otočení a rozjezd (pravidlo 19, BUG-11).
func _pause_hard_cap(pause_max: float) -> float:
	return Wander.pause_hard_cap(pause_max, tune_wander_turn_speed, tune_wander_accel)


## Pauza: `count` pohledů střídavě do stran od směru těla (pravidlo 17). `resume` = po pauze
## pokračuje stejným úsekem (zastavení za chůze), jinak vybere další.
func _enter_pause(planned: float, count: int, cap: float, resume: bool) -> void:
	_pause_elapsed = 0.0
	_pause_planned = planned
	_pause_cap = cap
	_pause_resume = resume
	_looks.clear()
	for offset in Wander.look_sequence(_rng, count, tune_look_angle):
		_looks.append(facing_yaw + offset)
	_look_i = 0
	_look_hold = -1.0
	_wsub = WanderSub.LOOK if not _looks.is_empty() else WanderSub.PAUSE


func _tick_pause(delta: float) -> void:
	_pause_elapsed += delta
	if _look_i < _looks.size():
		_look_yaw = _looks[_look_i]
		if _look_hold < 0.0:
			if absf(angle_difference(view_yaw(), _look_yaw)) < deg_to_rad(LOOK_REACHED_DEG):
				_look_hold = _rng.randf_range(Wander.LOOK_HOLD_MIN, Wander.LOOK_HOLD_MAX)
		else:
			_look_hold -= delta
			if _look_hold <= 0.0:
				_look_i += 1
				_look_hold = -1.0
				# Po plánovaném čase už další pohled nezačne (pravidlo 19).
				if _pause_elapsed >= _pause_planned:
					_look_i = _looks.size()
	if not _looks.is_empty():
		# Hlava míří na pohled, tělo ji dohání; po posledním pohledu se dívá dál tam.
		_look_yaw = _looks[mini(_look_i, _looks.size() - 1)]
		_look_on = true
		_turn_to_yaw(_look_yaw, tune_wander_turn_speed, delta)
	var looking := _look_i < _looks.size()
	_wsub = WanderSub.LOOK if looking else WanderSub.PAUSE
	if _need_leg or not Wander.pause_done(_pause_elapsed, _pause_planned, looking, _pause_cap):
		return
	if _pause_resume and _has_target:
		_wsub = WanderSub.WALK
	else:
		_need_leg = true


func _maybe_glance(noise_pos: Vector3, effective_radius: float) -> void:
	if state != Brain.State.WANDER or _glance_cooldown_left > 0.0:
		return
	if not Wander.distant_noise(_flat_distance(global_position, noise_pos), effective_radius, tune_distant_noise_factor):
		return
	var perceived := Brain.noisy_target(noise_pos, global_position, tune_hearing_error, _rng)
	_glance_requested = true
	_glance_pos = perceived
	_glance_cooldown_left = tune_glance_cooldown
	_bias_left = tune_noise_bias_time
	_bias_pos = perceived


## Vyrušení (pravidlo 21): plynule zastaví, hlava a tělo ke zdroji, stojí `tune_glance_time`.
func _start_glance() -> void:
	_glance_requested = false
	_need_leg = false
	_wsub = WanderSub.GLANCE
	_glance_left = tune_glance_time


## Vybere a nastaví další úsek (pravidla 1-11, 26). False = navigace ještě není připravená
## nebo není kam jít; zkusí se znovu další snímek (stojí v PAUSE).
func _begin_leg() -> bool:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return false
	_ensure_pois(map)
	var paths: Array[PackedVector3Array] = []
	var lengths: Array[float] = []
	var here: Array[float] = []
	var blocked: Array[bool] = []
	for i in _poi_pos.size():
		var path := NavigationServer3D.map_get_path(map, global_position, _poi_pos[i], true)
		var reached := not path.is_empty() and _flat_distance(path[path.size() - 1], _poi_pos[i]) <= POI_REACH_TOLERANCE
		paths.append(path)
		lengths.append(Wander.path_length(path) if reached else -1.0)
		here.append(_flat_distance(global_position, _poi_pos[i]))
		blocked.append(_clock < _poi_blocked_until[i])
	var idx := -1
	var backtrack := false
	if _nearest_first:
		_nearest_first = false
		idx = Wander.nearest_poi(lengths, here, blocked, tune_arrive_distance)
	if idx < 0 and not _poi_pos.is_empty():
		var leg := Wander.choose_leg({
			"positions": _poi_pos, "types": _poi_type, "path_lengths": lengths, "blocked": blocked,
			"zombie_pos": global_position, "home": _home, "memory": _memory, "now": _clock,
			"prev_poi": _prev_poi, "last_backtrack": _last_backtrack,
			"bias_active": _bias_left > 0.0, "bias_toward": _bias_pos, "recent": _recent,
		}, _wander_params(), _rng)
		idx = leg["index"]
		backtrack = leg["backtrack"]
	var path := PackedVector3Array()
	if idx >= 0:
		path = paths[idx]
	else:
		# Pravidlo 9: bez POI nebo kandidáta náhodný bod v kruhu (pár pokusů v tomtéž snímku).
		for _attempt in 4:
			var goal := Wander.pick_fallback_target(_home, tune_wander_radius, global_position, tune_leg_min, _rng)
			path = NavigationServer3D.map_get_path(map, global_position, goal, true)
			if Wander.path_length(path) > tune_arrive_distance:
				break
			path = PackedVector3Array()
		if path.is_empty():
			return false
	_leg_poi = idx
	_leg_backtrack = backtrack
	_path = path
	_path_i = 0
	_path_ready = true
	_target_pos = path[path.size() - 1]
	_has_target = true
	_seg = 0
	_remaining = Wander.path_length(path)
	_leg_speed = Wander.leg_speed(tune_wander_speed, tune_pace_variation, _rng)
	_midleg_at = _remaining * _rng.randf_range(0.3, 0.7) if _rng.randf() < tune_midleg_stop_chance else -1.0
	_wsub = WanderSub.WALK
	_stuck_buf.clear()
	_stat_speed_min = minf(_stat_speed_min, _leg_speed)
	_stat_speed_max = maxf(_stat_speed_max, _leg_speed)
	_stat_octants[Wander.octant(_target_pos - global_position)] += 1
	return true


func _wander_params() -> Dictionary:
	return {
		"leg_min": tune_leg_min, "leg_max": tune_leg_max, "wander_radius": tune_wander_radius,
		"arrive_distance": tune_arrive_distance, "gate_bonus": tune_poi_gate_bonus,
		"memory_decay": tune_memory_decay, "memory_floor": tune_memory_floor,
		"backtrack_chance": tune_backtrack_chance, "noise_bias": tune_noise_bias,
	}


## Body zájmu ze skupiny `wander_poi`, přichycené na navmesh (jednou, až je mapa připravená).
func _ensure_pois(map: RID) -> void:
	if _pois_ready:
		return
	_pois_ready = true
	for node in get_tree().get_nodes_in_group("wander_poi"):
		var marker := node as Node3D
		if marker == null:
			continue
		_poi_pos.append(NavigationServer3D.map_get_closest_point(map, marker.global_position))
		_poi_type.append(String(marker.get_meta("poi_type", "open")))
		_poi_blocked_until.append(-INF)


## Zaseknutí (pravidla 25, 27): posun za okno `tune_stuck_time` z kruhového bufferu pozic.
## Měří se jen při chůzi (ne při otáčení na místě, pauze a vyrušení).
func _tick_stuck(delta: float, walking: bool) -> void:
	if not walking:
		_stuck_buf.clear()
		_stuck_sample_t = 0.0
		return
	_stuck_sample_t += delta
	if not _stuck_buf.is_empty() and _stuck_sample_t < STUCK_SAMPLE:
		return
	_stuck_sample_t = 0.0
	_stuck_buf.append(global_position)
	var need := int(ceil(tune_stuck_time / STUCK_SAMPLE)) + 1
	while _stuck_buf.size() > need:
		_stuck_buf.pop_front()
	if _stuck_buf.size() < need:
		return
	if not Wander.is_stuck(_flat_distance(_stuck_buf[0], _stuck_buf[_stuck_buf.size() - 1]), tune_stuck_min_move):
		return
	_stat_stuck += 1
	if _leg_poi >= 0:
		_poi_blocked_until[_leg_poi] = _clock + POI_BLOCK_TIME
	_stuck_buf.clear()
	_has_target = false
	_enter_pause(0.0, 0, 0.0, false)
	_need_leg = not _begin_leg()


func _tick_wander_stats(delta: float, target: Node3D) -> void:
	_stat_time += delta
	_stat_sectors |= 1 << Wander.sector(global_position, STATS_ARENA_HALF)
	# Stání bez vyrušení a bez reakční doby (pravidlo 19, kritérium 2).
	if _wander_speed < STAND_SPEED and _wsub != WanderSub.GLANCE and target == null:
		_stat_stand += delta
		_stat_stand_run += delta
		_stat_longest_stand = maxf(_stat_longest_stand, _stat_stand_run)
	else:
		_stat_stand_run = 0.0


## Vynuluje procházení (nový život zombie po proměně souseda). Body zájmu zůstávají.
func _reset_wander() -> void:
	_memory.clear()
	_recent.clear()
	_cur_poi = -1
	_prev_poi = -1
	_last_backtrack = false
	_leg_poi = -1
	_leg_backtrack = false
	_wander_speed = 0.0
	_need_leg = false
	_nearest_first = false
	_glance_requested = false
	_glance_left = 0.0
	_glance_cooldown_left = 0.0
	_bias_left = 0.0
	_stuck_buf.clear()
	head_yaw = 0.0
	_look_on = false
	for i in _poi_blocked_until.size():
		_poi_blocked_until[i] = -INF
	_stat_stuck = 0
	_stat_sectors = 0
	_stat_time = 0.0
	_stat_stand = 0.0
	_stat_stand_run = 0.0
	_stat_longest_stand = 0.0
	_stat_speed_min = INF
	_stat_speed_max = 0.0
	_stat_octants.fill(0)


## Podstav procházení pro F3: WALK, BACK (návrat na předchozí POI), PAUSE, LOOK, GLANCE.
func wander_sub_name() -> String:
	if _wsub == WanderSub.WALK and _leg_backtrack:
		return "BACK"
	return String(WanderSub.keys()[_wsub])


## Cíl úseku pro F3 (null, když zombie nejde).
func debug_wander_target() -> Variant:
	if state != Brain.State.WANDER or _wsub != WanderSub.WALK or not _has_target:
		return null
	return _target_pos


## Body zájmu pro F3: pozice, věk v paměti (INF = není v paměti), zablokovaný.
func debug_pois() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in _poi_pos.size():
		result.append({
			"pos": _poi_pos[i],
			"age": Wander.memory_age(_memory, i, _clock),
			"blocked": _clock < _poi_blocked_until[i],
		})
	return result


## Statistika procházení pro F3 a playtest (pravidlo 29, kritéria 1-5).
func wander_stats() -> Dictionary:
	var sectors := 0
	for s in 9:
		if (_stat_sectors & (1 << s)) != 0:
			sectors += 1
	var octants := 0
	for c in _stat_octants:
		if c > 0:
			octants += 1
	return {
		"stuck": _stat_stuck,
		"sectors": sectors,
		"longest_stand": _stat_longest_stand,
		"stand_fraction": _stat_stand / _stat_time if _stat_time > 0.0 else 0.0,
		"speed_min": _stat_speed_min if _stat_speed_min < INF else 0.0,
		"speed_max": _stat_speed_max,
		"octants": octants,
		"time": _stat_time,
	}


func _apply_gravity_and_slide(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func _set_target(pos: Vector3) -> void:
	if _has_target and _target_pos.distance_squared_to(pos) < 0.0001:
		return
	_target_pos = pos
	_has_target = true
	_path_ready = false
	_ensure_path()


## Spočítá cestu po navmesh (až je mapa připravená). Používá přímo NavigationServer3D:
## navmesh leží kousek nad podlahou a NavigationAgent3D měří 3D vzdálenost k bodům cesty,
## takže by je zombie nikdy „nedosáhla“. Vodorovné sledování bodů je spolehlivější.
func _ensure_path() -> void:
	if _path_ready or not _has_target:
		return
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return
	_path = NavigationServer3D.map_get_path(map, global_position, _target_pos, true)
	_path_i = 0
	_path_ready = true


## Další bod cesty (vodorovně dál než 0,35 m od zombie) nebo null, když je cesta dojitá.
func _advance_path() -> Variant:
	while _path_i < _path.size() and _flat_distance(global_position, _path[_path_i]) < 0.35:
		_path_i += 1
	if _path_i >= _path.size():
		return null
	return _path[_path_i]


## Došla zombie k cíli? Blízko, nebo ji navigace označila za hotovou (cíl mimo síť).
func _arrived() -> bool:
	if not _has_target:
		return false
	if _flat_distance(global_position, _target_pos) <= tune_arrive_distance:
		return true
	return _path_ready and _advance_path() == null


func _apply_color() -> void:
	if _material == null:
		return  # mimo scénu (testy)
	_material.albedo_color = Brain.STATE_COLORS[state]


## Záznam pokusů: jak dlouho v CHASE nevidí hráče (s).
func lost_time() -> float:
	return _lost_time


## Záznam pokusů: zbývající čas rozhlížení v SEARCH (s); 0 = ještě jde k poslednímu místu nebo jiný stav.
func search_time_left() -> float:
	return _search_time_left if state == Brain.State.SEARCH and _search_looking else 0.0


## Záznam pokusů: kam právě jde (cíl pohybu), nebo null.
func move_target() -> Variant:
	return _target_pos if _has_target else null


## Časovač pro debug: reakce / ztráta stopy / hledání (jinak 0).
func debug_timer() -> float:
	match state:
		Brain.State.CHASE:
			return _lost_time
		Brain.State.SEARCH:
			return _search_time_left if _search_looking else 0.0
		Brain.State.ATTACK:
			return _attack_time_left
		Brain.State.FEEDING:
			return _feed_elapsed
	return _notice_progress


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Aktivace (0.0.3c Proměna a útěk) -------------------------------------
# Uzel se nikdy nevytváří znovu (zůstanou hodnoty z F1), jen se vypíná a zapíná.

## Uspí zombii: skrytá, bez kolize, smyslů a pohybu, mimo skupinu `zombie` (zůstává `tunable`).
func deactivate() -> void:
	_set_dead_look(false)
	dead = false
	active = false
	_rise_left = 0.0
	visible = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("zombie")
	set_physics_process(false)
	scripted = false
	if Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.disconnect(_on_noise)
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO


## Probudí zombii na `at` natočenou na `yaw`. Nejdřív `rise_time` s vstává (nehýbe se,
## nevidí, neslyší), pak je ve WANDER v plné síle a vyšle `risen`.
func activate(at: Vector3, yaw: float, rise_time: float) -> void:
	global_position = at
	facing_yaw = yaw
	rotation.y = yaw
	_home = Wander.wander_home(at, fixed_wander_home, wander_home)
	_reset_brain()
	active = true
	visible = true
	collision_layer = _collision_layer_on
	collision_mask = _collision_mask_on
	add_to_group("zombie")
	set_physics_process(true)
	_rise_total = maxf(rise_time, 0.0)
	_rise_left = _rise_total
	if _rise_left > 0.0:
		_apply_rise_pose()
	else:
		_finish_rise()


## Okamžitá honička bez reakční doby, s úvodním sprintem (proměněný soused vidí hráče blízko).
func start_chase(target: Node3D) -> void:
	if not active or target == null:
		return
	_daze_left = 0.0
	_since_last_burst = INF
	_notice_progress = tune_notice_time
	_enter_state(Brain.State.CHASE, state, target)


## Šetření na `pos` bez slyšeného hluku (proměněný soused tuší hráče za zdí, pravidlo 9 z 0.0.3c).
func start_investigate(pos: Vector3) -> void:
	if not active:
		return
	_daze_left = 0.0
	_update_investigate_target(pos)
	_enter_state(Brain.State.INVESTIGATE, state, null)


## Vstává? (F3 souseda ukazuje zbývající čas.)
func rise_time_left() -> float:
	return _rise_left


func _tick_rise(delta: float) -> void:
	_rise_left = maxf(_rise_left - delta, 0.0)
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity_and_slide(delta)
	if _rise_left > 0.0:
		_apply_rise_pose()
	else:
		_finish_rise()


## Greybox vstání: tělo se zvedá z polohy na zemi (překlopené dopředu) do stoje.
func _apply_rise_pose() -> void:
	var lying := _rise_left / _rise_total if _rise_total > 0.0 else 0.0
	lying = lying * lying  # nejdřív se prudce zvedne, pak se dorovná
	_visual.rotation.x = -PI * 0.5 * lying
	_visual.position.y = 0.35 * lying


func _finish_rise() -> void:
	_rise_left = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	if not Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.connect(_on_noise)
	risen.emit(self)


## Čistý start mozku po probuzení: WANDER kolem `_home`, žádné staré stopy, hluky ani časovače.
func _reset_brain() -> void:
	var previous := state
	state = Brain.State.WANDER
	sees_target = false
	_apply_color()
	if previous != state:
		Events.zombie_state_changed.emit(self, previous, state)
	last_known = Vector3.ZERO
	has_last_known = false
	last_dir = Vector3.ZERO
	last_noise_radius = 0.0
	last_noise_age = INF
	velocity = Vector3.ZERO
	_has_target = false
	_path_ready = false
	_pending_noise_valid = false
	_notice_progress = 0.0
	_lost_time = 0.0
	_search_time_left = 0.0
	_search_looking = false
	_search_look_elapsed = 0.0
	_attack_time_left = 0.0
	_burst_elapsed = INF
	_since_last_burst = INF
	_daze_left = 0.0
	scripted = false
	disturb_cause = -1
	_scripted_goal = Vector3.ZERO
	_scripted_speed = 0.0
	_scripted_reach = 0.0
	_scripted_arrived_sent = false
	_feed_victim = Vector3.ZERO
	_feed_elapsed = 0.0
	# Obrana (0.0.3d, pravidla 17 a 27): plné zdraví, žádné zapotácení ani odolnost.
	health = tune_health
	dead = false
	_stagger_left = 0.0
	_immunity_left = 0.0
	_knockback_vel = Vector3.ZERO
	_knockback_left = 0.0
	_hit_by = null
	_lunge_left = 0.0
	_freeze_left = 0.0
	_set_anim_paused(false)
	if _flash_left > 0.0:
		_flash_left = 0.0
		_set_flash(false)
	_reset_wander()
	_start_wander_pause()


# --- Kousač: skriptovaný režim a krmení (0.0.3c, pravidla 4, 5, 12-14) -----

## Objeví se na `at` ve skriptovaném režimu (bez vstávání, bez `risen`). Cíl dá `run_scripted`.
func appear_scripted(at: Vector3, yaw: float) -> void:
	global_position = at
	facing_yaw = yaw
	rotation.y = yaw
	_home = Wander.wander_home(at, fixed_wander_home, wander_home)
	_reset_brain()
	active = true
	visible = true
	add_to_group("zombie")
	set_physics_process(true)
	_rise_left = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	if not Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.connect(_on_noise)
	_set_scripted()


## Skriptovaný běh rychlostí `speed` po navigaci k `goal`; v dosahu `reach` zastaví a vyšle
## `scripted_arrived` (jednou). Smysly vypnuté, hráč jí neblokuje cestu.
func run_scripted(goal: Vector3, speed: float, reach: float) -> void:
	if not active:
		return
	_set_scripted()
	_scripted_goal = goal
	_scripted_speed = speed
	_scripted_reach = reach
	_scripted_arrived_sent = false
	_has_target = false
	_set_target(goal)


## Začne žrát oběť na `victim`: konec skriptovaného režimu, zmenšené smysly, stojí na místě.
func start_feeding(victim: Vector3) -> void:
	if not active:
		return
	scripted = false
	_apply_collision()
	velocity = Vector3.ZERO
	_has_target = false
	_pending_noise_valid = false
	_notice_progress = 0.0
	_feed_victim = victim
	_feed_elapsed = 0.0
	disturb_cause = -1
	facing_yaw = _yaw_to(victim)
	rotation.y = facing_yaw
	_enter_state(Brain.State.FEEDING, state, null)
	_apply_feed_pose()


## Je to žeroucí zombie (pro souseda a F3)?
func is_feeding() -> bool:
	return active and not scripted and state == Brain.State.FEEDING


## Zbytek dosahu zraku, který zombie právě má (F3 kužel): při krmení zmenšený.
func current_sight_range() -> float:
	if state == Brain.State.FEEDING:
		return Brain.feeding_sight_range(tune_sight_range, false, tune_sight_sneak_factor, tune_feed_sight_factor)
	return tune_sight_range


func _set_scripted() -> void:
	scripted = true
	_apply_collision()
	state = Brain.State.WANDER
	_apply_color()
	_pending_noise_valid = false
	_notice_progress = 0.0
	head_yaw = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO


func _tick_scripted(_delta: float) -> void:
	var speed := 0.0
	var move_dir := Vector3.ZERO
	if _flat_distance(global_position, _scripted_goal) <= _scripted_reach:
		if not _scripted_arrived_sent:
			_scripted_arrived_sent = true
			scripted_arrived.emit(self)
	elif _has_target:
		_ensure_path()
		var next_pos := _scripted_goal
		if _path_ready:
			var waypoint: Variant = _advance_path()
			if waypoint != null:
				next_pos = waypoint
		var flat := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
		if flat.length() > 0.01:
			move_dir = flat.normalized()
			speed = _scripted_speed
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed
	if move_dir != Vector3.ZERO:
		# Běží rovnou za cílem, bez pomalého otáčení (skriptovaná scénka).
		facing_yaw = atan2(-move_dir.x, -move_dir.z)
	_wander_speed = Vector2(velocity.x, velocity.z).length()
	rotation.y = facing_yaw
	# Bez kolize by gravitace propadla podlahou: výška se drží, navigace vede po rovině (BUG-14).
	velocity.y = 0.0
	move_and_slide()


## Vrstva a maska podle režimu: skriptovaný kousač nekoliduje s ničím, jinak normální (BUG-14).
func _apply_collision() -> void:
	var c := Brain.scripted_collision(scripted, _collision_layer_on, _collision_mask_on)
	collision_layer = c.x
	collision_mask = c.y


## Krmení čte hráč z kapsle: nakloněná nad oběť a rytmicky se zvedá a sklání (pravidlo 7).
func _apply_feed_pose() -> void:
	var bob := Turn.feed_bob(_feed_elapsed, Turn.FEED_BOB_AMPLITUDE, Turn.FEED_BOB_RATE)
	# Hlava je ~1,3 m od kotníků v náklonu: výchylka v m na úhel.
	_visual.rotation = Vector3(-(deg_to_rad(Turn.FEED_LEAN_DEG) + bob / 1.3), 0.0, 0.0)
	_visual.position = Vector3.ZERO


# --- Obrana (0.0.3d, docs/design/obrana.md, pravidla 17–22) ---------------

## Zásah od hráče (`hit`, HitInfo): ubere zdraví, zapotácí (s odolností) a odhodí ve směru
## `hit.dir` o `hit.knockback` m. Vrací skutečné nové zapotácení v s (0 = nezapotácela) a zapíše
## ho do `hit.stagger_applied`. Mrtvou nic nezasáhne. Vstávající zombie (proměna) jen ztrácí
## zdraví, nepotácí se ani neodlétá (leží). Kolo 2: hit-stop `hit.hitstop`.
func take_hit(hit: HitInfo) -> float:
	if dead or not active:
		return 0.0
	var attacker := hit.attacker
	var rising := _rise_left > 0.0
	var r := Melee.resolve_hit(health, _stagger_left, _immunity_left, hit.damage, 0.0 if rising else hit.stagger)
	health = r["health"]
	_hit_by = attacker
	if r["killed"]:
		hit.killed = true
		Events.zombie_hit.emit(self, attacker, hit)
		_die(attacker)
		flash_hit()
		return 0.0
	flash_hit()
	freeze(hit.hitstop)
	var new_stagger := 0.0
	if r["staggered"]:
		new_stagger = hit.stagger
		_stagger_left = r["stagger_left"]
		var dir := Vector3(hit.dir.x, 0.0, hit.dir.z)
		if dir.length() > 0.001 and hit.knockback > 0.0:
			_knockback_vel = dir.normalized() * (hit.knockback / KNOCKBACK_TIME)
			_knockback_left = KNOCKBACK_TIME
		_lunge_left = 0.0
		if _visual != null:
			_visual.rotation.x = STAGGER_TILT
			_visual.position.z = 0.0
	elif not rising and not is_staggered():
		# Zásah bez zapotácení (odolnost): o útočníkovi ví hned, bez reakční doby.
		_chase_attacker()
	hit.stagger_applied = new_stagger
	Events.zombie_hit.emit(self, attacker, hit)
	return new_stagger


## Hit-stop (pravidlo 63): zombie na `duration` s ztuhne (pohyb, mozek, časovače, klip).
func freeze(duration: float) -> void:
	_freeze_left = maxf(_freeze_left, duration)
	_set_anim_paused(_freeze_left > 0.0)


func is_frozen() -> bool:
	return _freeze_left > 0.0


## Záblesk zásahu (pravidlo 64): model i kapsle na `tune_hit_flash_time` s zbělají.
func flash_hit() -> void:
	if tune_hit_flash_time <= 0.0 or _visual == null:
		return
	_flash_left = tune_hit_flash_time
	_set_flash(true)


func is_flashing() -> bool:
	return _flash_left > 0.0


## Bílý `material_overlay` na všechno pod `Visual`; po záblesku se vrátí vzhled živé / mrtvé.
func _set_flash(on: bool) -> void:
	if on and _flash_overlay == null:
		_flash_overlay = StandardMaterial3D.new()
		_flash_overlay.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
		_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for node in _visual.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		if on:
			g.material_overlay = _flash_overlay
		else:
			g.material_overlay = _dead_overlay if dead and g != _body else null


func _set_anim_paused(on: bool) -> void:
	if _char_visual != null:
		_char_visual.anim_paused = on


## Probíhá výpad před chycením? (F3 ukazuje „VÝPAD“ a odpočet.)
func lunge_time_left() -> float:
	return _lunge_left


## Greybox výpadu (BUG-17): s nápřahem se `Visual` předklání a natahuje dopředu, ať je čitelný.
func _apply_lunge_pose() -> void:
	if _visual == null:
		return
	var k := 0.0
	if _lunge_left > 0.0 and tune_grab_windup > 0.0:
		k = clampf(1.0 - _lunge_left / tune_grab_windup, 0.0, 1.0)
	_visual.rotation.x = -LUNGE_TILT * k
	_visual.position.z = -LUNGE_REACH_OUT * k


## Ví zombie o hráči? Bonus zezadu (pravidlo 18) jen když ne.
func is_unaware() -> bool:
	return Melee.is_unaware_state(state, _rise_left > 0.0, _daze_left > 0.0, is_staggered())


func is_staggered() -> bool:
	return _stagger_left > 0.0


## Pro F3: zbývající zapotácení a odolnost (s).
func stagger_time_left() -> float:
	return _stagger_left


func immunity_time_left() -> float:
	return _immunity_left


## Odpočet zapotácení a odolnosti. Vrací true, když zapotácení právě skončilo.
func _tick_stagger(delta: float) -> bool:
	if _stagger_left <= 0.0 and _immunity_left <= 0.0:
		return false
	var t := Melee.tick_stagger(_stagger_left, _immunity_left, delta, tune_stagger_immunity)
	_stagger_left = t["stagger_left"]
	_immunity_left = t["immunity_left"]
	if t["ended"]:
		_knockback_left = 0.0
		if _visual != null:
			_visual.rotation.x = 0.0
	return t["ended"]


## Po zásahu honí útočníka bez reakční doby; sprint jen když je připravený (pravidlo 21).
func _chase_attacker() -> void:
	if dead or state == Brain.State.ATTACK or not is_instance_valid(_hit_by):
		return
	_notice_progress = tune_notice_time
	_daze_left = 0.0
	if state == Brain.State.CHASE:
		last_known = _hit_by.global_position
		has_last_known = true
		_lost_time = 0.0
		_set_target(last_known)
		return
	_enter_state(Brain.State.CHASE, state, _hit_by)


## Smrt (pravidlo 22): lehne si, zešedne, bez kolize, smyslů a skupiny `zombie`. Leží do resetu.
func _die(attacker: Node3D) -> void:
	dead = true
	health = 0.0
	_stagger_left = 0.0
	_immunity_left = 0.0
	_knockback_left = 0.0
	_lunge_left = 0.0
	_rise_left = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("zombie")
	set_physics_process(false)
	if Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.disconnect(_on_noise)
	_set_dead_look(true)
	Events.zombie_killed.emit(self, attacker)


## Vzhled mrtvé: `Visual` položený na zem (jako začátek vstávání), šedá kapsle i model.
func _set_dead_look(on: bool) -> void:
	if _visual == null:
		return
	if on:
		_visual.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		_visual.position = Vector3(0.0, 0.35, 0.0)
		if _material != null:
			_material.albedo_color = DEAD_COLOR
		if _dead_overlay == null:
			_dead_overlay = StandardMaterial3D.new()
			_dead_overlay.albedo_color = Color(DEAD_COLOR, 0.8)
			_dead_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_dead_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO
		_apply_color()
	if _char_visual != null:
		_char_visual.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	for node in _visual.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		if g != _body:
			g.material_overlay = _dead_overlay if on else null
