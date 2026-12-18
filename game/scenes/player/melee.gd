class_name PlayerMelee
extends Node
## Boj zblízka hráče (0.0.3d Obrana, docs/design/obrana.md): sebrání, výměna a upuštění
## předmětu, úder / odstrčení, zásah, opotřebení. Drží konstanty vzorců (`tune_*`, panel F1).
## Uzel `Melee` je dítě hráče, každý hráč má svůj předmět (co-op). Rozhodování je v čistých
## funkcích (`WeaponStats`, `melee_logic.gd`), tady je jen scéna: vstup, paprsky, greybox švih.

const Stats := preload("res://scripts/items/weapon_stats.gd")
const Logic := preload("res://scripts/player/melee_logic.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")
const MeleeDebug := preload("res://scenes/player/melee_debug.gd")
const ReachArc := preload("res://scenes/player/reach_arc.gd")
const Feel := preload("res://scripts/player/hit_feel_logic.gd")
const Aim := preload("res://scripts/player/aim_logic.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")
## Měření pokusu (poměr zásahů pro F3).
const Carry := preload("res://scripts/items/carry.gd")
const InvLogic := preload("res://scripts/loot/inventory_logic.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const CurtainLogic := preload("res://scripts/building/curtain_logic.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")

## READY = připravený úder čeká na zombii (sekce 12.3), cyklus ještě neběží.
enum Action { NONE, READY, SWING, PICKUP }

## Rychlost hráče (m/s), nad kterou pohyb přeruší páčení (Interiéry 20).
const DOOR_MOVE_INTERRUPT: float = 0.6
## Domov 7: zatloukat jde do 1,5 m od otvoru, natočený k němu do BOARD_ANGLE ° od směru pohledu.
const BOARD_REACH: float = 1.5
## Závěs okna: dosah E (m), pravidlo 31.
const CURTAIN_REACH: float = 2.0
const BOARD_ANGLE: float = 70.0
## Domov 11: odbité prkno se vrátí jako nový předmět z těchto dat.
const PLANK_DATA := "res://data/items/prkna.tres"
const PICKUP_SCENE := "res://scenes/items/pickup_item.tscn"
## Domov 13: tlačit jde věc, k jejímuž půdorysu má hráč do PUSH_REACH m a je k ní natočený do PUSH_ANGLE °;
## dál než PUSH_KEEP od ní tlačení skončí.
const PUSH_REACH: float = 0.7
const PUSH_ANGLE: float = 50.0
const PUSH_KEEP: float = 1.0
const BarricadeTuning := preload("res://scenes/building/barricade_tuning.gd")

## Fyzikální vrstva zdí (bit 2), stejná jako u zombie.
const WALL_MASK: int = 2
## Výška paprsku „bez zdi mezi“ (pravidlo 12), m.
const RAY_HEIGHT: float = 1.0
## Výška místa zásahu nad zemí (hrudník zombie, třísky a zvuk), m.
const HIT_POINT_HEIGHT: float = 1.1
## Místo zásahu leží o tolik blíž k hráči než střed zombie, m.
const HIT_POINT_FRONT: float = 0.25
## Ruka vůči `Visual` hráče: vpravo, ve výšce pasu, kousek před tělem.
const HAND_POSITION: Vector3 = Vector3(0.3, 1.1, -0.2)
## Upuštěný předmět leží tolik před hráčem (k nohám, ne v kapsli), m.
const DROP_AHEAD: float = 0.5
## Odstrčení: o kolik se pěst vysune dopředu (greybox), m.
const SHOVE_PUSH: float = 0.45
## Kopnutí (greybox): noha vůči `Visual` hráče v klidu a o kolik se vysune dopředu, m.
const FOOT_POSITION: Vector3 = Vector3(0.15, 0.35, -0.1)
const KICK_PUSH: float = 0.6
## Nápis síly po sebrání (12.4): výška nad hráčem (m) a zdraví zombie, když žádná ve scéně není.
const LABEL_HEIGHT: float = 2.4
const DEFAULT_ZOMBIE_HEALTH: float = 100.0
## Názvy zón podle `Logic.Zone` (F3, kolo 2B).
const ZONE_NAMES: PackedStringArray = ["NOHY", "TRUP", "HLAVA"]

@export_range(60.0, 250.0, 1.0) var tune_swing_energy: float = 120.0
@export_range(12.0, 30.0, 0.5) var tune_max_angular_speed: float = 20.0
@export_range(0.4, 0.8, 0.01) var tune_arm_length: float = 0.6
@export_range(0.1, 0.8, 0.01) var tune_arm_inertia: float = 0.35
@export_range(1.0, 2.5, 0.05) var tune_swing_arc: float = 1.6
@export_range(0.05, 0.5, 0.01) var tune_windup: float = 0.2
@export_range(0.0, 0.5, 0.01) var tune_recovery_per_inertia: float = 0.2
## Kolo 2B (pravidlo 101, log 2026-12-16): 0,3 → 0,18, páčidlo trupem 4 zásahy, hlavou 3.
@export_range(0.1, 0.6, 0.01) var tune_damage_scale: float = 0.18
@export_range(0.0, 4.0, 0.1) var tune_sharp_bonus: float = 2.0
@export_range(0.0, 0.9, 0.05) var tune_face_spread: float = 0.6
## Pravidlo 102 (telo_a_utek.md, kratší souboj): lehká zbraň (štítek `light_weapon`: nůž, lať, láhev)
## zabije vědomou zombii do trupu nejméně za tolik ran, a aspoň za tolik, aby čas zabití držel pilíř 2
## (nůž a láhev 6, lať 3). 0 = vypnuto (fyzikální poškození: nůž 9, lať 14, láhev 21 ran).
@export_range(0.0, 5.0, 1.0) var tune_light_hits: float = 3.0
## Boj jako volba (boj_jako_volba.md, pravidla 103–112). 1 = zásah ukončí švih (103–110), 0 = chování po
## pravidle 102 (A/B přepínač, pravidlo 112).
@export_range(0.0, 1.0, 1.0) var tune_hit_ends_swing: float = 1.0
## Pravidlo 103: po hit-stopu následuje jen odraz tolik s (nelze udeřit, pohyb × `tune_swing_move_slow`).
@export_range(0.05, 0.2, 0.01) var tune_hit_rebound: float = 0.1
## Pravidlo 105: nápřah lehké zbraně (štítek `light_weapon`) místo `tune_windup`, s.
@export_range(0.03, 0.15, 0.01) var tune_windup_light: float = 0.05
## Pravidlo 106: připravenost lehké zbraně po zásahu = `tune_rearm_light` + `tune_rearm_light_per_inertia` × I.
@export_range(0.15, 0.45, 0.01) var tune_rearm_light: float = 0.25
@export_range(0.0, 0.2, 0.01) var tune_rearm_light_per_inertia: float = 0.1
## Pravidlo 107 a 115: minutí (rána i kop) stojí navíc tolik s.
@export_range(0.1, 0.6, 0.05) var tune_miss_recovery: float = 0.3
@export_range(0.5, 1.0, 0.01) var tune_reach_base: float = 0.7
## Kolo 2 (pravidla 37 a 39): kužel 90 → 120°, zpomalení při švihu 0,5 → 0,7.
## Pravidlo 100 (telo_a_utek.md): úder hráče nezasekne, zpomalení při švihu 0,7 → 0,85.
@export_range(90.0, 150.0, 1.0) var tune_hit_arc: float = 120.0
@export_range(0.4, 1.0, 0.05) var tune_swing_move_slow: float = 0.85
## Pravidlo 102 (telo_a_utek.md, dokročení): úder předmětem do trupu kliknutý do tolika s po zásahu,
## který zombii nesrazil ani nezabil, posune hráče během nápřahu k zasažené zombii. 0 = vypnuto.
@export_range(0.0, 0.8, 0.05) var tune_followup_window: float = 0.5
## Pravidlo 102: nejdelší dokročení (m), jen do dosahu zbraně a jen se zombií v `tune_hit_arc`.
@export_range(0.2, 0.7, 0.05) var tune_followup_step: float = 0.45
@export_range(0.0, 10.0, 0.5) var tune_stamina_base: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_stamina_per_inertia: float = 6.0
@export_range(0.2, 1.0, 0.05) var tune_tired_damage: float = 0.5
@export_range(1.0, 2.5, 0.05) var tune_tired_slowdown: float = 1.5
@export_range(1.0, 4.0, 0.1) var tune_unaware_damage: float = 2.0
@export_range(0.01, 0.08, 0.005) var tune_stagger_per_impulse: float = 0.03
@export_range(0.0, 0.05, 0.005) var tune_stun_per_joule: float = 0.02
@export_range(1.0, 4.0, 0.1) var tune_stagger_max: float = 2.5
## Sekce 12.2 (pravidlo 79): odhoz podle tvrdosti rány E = KE × H / `tune_knockback_energy_ref`, m.
@export_range(0.0, 0.5, 0.01) var tune_knockback_min: float = 0.3
@export_range(0.5, 1.2, 0.01) var tune_knockback_max: float = 0.8
@export_range(60.0, 200.0, 5.0) var tune_knockback_energy_ref: float = 110.0
## Sekce 12 (účinek rány S): poškození, od kterého je rána „silná“ (plný cuk, bílý záblesk), HP.
## Kolo 2B (pravidlo 101): 40 → 24 spolu s `tune_damage_scale` × 0,6, účinek S předmětů beze změny.
@export_range(20.0, 60.0, 1.0) var tune_strong_hit_damage: float = 24.0
@export_range(0.0, 8.0, 0.5) var tune_hit_noise_base: float = 3.0
@export_range(0.05, 0.3, 0.01) var tune_hit_noise_per_joule: float = 0.15
@export_range(0.0, 20.0, 0.5) var tune_break_noise: float = 10.0
@export_range(0.0, 4.0, 0.1) var tune_drop_noise_per_kg: float = 1.5
@export_range(1000.0, 10000.0, 100.0) var tune_durability_energy: float = 4000.0
@export_range(0.9, 1.5, 0.05) var tune_shove_reach: float = 1.1
@export_range(0.2, 1.5, 0.05) var tune_shove_stagger: float = 0.6
@export_range(0.3, 2.0, 0.05) var tune_shove_knockback: float = 1.2
@export_range(0.0, 25.0, 0.5) var tune_shove_stamina: float = 10.0
@export_range(0.4, 1.5, 0.05) var tune_shove_cycle: float = 0.8
@export_range(0.8, 3.0, 0.05) var tune_pickup_radius: float = 1.5
@export_range(0.0, 1.5, 0.05) var tune_pickup_time: float = 0.4
## Kolo 2 (pravidlo 37): rána zasáhne i kousek za dosahem předmětu, m.
@export_range(0.0, 0.4, 0.01) var tune_reach_tolerance: float = 0.2
## Kolo 2 (pravidlo 38): jak dlouho výseč dosahu po zásahu bliká bíle, s.
@export_range(0.05, 0.3, 0.01) var tune_ring_flash_time: float = 0.12
## Kolo 2 (pravidlo 63): hit-stop při zásahu = min(max, base + per_joule × KE × H), s.
@export_range(0.0, 0.06, 0.005) var tune_hitstop_base: float = 0.03
@export_range(0.0, 0.0015, 0.0001) var tune_hitstop_per_joule: float = 0.0006
@export_range(0.05, 0.2, 0.01) var tune_hitstop_max: float = 0.1
## Sekce 12.3 (pravidla 82–84): připravený úder počká na zombii do dosahu + tolerance + tolik m,
## nejdéle `tune_ready_max` s.
@export_range(0.5, 2.5, 0.05) var tune_ready_range: float = 1.8
@export_range(0.2, 0.6, 0.01) var tune_ready_max: float = 0.4
## Sekce 12.4 (pravidlo 90): nápis „PŘEDMĚT · síla: slovo“ po sebrání (s, 0 = vypnuto) a prahy slova
## jako podíl poškození do trupu vědomé zombie a jejího `tune_health`.
@export_range(0.0, 4.0, 0.1) var tune_pickup_label_time: float = 2.0
@export_range(0.15, 0.4, 0.01) var tune_strength_strong: float = 0.2
@export_range(0.05, 0.2, 0.01) var tune_strength_medium: float = 0.1
@export_range(0.01, 0.08, 0.005) var tune_strength_weak: float = 0.03
## Sekce 14 (pravidla 107–108): puštění do `tune_aim_click_time` je klik (ukazatel nabití se ukáže až
## po něm), během nápřahu jde hráč × `tune_aim_move_slow` (pravidlo 100: 0,85 → 0,95).
@export_range(0.08, 0.25, 0.01) var tune_aim_click_time: float = 0.15
@export_range(0.5, 1.0, 0.05) var tune_aim_move_slow: float = 0.95
## Sekce 14 (pravidlo 108): nápřah do hlavy se nabíjí `tune_heavy_charge_time` × (1 + inertia × I_tot) s.
@export_range(0.25, 1.0, 0.05) var tune_heavy_charge_time: float = 0.5
@export_range(0.0, 0.8, 0.01) var tune_heavy_charge_inertia: float = 0.3
## Sekce 14 (pravidlo 109): kopnutí do nohou (pravé tlačítko). Nápřah a zotavení (s), dosah (m),
## stamina, poškození (HP) a hybnost (kg·m/s, podrazí od `Zombie.tune_trip_impulse`).
## Zotavení 1,0 s naladěno botem O1z (pravidlo 112, log 2026-12-16): s 0,45 bot ležící zombii vždy
## dorazil (KILLED 18/20), s 1,0 a kratším ležením zombie 10/20.
@export_range(0.1, 0.5, 0.01) var tune_kick_windup: float = 0.25
@export_range(0.2, 1.5, 0.05) var tune_kick_recovery: float = 1.0
@export_range(0.8, 1.5, 0.05) var tune_kick_range: float = 1.1
@export_range(0.0, 25.0, 0.5) var tune_kick_stamina: float = 12.0
@export_range(0.0, 15.0, 0.5) var tune_kick_damage: float = 5.0
@export_range(5.0, 30.0, 0.5) var tune_kick_impulse: float = 18.0
## Kolo 2B (pravidla 50–57): účinky zón, kulhání a strop jedné rány (× `tune_health` zombie).
@export_range(0.0, 1.5, 0.05) var tune_head_bonus: float = 1.0
@export_range(1.0, 2.5, 0.05) var tune_head_stun: float = 1.5
@export_range(0.0, 1.0, 0.05) var tune_head_knockback: float = 0.5
@export_range(0.3, 1.0, 0.05) var tune_legs_damage: float = 0.6
@export_range(0.0, 1.0, 0.05) var tune_legs_stagger: float = 0.5
@export_range(0.03, 0.2, 0.01) var tune_limp_per_hit: float = 0.1
@export_range(0.0, 2.0, 0.05) var tune_limp_sharp: float = 1.0
@export_range(0.3, 0.49, 0.01) var tune_max_hit_aware: float = 0.48
@export_range(0.5, 0.99, 0.01) var tune_max_hit_unaware: float = 0.95


## Konstanty vzorců pro `WeaponStats` (klíče = jména `tune_*` bez prefixu).
func params() -> Dictionary:
	var result := {}
	for prop: Dictionary in get_property_list():
		var prop_name: String = prop["name"]
		if prop_name.begins_with("tune_"):
			result[prop_name.trim_prefix("tune_")] = get(prop_name)
	return result


## Předmět v ruce (null = prázdné ruce, úder je odstrčení).
var held: PickupItem = null
## Náklad v rukou (0.0.6, štítek `cargo`: kanystr, prkna): není zbraň, takže `held` je při něm null a úder je odstrčení.
var carried: PickupItem = null
## Poslední úder pro F3: {id, origin, yaw, reach, arc, hit}. `id` roste s každým úderem,
## aby F3 poznal i opakovaný stejný úder (BUG-19).
var last_swing: Dictionary = {}
var _swing_serial: int = 0
## Údery a zásahy tohoto hráče od posledního resetu (F3, obrana kolo 2: poměr zásahů).
## Úder se počítá při zahájení (stamina strhnutá); `interrupted` = z toho zrušené chycením
## před zásahem (BUG-22).
var swings: int = 0
var hits: int = 0
var interrupted: int = 0

var _player: Player
var _pivot: Node3D
var _hand: Node3D
var _fist: MeshInstance3D
var _foot: MeshInstance3D
var _reach_arc: ReachArc
var _action: Action = Action.NONE
var _t: float = 0.0
var _profile: Dictionary = {}
var _hit_done: bool = false
## Fáze úderu pro `Logic.swing_step` (čekání, cyklus, zapamatované kliknutí, pravidla 10 a 82–87).
var _swing: Dictionary = Logic.swing_state()
## Živá zombie v kuželu do dosahu + tolerance (stav výseče, pravidlo 89).
var _in_reach: bool = false
## Směr úderu zamčený od začátku úderu do zásahu (kolo 2, pravidla 35–36).
var _locked_yaw: float = 0.0
## Směr ke kurzoru v okamžiku kliknutí (a zapamatovaného kliknutí).
var _press_yaw: float = 0.0
var _buffered_yaw: float = 0.0
var _attack_pressed: bool = false
var _attack_released: bool = false
var _kick_pressed: bool = false
## Sekce 14 (pravidla 107–108, 104): stav nápřahu (`Aim.aim_step`) a zóna připraveného / běžícího
## úderu a zapamatovaného kliknutí: HEAD = plný nápřah, TORSO = klik. Skutečnou zónu rozhodne zásah
## (`Logic.strike_zone`, ležící zombie dostane hlavu, pravidlo 110).
var _aim: Dictionary = Aim.aim_state()
var _swing_zone: int = Logic.Zone.TORSO
var _ready_zone: int = Logic.Zone.TORSO
var _buffered_zone: int = Logic.Zone.TORSO
## Běží kopnutí (pravidlo 109)? Kopnutí jde stejným cyklem úderu se statistikami `Stats.kick`.
var _kicking: bool = false
var _interact_pressed: bool = false
## Úder zapamatovaný během přebírání zbraně z batohu (pravidlo 5), provede se po `draw_left`.
var _draw_buffered: bool = false
var _drop_pressed: bool = false
var _candidate: PickupItem = null
var _pickup_target: PickupItem = null
## Dveře, u kterých běží akce hráče (Tělo a útěk 32–40, Interiéry 18–20).
var _door: Door = null
## Domov 7, 11: barikáda otvoru, u které hráč zatlouká nebo odbíjí, a prkno, které při zatloukání drží.
var _board: Node3D = null
var _curtain: Node3D = null
var _board_plank: PickupItem = null
## Domov 13–16: tlačená věc (`Pushable`) a časovač pulzů hluku šoupání.
var _push: Node3D = null
var _push_noise_t: float = 0.0
var _label: Label3D
var _label_left: float = 0.0
## Dokročení (pravidlo 102): zombie z posledního zásahu, který ji nesrazil ani nezabil, a čas od něj (s).
var _followup_target: Node3D = null
var _followup_since: float = INF
## Kliknutí přišlo do okna po zásahu (úder může začít později, po cyklu nebo z bufferu).
var _followup_click_ok: bool = false
## Plánované dokročení tohoto úderu (m, záznam `swing_start.fu`), zbytek, rychlost a ušlá vzdálenost.
var followup_plan: float = 0.0
var _followup_left: float = 0.0
var _followup_speed: float = 0.0
var _followup_done: float = 0.0
## Pravidla 103–109: zásah ukončil švih (čas švihu `_swing.t` při zásahu), stisk zapamatovaný od zásahu do
## konce připravenosti a jestli ten stisk přišel do okna dokročení.
var _hit_landed: bool = false
var _hit_t: float = 0.0
var _hit_buffer: Dictionary = Logic.hit_buffer_state()
var _from_hit_buffer: bool = false
var _hit_buffer_ok: bool = false


func _ready() -> void:
	add_to_group("tunable")
	# Zásahy hráčů se vyhodnotí dřív než rozhodování zombie (pravidlo 13).
	process_physics_priority = -10
	_player = get_parent() as Player
	if _player == null:
		set_physics_process(false)
		set_process_unhandled_input(false)
		return
	_build_hand()
	_reach_arc = ReachArc.new()
	_reach_arc.name = "ReachArc"
	add_child(_reach_arc)
	_build_label()
	if OS.is_debug_build():
		var debug := MeleeDebug.new()
		debug.name = "MeleeDebug"
		add_child(debug)


func _build_hand() -> void:
	_pivot = Node3D.new()
	_pivot.name = "HandPivot"
	_pivot.position = Vector3(0.0, HAND_POSITION.y, 0.0)
	_player.visual_root().add_child(_pivot)
	_hand = Node3D.new()
	_hand.name = "Hand"
	_hand.position = Vector3(HAND_POSITION.x, 0.0, HAND_POSITION.z)
	_pivot.add_child(_hand)
	_fist = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.12)
	_fist.mesh = box
	_fist.visible = false
	_hand.add_child(_fist)
	# Kopnutí (pravidlo 109): greybox kvádr nohy, vysune se dopředu v úrovni kolen.
	_foot = MeshInstance3D.new()
	_foot.name = "Foot"
	var foot_box := BoxMesh.new()
	foot_box.size = Vector3(0.14, 0.12, 0.26)
	_foot.mesh = foot_box
	_foot.position = FOOT_POSITION
	_foot.visible = false
	_player.visual_root().add_child(_foot)


## Nápis síly po sebrání (sekce 12.4): greybox `Label3D` nad hráčem, vidět i mimo debug build.
## Rodič `Melee` není Node3D, takže se pozice nastavuje ve světě každý snímek.
func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "PickupLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 48
	_label.outline_size = 12
	_label.pixel_size = 0.004
	_label.visible = false
	add_child(_label)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		_attack_pressed = true
	elif event.is_action_released("attack"):
		# Kolo 2B (pravidlo 40): puštění udeří, směr se bere v okamžiku puštění (35).
		_attack_released = true
	elif event.is_action_pressed("kick"):
		_kick_pressed = true
	elif event.is_action_pressed("interact"):
		_interact_pressed = true
	elif event.is_action_pressed("drop"):
		_drop_pressed = true


func _physics_process(delta: float) -> void:
	var p := params()
	if _player.is_grabbed() or _player.is_recovering():
		# Chycený hráč nemůže útočit ani sbírat (pravidlo 16); rozdělaná akce se zruší. Výjimka je
		# rvačka (0.0.3e+): LMB a RMB jdou do `Grapple`. Vzpamatování po vyproštění = bez úderu.
		if Logic.swing_interrupted(_action == Action.SWING, _hit_done):
			interrupted += 1
			Events.melee_swing_interrupted.emit(_player, _swing_item())
		_cancel_action()
		_release_door()
		_release_board()
		_release_curtain()
		_release_push()
		_forward_grapple_presses()
		_clear_presses()
		_set_candidate(null)
		_aim = Aim.aim_state()
		_clear_followup()
		_clear_hit_buffer()
		return
	if _player.is_frozen():
		# Hit-stop (pravidlo 63): časovače úderu stojí, stisky počkají na konec zastavení.
		return
	if _player.is_vaulting():
		# Přeskok (pravidla 30, 66, 67): během něj hráč neútočí ani nesbírá; LMB, RMB a E se odloží
		# do bufferu hráče (provedou se po dopadu), nebo zahodí s gestem „nejde“.
		_route_locked_presses()
		_clear_presses()
		return
	_followup_since += delta
	_tick_door()
	_tick_board()
	_tick_curtain()
	if _tick_push():
		# Pravidlo 14: při tlačení není zbraň, kop ani odstrčení; stisky se zahodí.
		_clear_presses()
		return
	if _action == Action.NONE and not is_aiming():
		_take_buffered()
	elif _action == Action.SWING or _action == Action.PICKUP:
		# Švih, kop nebo sebrání běží (tabulka 67): RMB a E se odloží, LMB během sebrání taky.
		# LMB během švihu má dosavadní zapamatované kliknutí (pravidlo 10).
		_route_locked_presses(_action == Action.PICKUP)
	elif _kick_pressed:
		# Kop během nápřahu nápřah zruší a hned kopne (tabulka 67, pravidlo 92: nápřah není past).
		# Kop během připraveného úderu (READY bez nápřahu) se zahodí s gestem.
		if is_aiming() and int(_player.call("press_body", Buf.Action.KICK)) == Buf.Result.EXECUTE:
			_cancel_aim_for_kick()
		else:
			if not is_aiming():
				_player.call("deny", Buf.Action.KICK)
			_kick_pressed = false
	if _action == Action.PICKUP:
		_t += delta
		if _t >= tune_pickup_time:
			_finish_pickup(p)
	elif _action == Action.READY and (_interact_pressed or _drop_pressed):
		# Sebrání a upuštění čekání zruší bez úderu, nic se nezapočítá (pravidlo 86).
		_cancel_action()
		_attack_pressed = false
	if _interact_pressed or _drop_pressed:
		# E a G zruší i nápřah bez úderu (pravidlo 108).
		_aim = Aim.aim_state()
		_attack_released = false
	_step_draw(delta)
	if _action != Action.PICKUP:
		_step_swing(p, _step_aim(p, delta), delta)
	if _kick_pressed and _action == Action.NONE:
		# Kopnutí (pravidlo 109) z klidu, nebo z nápřahu, který kop výš zrušil (pravidlo 92).
		_start_kick(p)
	if _action == Action.NONE:
		if _interact_pressed:
			# Pravidlo 32: E u dveří ovládá dveře, jinde sbírá. Domov 7, 11: s prknem v ruce zatlouká,
			# u zatlučených dveří odbíjí (přednost před dveřmi).
			if not _try_board() and not _try_curtain() and not _generator_claims() and not _try_push() and not _try_door():
				_start_pickup()
		elif _drop_pressed:
			drop(p)
	_clear_presses()
	_set_candidate(_find_candidate() if _action == Action.NONE else null)
	_update_in_reach(p)


## Přebírání zbraně z batohu (pravidlo 5): úder v té době se zapamatuje a provede po uplynutí (princip 8).
func _step_draw(delta: float) -> void:
	var inv := _inventory()
	if inv != null and inv.draw_left > 0.0:
		inv.draw_left = maxf(inv.draw_left - delta, 0.0)
		if _attack_pressed or _attack_released:
			_draw_buffered = true
			_attack_pressed = false
			_attack_released = false
	elif _draw_buffered:
		_draw_buffered = false
		_attack_pressed = true
		_attack_released = not Input.is_action_pressed("attack")


## Nápřah (sekce 14, pravidla 107–108): stisk a puštění LMB přes `Aim.aim_step`. Vrací zónu úderu
## (`Logic.Zone`), když tento krok úder spustil: TORSO = klik, puštění před plným nabitím, zapamatovaný
## klik nebo odstrčení; HEAD = puštění po plném nabití. Jinak −1.
func _step_aim(p: Dictionary, delta: float) -> int:
	var phase := int(_swing["phase"])
	var cycle_left := float(_profile.get("cycle", 0.0)) - float(_swing["t"]) - delta
	_aim = Aim.aim_step(_aim, delta, _attack_pressed, _attack_released, held != null, phase, cycle_left,
		charge_time(p))
	match int(_aim["fire"]):
		Aim.Fire.QUICK:
			_press_yaw = _player.aim_yaw()
			return Logic.Zone.TORSO
		Aim.Fire.HEAVY:
			_press_yaw = _player.aim_yaw()
			return Logic.Zone.HEAD
	return -1


## Doba plného nabití nápřahu drženým předmětem (pravidlo 108), s.
func charge_time(p: Dictionary = {}) -> float:
	if p.is_empty():
		p = params()
	return Aim.charge_time(float(current_stats(p)["inertia_total"]), p)


## Nabití nápřahu 0–1 (ukazatel, bot), 0 = nenapřahuje.
func charge_fraction() -> float:
	return Aim.charge_fraction(_aim, charge_time())


## Napřahuje hráč do hlavy (drží LMB s předmětem)? Zpomalí ho `tune_aim_move_slow` (pravidlo 108).
func is_aiming() -> bool:
	return bool(_aim["charging"])


## Je vidět ukazatel nabití (napřahuje déle než `tune_aim_click_time`, pravidlo 108)?
func charge_visible() -> bool:
	return is_aiming() and float(_aim["t"]) >= tune_aim_click_time


## Fáze úderu (`Logic.swing_step`): puštění úder zahájí, připravený úder počká na zombii (12.3)
## a pamatuje si zónu (104), švih běží cyklus, kliknutí na konci cyklu se zapamatuje (trup).
## `fired_zone` je zóna z `_step_aim`, −1 = nic. Tady jsou jen vedlejší účinky.
func _step_swing(p: Dictionary, fired_zone: int, delta: float) -> void:
	var fired := fired_zone >= 0
	if fired:
		# Pravidlo 109: u stisku z paměti po zásahu rozhoduje okamžik stisku, ne začátku úderu.
		_followup_click_ok = _hit_buffer_ok if _from_hit_buffer else _followup_since <= tune_followup_window
		_from_hit_buffer = false
	var before := int(_swing["phase"])
	if before == Logic.SwingPhase.SWING and fired and not _swing["buffered"]:
		_buffered_yaw = _press_yaw
		_buffered_zone = fired_zone
	var begin_yaw := _press_yaw
	var begin_zone := fired_zone
	if before == Logic.SwingPhase.READY:
		begin_yaw = _locked_yaw
		begin_zone = _ready_zone
	elif before == Logic.SwingPhase.SWING:
		begin_yaw = _buffered_yaw
		begin_zone = _buffered_zone
	var stats := current_stats(p)
	var cycle := float(_profile.get("cycle", 0.0)) if before == Logic.SwingPhase.SWING else 0.0
	var decide := func(waited: float) -> int: return _ready_decision(stats, begin_yaw, waited)
	_swing = Logic.swing_step(_swing, delta, fired, cycle, decide)
	if before == Logic.SwingPhase.SWING:
		_t = float(_profile["cycle"]) if _swing["ended"] else float(_swing["t"])
		if not _hit_done and _t >= float(_profile["hit_time"]):
			_resolve_hit(p)
		if _swing["ended"]:
			_end_swing()
		else:
			_update_swing_pose()
	if _swing["began"] and int(_swing["phase"]) == Logic.SwingPhase.READY:
		# Připravený úder (pravidlo 85): směr zamčený od kliknutí, tělo se natočí, cyklus neběží.
		_action = Action.READY
		_locked_yaw = begin_yaw
		_ready_zone = begin_zone
		_player.face_now(begin_yaw)
	if _swing["started"]:
		_start_swing(p, begin_yaw, begin_zone)


## Rozhodnutí připraveného úderu (pravidla 82–84) pro směr `yaw`: nejbližší živá zombie v kuželu.
func _ready_decision(stats: Dictionary, yaw: float, waited: float) -> int:
	var reach := float(stats["reach"])
	var target := _nearest_in_arc(yaw, reach + tune_reach_tolerance + tune_ready_range)
	return Logic.ready_decision(float(target["d"]), float(target["v_c"]), float(stats["hit_time"]), reach,
		tune_reach_tolerance, tune_ready_range, waited, tune_ready_max)


## Nejbližší živá zombie v kuželu úderu od `yaw` do `max_dist` m, bez zdi mezi: {d (INF = žádná),
## v_c = rychlost přibližování k hráči z její rychlosti, m/s, node = zombie nebo null}.
func _nearest_in_arc(yaw: float, max_dist: float) -> Dictionary:
	var origin := _player.global_position
	var best := {"d": INF, "v_c": 0.0, "node": null}
	for node in get_tree().get_nodes_in_group("zombie"):
		var z := node as Node3D
		if z == null or not z.has_method("take_hit") or z.get("dead") == true or z.get("active") == false:
			continue
		if not Logic.in_arc(origin, yaw, z.global_position, max_dist, tune_hit_arc):
			continue
		var d := Logic._flat(origin, z.global_position)
		if d >= float(best["d"]) or _wall_between(origin, z.global_position):
			continue
		var to_me := Vector3(origin.x - z.global_position.x, 0.0, origin.z - z.global_position.z)
		var v_c := 0.0
		var body := z as CharacterBody3D
		if body != null and to_me.length() > 0.001:
			v_c = Vector3(body.velocity.x, 0.0, body.velocity.z).dot(to_me.normalized())
		best = {"d": d, "v_c": v_c, "node": z}
	return best


## Stav výseče „zombie v dosahu“ (pravidlo 89), jen když je výseč vidět (předmět v ruce).
func _update_in_reach(p: Dictionary) -> void:
	_in_reach = false
	if held == null or _reach_arc == null:
		return
	var reach := float(current_stats(p)["reach"]) + tune_reach_tolerance
	var yaw := _locked_yaw if _action in [Action.SWING, Action.READY] else _player.aim_yaw()
	_in_reach = float(_nearest_in_arc(yaw, reach)["d"]) <= reach


## Výseč dosahu (pravidlo 38) se kreslí každý snímek, ať plynule sleduje kurzor.
func _process(delta: float) -> void:
	if _reach_arc == null:
		return
	_label_left = maxf(_label_left - delta, 0.0)
	_label.visible = _label_left > 0.0
	if _label.visible:
		_label.global_position = _player.global_position + Vector3(0.0, LABEL_HEIGHT, 0.0)
	var on := held != null
	var yaw := _locked_yaw if _action in [Action.SWING, Action.READY] else _player.aim_yaw()
	var reach := float(current_stats()["reach"]) if on else 0.0
	_reach_arc.set_state(_in_reach, _action == Action.READY)
	_reach_arc.set_charge(charge_fraction() if charge_visible() else 0.0)
	_reach_arc.show_arc(on, _player.global_position, yaw, reach, tune_hit_arc, delta)


func is_swinging() -> bool:
	return _action == Action.SWING


func is_picking_up() -> bool:
	return _action == Action.PICKUP


## Zpomaluje úder hráče (pravidla 103 a 104)? Švih do zásahu, odraz po zásahu a celé minutí ano, po odrazu
## je pohyb volný, i když další rána ještě není připravená. Čekající úder (12.3) zpomaluje taky.
func is_move_slowed() -> bool:
	if _action == Action.READY:
		return true
	return _action == Action.SWING and Logic.move_slowed(_hit_landed, float(_swing["t"]) - _hit_t, tune_hit_rebound)


## Čeká připravený úder na zombii (sekce 12.3)? Cyklus ještě neběží, hráč je zpomalený.
func is_ready_waiting() -> bool:
	return _action == Action.READY


## Je směr úderu zamčený (od kliknutí do zásahu, kolo 2 pravidlo 36, i během čekání 12.3)?
## Hráč se pak neotáčí.
func is_aim_locked() -> bool:
	return _action == Action.READY or (_action == Action.SWING and not _hit_done)


## Statistiky běžícího úderu: kopnutí (pravidlo 109), jinak `current_stats`.
func _swing_stats(p: Dictionary) -> Dictionary:
	return Stats.kick(p) if _kicking else current_stats(p)


## Předmět úderu pro signály: kopnutí a odstrčení = null.
func _swing_item() -> PickupItem:
	return null if _kicking else held


## Statistiky aktuálního úderu (předmět v ruce, nebo odstrčení).
func current_stats(p: Dictionary = {}) -> Dictionary:
	if p.is_empty():
		p = params()
	if held == null:
		return Stats.shove(p)
	return Stats.compute(held.data, Stats.material_constants(held.data.material), p)


## Reset pokusu (F4): prázdné ruce, nic rozdělaného. Předměty vrací `reset` ve skupině `item`.
func reset() -> void:
	_cancel_action()
	_clear_presses()
	_release_board()
	_release_curtain()
	_release_push()
	_aim = Aim.aim_state()
	_set_candidate(null)
	if held != null:
		held.reset()
	held = null
	if carried != null:
		carried.reset()
	carried = null
	_draw_buffered = false
	_label_left = 0.0
	last_swing = {}
	swings = 0
	hits = 0
	interrupted = 0
	_clear_followup()


# --- Úder --------------------------------------------------------------------

## Kopnutí (pravidlo 109): z klidu hned do cyklu (bez připraveného úderu), směr ke kurzoru.
func _start_kick(p: Dictionary) -> void:
	_kicking = true
	_swing = Logic.swing_state()
	_swing["phase"] = Logic.SwingPhase.SWING
	_start_swing(p, _player.aim_yaw(), Logic.Zone.LEGS)


func _start_swing(p: Dictionary, yaw: float, zone: int) -> void:
	# Tělo se okamžitě otočí do směru kliknutí a do zásahu v něm zůstane (pravidla 35–36).
	_locked_yaw = yaw
	_swing_zone = zone if zone >= 0 else Logic.Zone.TORSO
	_player.face_now(yaw)
	var stats := _swing_stats(p)
	var cost := float(stats["stamina"])
	var tired := not Stamina.can_afford(_player.stamina_state, cost)
	_player.stamina_state = Stamina.spend(_player.stamina_state, cost, _player.tune_regen_delay)
	# Úder se počítá teď, ne až při zásahu: i ten, který chycení přeruší (BUG-22).
	swings += 1
	_plan_followup(stats, yaw)
	Events.melee_swing_started.emit(_player, _swing_item())
	_profile = Logic.swing_profile(stats, tired, p)
	if bool(_profile.get("hit_ends", false)):
		# Pravidlo 107: běží cyklus minutí, zásah ho zkrátí na cyklus zásahu (pravidlo 103).
		_profile["cycle"] = _profile["miss_cycle"]
	_hit_landed = false
	_hit_t = 0.0
	_action = Action.SWING
	_t = 0.0
	_hit_done = false
	_fist.visible = held == null and not _kicking
	_foot.visible = _kicking


## Dokročení (pravidlo 102) při začátku úderu: kliknutí nebo začátek do okna po zásahu, úder předmětem
## do trupu. Délku dá `Logic.followup_step`, hráč ji ujde rovnoměrně do zásahu (`followup_motion`).
func _plan_followup(stats: Dictionary, yaw: float) -> void:
	followup_plan = 0.0
	_followup_left = 0.0
	_followup_done = 0.0
	var armed := _followup_click_ok
	_followup_click_ok = false
	if _followup_target == null or not is_instance_valid(_followup_target):
		return
	var since := 0.0 if armed else _followup_since
	var torso_item := held != null and not _kicking and _swing_zone == Logic.Zone.TORSO
	followup_plan = Logic.followup_step(_player.global_position, yaw, _followup_target.global_position,
		_player.input_dir, since, tune_followup_window, tune_followup_step, float(stats["reach"]), tune_hit_arc,
		torso_item)
	_followup_left = followup_plan
	_followup_speed = followup_plan / maxf(float(stats["hit_time"]), 0.05)


## Posun hráče dokročením v tomto snímku (volá `Player` po vlastním pohybu, pohyb kláves se sčítá).
## Jen do zásahu, jen do dosahu zbraně; pohyb kláves pryč od zombie zbytek dokročení zruší.
func followup_motion(delta: float) -> Vector3:
	if _followup_left <= 0.0 or _action != Action.SWING or _hit_done:
		return Vector3.ZERO
	if _followup_target == null or not is_instance_valid(_followup_target):
		_followup_left = 0.0
		return Vector3.ZERO
	var to := _followup_target.global_position - _player.global_position
	to.y = 0.0
	var away := Logic.followup_away(_player.input_dir, to)
	var d := Logic.followup_advance(_followup_left, to.length(), float(_profile.get("reach", 0.0)),
		_followup_speed, delta, away)
	_followup_left = 0.0 if away else _followup_left - d
	_followup_done += d
	if d <= 0.0 or to.length() < 0.0001:
		return Vector3.ZERO
	return to.normalized() * d


func _clear_hit_buffer() -> void:
	_hit_buffer = Logic.hit_buffer_state()
	_hit_buffer_ok = false
	_from_hit_buffer = false


func _clear_followup() -> void:
	_followup_target = null
	_followup_since = INF
	_followup_click_ok = false
	followup_plan = 0.0
	_followup_left = 0.0
	_followup_done = 0.0


func _end_swing() -> void:
	_action = Action.NONE
	_t = 0.0
	_pivot.rotation = Vector3.ZERO
	_hand.position = Vector3(HAND_POSITION.x, 0.0, HAND_POSITION.z)
	_fist.visible = false
	_foot.visible = false
	_foot.position = FOOT_POSITION
	_kicking = false


## Zásah v okamžiku `hit_time` (pravidlo 12, kolo 2 pravidlo 37): nejbližší aktivní zombie
## v kuželu od zamčeného směru, do dosahu + `tune_reach_tolerance`, bez zdi mezi.
func _resolve_hit(p: Dictionary) -> void:
	_hit_done = true
	var origin := _player.global_position
	var yaw := _locked_yaw
	var reach := float(_profile["reach"]) + tune_reach_tolerance
	var zombies: Array[Node3D] = []
	var positions: Array[Vector3] = []
	var blocked: Array = []
	for node in get_tree().get_nodes_in_group("zombie"):
		var z := node as Node3D
		if z == null or not z.has_method("take_hit"):
			continue
		zombies.append(z)
		positions.append(z.global_position)
		# Paprsek jen pro zombie v kuželu (šetří fyziku).
		var candidate := Logic.in_arc(origin, yaw, z.global_position, reach, tune_hit_arc)
		blocked.append(candidate and _wall_between(origin, z.global_position))
	# Tolerance je už v `reach` (kvůli kuželu i paprsku výše).
	var idx := Logic.select_target(origin, yaw, positions, blocked, reach, tune_hit_arc)
	_swing_serial += 1
	var charged := _swing_zone == Logic.Zone.HEAD
	last_swing = {"id": _swing_serial, "origin": origin, "yaw": yaw, "reach": reach, "arc": tune_hit_arc,
		"hit": idx >= 0, "kick": _kicking, "knocked": false,
		"zone": Logic.Zone.LEGS if _kicking else Logic.strike_zone(charged, false, held != null)}
	if idx < 0:
		# Máchnutí naprázdno: stamina už je pryč, ticho, předmět se neopotřebí.
		if _kicking:
			# Pravidlo 115: minutý kop stojí navíc `tune_miss_recovery`.
			_profile["cycle"] = Logic.kick_cycle(float(_profile["cycle"]), false, tune_miss_recovery)
		Events.melee_swing.emit(_player, _swing_item(), null, false, 0.0)
		return
	var target := zombies[idx]
	_reach_arc.flash(tune_ring_flash_time)
	var unaware: bool = target.call("is_unaware")
	var target_down: bool = target.has_method("is_down") and target.call("is_down")
	# Sekce 14 (pravidla 107–110): zónu rozhodne zásah. Kopnutí = nohy, plný nápřah = hlava, ležící
	# nebo vstávající zombie dostane každou ránu předmětem do hlavy. Poškození zóna × nic netušící ×
	# unavený se stropem jedné rány podle jejího zdraví (pravidla 50–57).
	var zp := p.duplicate()
	var health: Variant = target.get("tune_health")
	zp["health"] = float(health) if health != null else DEFAULT_ZOMBIE_HEALTH
	var tired := bool(_profile["tired"])
	var zone := Logic.Zone.LEGS
	var effect: Dictionary
	if _kicking:
		effect = Logic.kick_hit(zp, unaware, tired, target_down)
	else:
		var sharpness := held.data.sharpness if held != null and held.data != null else 0.0
		zone = Logic.strike_zone(charged, target_down, held != null)
		effect = Logic.zone_hit(current_stats(p), zone, sharpness, unaware, tired, zp)
	var hit := _make_hit(target, origin, effect, zone)
	hit.followup = _followup_done
	_followup_left = 0.0
	hits += 1
	last_swing["zone"] = zone
	last_swing["energy_h"] = hit.energy_h()
	last_swing["hitstop"] = hit.hitstop
	_player.freeze(hit.hitstop)
	target.call("take_hit", hit)
	last_swing["knocked"] = hit.knocked_down
	# Pravidlo 102: okno dokročení otevře jen zásah předmětem (ne kop ani odstrčení), který nesrazil ani nezabil.
	if held != null and not _kicking and not hit.knocked_down and not hit.killed:
		_followup_target = target
		_followup_since = 0.0
	else:
		_followup_target = null
	if bool(_profile.get("hit_ends", false)):
		# Pravidla 103–106: zásah ukončí švih, připravenost se počítá od zásahu (zahrnuje odraz).
		_hit_landed = true
		_hit_t = float(_swing["t"])
		_profile["cycle"] = _hit_t + float(_profile["rearm"])
		if _followup_target != null:
			# Pravidlo 109: okno dokročení se počítá od konce odrazu.
			_followup_since = -tune_hit_rebound
	var noise := float(_profile["hit_noise"])
	Events.noise_emitted.emit(target.global_position, noise, _player)
	Events.melee_swing.emit(_player, _swing_item(), target, not unaware, noise)
	if held != null and not _kicking:
		var full := int(current_stats(p)["durability"])
		if held.register_hit(full):
			_break_held()


# --- Rvačka při chycení (0.0.3e+, docs/design/rvacka_pri_chyceni.md) ---------------

## LMB = rána zblízka (pravidlo 11), RMB = vytrhávání (pravidlo 7). Jen během rvačky.
func _forward_grapple_presses() -> void:
	if not _player.in_grapple():
		return
	if _attack_pressed:
		_player.grapple.press_hit()
	if _kick_pressed:
		_player.grapple.press_breakout()


## Rána zblízka v rvačce (pravidlo 14) do trupu zombie `target`: poškození jako normální zásah
## předmětem × `damage_scale`, bez zapotácení, odhozu a hit-stopu (zombie drží). Počítá se do úderů
## a zásahů a opotřebí předmět. Hluk dělá rvačka sama (pravidlo 16). Vrací HitInfo (`killed`).
func grapple_hit(target: Node3D, damage_scale: float) -> HitInfo:
	if held == null or target == null or not target.has_method("take_hit"):
		return null
	var p := params()
	var stats := current_stats(p)
	_profile = Logic.swing_profile(stats, false, p)
	var zp := p.duplicate()
	var health: Variant = target.get("tune_health")
	zp["health"] = float(health) if health != null else DEFAULT_ZOMBIE_HEALTH
	var sharpness := held.data.sharpness if held.data != null else 0.0
	var effect := Logic.zone_hit(stats, Logic.Zone.TORSO, sharpness, false, false, zp)
	effect["damage"] = float(effect["damage"]) * damage_scale
	effect["stagger"] = 0.0
	effect["knockback"] = 0.0
	var hit := _make_hit(target, _player.global_position, effect, Logic.Zone.TORSO)
	hit.hitstop = 0.0
	swings += 1
	hits += 1
	Events.melee_swing_started.emit(_player, held)
	target.call("take_hit", hit)
	Events.melee_swing.emit(_player, held, target, true, 0.0)
	var full := int(stats["durability"])
	if held != null and held.register_hit(full):
		_break_held()
	return hit


## Záznam zásahu (HitInfo) z profilu úderu a drženého předmětu; hit-stop podle KE × H (pravidlo 63).
## `effect` = výsledek `Logic.zone_hit` (poškození, zapotácení, odhoz, krok kulhání) pro zónu `zone`.
func _make_hit(target: Node3D, origin: Vector3, effect: Dictionary, zone: int) -> HitInfo:
	var hit := HitInfo.new()
	var damage := float(effect["damage"])
	hit.attacker = _player
	hit.damage = damage
	hit.stagger = float(effect["stagger"])
	hit.knockback = float(effect["knockback"])
	hit.zone = zone
	hit.limp_step = float(effect["limp_step"])
	hit.kick = _kicking
	var dir := target.global_position - origin
	dir.y = 0.0
	hit.dir = dir
	hit.impulse = float(_profile["momentum"])
	hit.energy = float(_profile["energy"])
	if held != null and held.data != null and not _kicking:
		hit.material = int(held.data.material)
		hit.hardness = float(Stats.material_constants(held.data.material)["hardness"])
		hit.sharpness = held.data.sharpness
	var front := dir.normalized() * HIT_POINT_FRONT if dir.length() > 0.001 else Vector3.ZERO
	hit.point = target.global_position + Vector3(0.0, HIT_POINT_HEIGHT, 0.0) - front
	hit.hitstop = Feel.hitstop_time(hit.energy_h(), tune_hitstop_base, tune_hitstop_per_joule, tune_hitstop_max)
	# Sekce 12: účinek S (cuk, záblesk) ze skutečného poškození, tvrdost E (odhoz) z KE × H.
	hit.effect = Logic.hit_effect(damage, tune_strong_hit_damage)
	hit.hit_hardness = Logic.hit_hardness(hit.energy_h(), tune_knockback_energy_ref)
	return hit


func _wall_between(from: Vector3, to: Vector3) -> bool:
	var up := Vector3(0.0, RAY_HEIGHT, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from + up, Vector3(to.x, from.y, to.z) + up, WALL_MASK)
	return not _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Rozbití (pravidlo 25): zmizí z ruky, hluk `tune_break_noise`, prázdné ruce.
func _break_held() -> void:
	var item := held
	held = null
	var at := item.global_position
	item.break_apart()
	if tune_break_noise > 0.0:
		Events.noise_emitted.emit(at, tune_break_noise, _player)
	Events.item_broken.emit(item, at)


## Greybox švih: nápřah do strany, švih přes celý oblouk do zásahu, pak návrat do konce cyklu.
func _update_swing_pose() -> void:
	var half := tune_swing_arc * 0.5
	var windup := minf(float(_profile.get("windup", tune_windup)), float(_profile["hit_time"]))
	var hit_time := float(_profile["hit_time"])
	var cycle := maxf(float(_profile["cycle"]), hit_time + 0.001)
	var angle := 0.0
	var push := 0.0
	if _t < windup:
		var k := _t / maxf(windup, 0.001)
		angle = half * k
		push = -0.1 * k
	elif _t < hit_time:
		var k := (_t - windup) / maxf(hit_time - windup, 0.001)
		angle = lerpf(half, -half, k)
		push = lerpf(-0.1, SHOVE_PUSH, k)
	else:
		var k := clampf((_t - hit_time) / (cycle - hit_time), 0.0, 1.0)
		angle = lerpf(-half, 0.0, k)
		push = lerpf(SHOVE_PUSH, 0.0, k)
	if _kicking:
		# Kopnutí: noha vystřelí rovně dopředu, ruka s předmětem zůstane.
		_pivot.rotation.y = 0.0
		_foot.position = FOOT_POSITION + Vector3(0.0, 0.1 * push / SHOVE_PUSH, -push / SHOVE_PUSH * KICK_PUSH)
	elif held == null:
		# Odstrčení: pěst jde rovně dopředu, bez oblouku.
		_pivot.rotation.y = 0.0
		_hand.position = Vector3(HAND_POSITION.x * 0.5, 0.0, HAND_POSITION.z - push)
	else:
		_pivot.rotation.y = angle


## Pravidlo 92: RMB během drženého nápřahu nápřah zruší bez úderu (jako E, pravidlo 108) a ruší
## i připravený úder, ať kop začne ještě v tomto snímku. Držené LMB nápřah znovu nezačne (čeká na stisk).
func _cancel_aim_for_kick() -> void:
	_aim = Aim.aim_state()
	_attack_pressed = false
	_attack_released = false
	if _action == Action.READY:
		_cancel_action()


func _cancel_action() -> void:
	if _action == Action.SWING:
		_end_swing()
	_kicking = false
	_action = Action.NONE
	_t = 0.0
	_pickup_target = null
	_swing = Logic.swing_state()
	_clear_hit_buffer()


## Stisky během zámku předá bufferu hráče (`Player.press_body`, pravidla 66 a 67) a smaže je,
## ať se neprovedou ještě v tomto snímku. `with_attack` = i LMB.
func _route_locked_presses(with_attack: bool = true) -> void:
	if with_attack and _attack_pressed:
		if _action == Action.SWING and _hit_landed:
			# Pravidlo 108: od zásahu do konce připravenosti se stisk zapamatuje (nejvýš jeden).
			_hit_buffer = Logic.hit_buffer_press(_hit_buffer, float(_swing["t"]) - _hit_t, tune_hit_rebound,
				tune_followup_window)
			_hit_buffer_ok = bool(_hit_buffer["ok"])
		else:
			_player.call("press_body", Buf.Action.ATTACK)
		_attack_pressed = false
		_attack_released = false
	if _kick_pressed:
		_player.call("press_body", Buf.Action.KICK)
		_kick_pressed = false
	if _interact_pressed:
		_player.call("press_body", Buf.Action.INTERACT)
		_interact_pressed = false


## Provede stisk uložený v bufferu hráče, když je zase volno (pravidlo 66). LMB, která už není
## držená, se provede jako klik.
func _take_buffered() -> void:
	if bool(_hit_buffer["pending"]):
		# Pravidlo 108: stisk zapamatovaný po zásahu začne úder hned, jak skončí připravenost.
		_hit_buffer = Logic.hit_buffer_state()
		_from_hit_buffer = true
		_attack_pressed = true
		_attack_released = not Input.is_action_pressed("attack")
	elif _player.call("take_buffered", Buf.Action.ATTACK):
		_attack_pressed = true
		_attack_released = not Input.is_action_pressed("attack")
	elif _player.call("take_buffered", Buf.Action.KICK):
		_kick_pressed = true
	elif _player.call("take_buffered", Buf.Action.INTERACT):
		_interact_pressed = true


## Za kolik sekund skončí rozdělaná akce (švih, kop, sebrání); nápřah = INF (pravidlo 66).
func lock_left() -> float:
	if is_aiming():
		return INF
	match _action:
		Action.SWING:
			return maxf(float(_profile.get("cycle", 0.0)) - float(_swing["t"]), 0.0)
		Action.PICKUP:
			return maxf(tune_pickup_time - _t, 0.0)
	return 0.0


func _clear_presses() -> void:
	_attack_pressed = false
	_attack_released = false
	_kick_pressed = false
	_interact_pressed = false
	_drop_pressed = false


# --- Sebrání, výměna, upuštění ------------------------------------------------

## Nejbližší ležící předmět do `tune_pickup_radius`, přednost má směr natočení (pravidlo 5).
func _find_candidate() -> PickupItem:
	var items: Array[PickupItem] = []
	var positions: Array[Vector3] = []
	var blocked: Array = []
	var origin := _player.global_position
	for node in get_tree().get_nodes_in_group("item"):
		var item := node as PickupItem
		if item == null or not item.is_available():
			continue
		items.append(item)
		positions.append(item.global_position)
		# BUG-18: přes zeď sebrat nejde. Paprsek jen pro předměty v dosahu (šetří fyziku).
		var near := Logic._flat(origin, item.global_position) <= tune_pickup_radius
		blocked.append(near and _wall_between(origin, item.global_position))
	var idx := Logic.choose_pickup(origin, _player.facing_yaw, positions, tune_pickup_radius, blocked)
	return items[idx] if idx >= 0 else null


func _set_candidate(item: PickupItem) -> void:
	if item == _candidate:
		return
	if is_instance_valid(_candidate):
		_candidate.set_prompt(self, false)
	_candidate = item
	if _candidate != null:
		_candidate.set_prompt(self, true)


# --- Dveře (Tělo a útěk 32–40, Interiéry 18–20) -------------------------------

## Nejbližší dveře, které hráč může ovládat (do dosahu a ±60° od natočení, pravidlo 32).
func _find_door() -> Door:
	var best: Door = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("door"):
		var door := node as Door
		if door == null or not door.can_use(_player, _player.facing_yaw):
			continue
		var d := Logic._flat(_player.global_position, door.global_position)
		if d < best_d:
			best_d = d
			best = door
	return best


## Stisk E u dveří: spustí otevření, zavření nebo páčení. Vrací false, když žádné dveře nejsou.
func _try_door() -> bool:
	var door := _find_door()
	if door == null:
		return false
	if door.press(_player):
		_door = door
	elif door.is_boarded() or door.is_jammed():
		# Zatlučené nebo zaseklé (povolující) dveře: gesto a hláška „nejde“ jako u těžké věci.
		_player.call("deny", Buf.Action.INTERACT)
		_show_text("Blokováno")
	return true


## Běžící akce u dveří: E držené (tiché zavření, páčení), pohyb nebo útok páčení přeruší (pravidlo 20).
func _tick_door() -> void:
	if _door == null:
		return
	if not is_instance_valid(_door) or not _door.is_acting(_player):
		_door = null
		return
	var moving := Vector2(_player.velocity.x, _player.velocity.z).length() > DOOR_MOVE_INTERRUPT
	if _door.is_prying() and (moving or _attack_pressed or _kick_pressed):
		_door.interrupt(_player)
		_door = null
		return
	_door.set_held(_player, Input.is_action_pressed("interact"))


## Patří E dveřím (běžící akce u dveří, nebo dveře v dosahu a natočení)? Kontejner pak nehledá.
func door_in_use() -> bool:
	return _board != null or _door != null or _find_door() != null


## Domov 13: E u tlačitelné věci (do `PUSH_REACH` od půdorysu, natočený k ní). Těžší než `push_max_mass` =
## gesto „nejde“. Vrací true, když E patří věci.
func _try_push() -> bool:
	var best: Node3D = null
	var best_d := INF
	var me := Vector2(_player.global_position.x, _player.global_position.z)
	var fwd := Vector2(-sin(_player.facing_yaw), -cos(_player.facing_yaw))
	for node in get_tree().get_nodes_in_group("pushable"):
		var f := node as Node3D
		if f == null or not f.is_visible_in_tree() or absf(f.global_position.y - _player.global_position.y) > 1.5:
			continue
		var closest := _push_closest(f, me)
		var to := closest - me
		var d := to.length()
		if d > PUSH_REACH or d >= best_d:
			continue
		if d > 0.05 and rad_to_deg(fwd.angle_to(to.normalized())) > PUSH_ANGLE \
				and rad_to_deg(-fwd.angle_to(to.normalized())) > PUSH_ANGLE:
			continue
		best = f
		best_d = d
	if best == null:
		return false
	var t := BarricadeTuning.current(get_tree())
	if BarricadeLogic.push_speed(float(best.call("mass")), t) <= 0.0:
		_player.call("deny", Buf.Action.INTERACT)
		_show_text("moc těžké")
		return true
	_push = best
	_push_noise_t = BarricadeLogic.PUSH_NOISE_START
	return true


## Nejbližší bod půdorysu věci k bodu `p` (x, z).
func _push_closest(f: Node3D, p: Vector2) -> Vector2:
	var c := Vector2(f.global_position.x, f.global_position.z)
	var half: Vector2 = f.call("half_extents")
	var yaw := f.global_rotation.y
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	var rel := p - c
	return c + ax * clampf(rel.dot(ax), -half.x, half.x) + az * clampf(rel.dot(az), -half.y, half.y)


## Tlačí hráč? (Hráč podle toho omezí rychlost a sprint.)
func is_pushing() -> bool:
	return _push != null


## Strop rychlosti hráče při tlačení (pravidlo 13), jinak INF.
func push_speed_cap() -> float:
	if _push == null or not is_instance_valid(_push):
		return INF
	return BarricadeLogic.push_speed(float(_push.call("mass")), BarricadeTuning.current(get_tree()))


## Volá hráč před svým pohybem: věc se posune o složku kroku hráče, která do ní míří (pravidlo 16),
## a za pohybu šoupe (hluk hráče, pravidlo 15). Hráč pak dojde do uvolněného místa.
func push_step(delta: float) -> void:
	if _push == null or not is_instance_valid(_push):
		return
	var me := Vector2(_player.global_position.x, _player.global_position.z)
	var step := Vector2(_player.velocity.x, _player.velocity.z) * delta
	var c := Vector2(_push.global_position.x, _push.global_position.z)
	var m := BarricadeLogic.push_motion(me, step, c, _push.call("half_extents"), _push.global_rotation.y)
	var moved := Vector3.ZERO
	if m != Vector2.ZERO:
		moved = _push.call("push_by", Vector3(m.x, 0.0, m.y))
	var t := BarricadeTuning.current(get_tree())
	var r := BarricadeLogic.push_noise_step(_push_noise_t, moved.length() > 0.001, delta,
		float(t["push_noise_interval"]))
	_push_noise_t = float(r["timer"])
	if bool(r["emit"]):
		Events.noise_emitted.emit(_push.global_position, float(t["push_noise"]), _player)


## Rozdělané tlačení: puštění E, odchod od věci nebo její zánik ho ukončí (pravidlo 14). Vrací true, dokud trvá.
func _tick_push() -> bool:
	if _push == null:
		return false
	if not is_instance_valid(_push):
		_push = null
		return false
	var me := Vector2(_player.global_position.x, _player.global_position.z)
	if not Input.is_action_pressed("interact") or _push_closest(_push, me).distance_to(me) > PUSH_KEEP:
		_release_push()
		return false
	return true


func _release_push() -> void:
	if _push != null and is_instance_valid(_push):
		_push.call("commit")
	_push = null


## Domov 7, 9, 11: E u otvoru (do `BOARD_REACH`, natočený k němu). Vrací true, když E patří otvoru
## (úkon začal, nebo gesto „nejde“); false = E patří dveřím nebo sebrání.
func _try_board() -> bool:
	var plank := hand_item()
	var has_plank := plank != null and plank.data != null and plank.data.tags.has("barricade")
	var has_hammer := _has_tag("hammer")
	var best: Node3D = null
	var best_d := INF
	var best_kind := BarricadeLogic.Work.NONE
	for node in get_tree().get_nodes_in_group("opening_barricade"):
		var b := node as Node3D
		var owner_node := b.get_parent() as Node3D if b != null else null
		if owner_node == null or not owner_node.is_visible_in_tree() \
				or absf(b.global_position.y - _player.global_position.y) > 2.0:
			continue
		if not DoorLogic.can_use(_player.global_position, _player.facing_yaw, b.global_position, BOARD_REACH,
				BOARD_ANGLE):
			continue
		var is_door := owner_node is Door
		var door_state := int(owner_node.get("state")) if is_door else -1
		var t: Dictionary = b.call("tune")
		var kind := BarricadeLogic.work_kind(has_plank, has_hammer, is_door, door_state, int(b.get("boards")),
			int(t["boards_max"]))
		if kind == BarricadeLogic.Work.NONE:
			continue
		var d := Logic._flat(_player.global_position, b.global_position)
		if d < best_d:
			best_d = d
			best = b
			best_kind = kind
	if best == null:
		return false
	if best_kind == BarricadeLogic.Work.DENY:
		_player.call("deny", Buf.Action.INTERACT)
		_show_text("bez kladiva nejde" if not has_hammer else "víc prken se nevejde")
		return true
	var done := _on_boarded if best_kind == BarricadeLogic.Work.BOARD else _on_unboarded
	if not bool(best.call("start_work", _player, best_kind, done)):
		_player.call("deny", Buf.Action.INTERACT)
		return true
	_board = best
	_board_plank = plank if best_kind == BarricadeLogic.Work.BOARD else null
	return true


## Rozdělaný úkon u otvoru: E držené, pohyb, útok nebo výměna prkna v ruce ho přeruší (pravidlo 7).
func _tick_board() -> void:
	if _board == null:
		return
	if not is_instance_valid(_board) or not bool(_board.call("is_working", _player)):
		_board = null
		_board_plank = null
		return
	var moving := Vector2(_player.velocity.x, _player.velocity.z).length() > DOOR_MOVE_INTERRUPT
	var swapped := _board_plank != null and hand_item() != _board_plank
	if moving or swapped or _attack_pressed or _kick_pressed:
		_release_board()
		return
	_board.call("set_work_held", _player, Input.is_action_pressed("interact"))


## Závěs okna (0.0.9b, pravidla 31–34): E do `CURTAIN_REACH` od okna. Zakryté okno E odhrne hned,
## odkryté se zakrývá držením E. Přednost má zatloukání prken (`_try_board` běží dřív).
func _try_curtain() -> bool:
	var best: Node3D = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("window_curtain"):
		var c := node as Node3D
		if c == null or not c.is_visible_in_tree() or not bool(c.call("usable")) \
				or absf(c.global_position.y - _player.global_position.y) > 2.5:
			continue
		var d := Logic._flat(_player.global_position, c.global_position)
		if d <= CURTAIN_REACH and d < best_d:
			best_d = d
			best = c
	if best == null:
		return false
	if CurtainLogic.press_kind(bool(best.get("covered"))) == CurtainLogic.Press.UNCOVER:
		best.call("uncover", _player)
	elif bool(best.call("start_cover", _player)):
		_curtain = best
	else:
		_player.call("deny", Buf.Action.INTERACT)
	return true


## Zakrývání: E držené a stát, pohyb, útok nebo kopnutí ho ruší (pravidlo 32).
func _tick_curtain() -> void:
	if _curtain == null:
		return
	if not is_instance_valid(_curtain) or not bool(_curtain.call("is_working", _player)):
		_curtain = null
		return
	var moving := Vector2(_player.velocity.x, _player.velocity.z).length() > DOOR_MOVE_INTERRUPT
	if moving or _attack_pressed or _kick_pressed:
		_release_curtain()
		return
	_curtain.call("set_held", _player, Input.is_action_pressed("interact"))


func _release_curtain() -> void:
	if _curtain != null and is_instance_valid(_curtain):
		_curtain.call("interrupt", _player)
	_curtain = null


## Agregát v dosahu E (0.0.9b): E patří jemu (tankování, spuštění), melee nesbírá.
func _generator_claims() -> bool:
	for node in get_tree().get_nodes_in_group("generator"):
		if node.has_method("claims") and bool(node.call("claims", _player)):
			return true
	return false


func _release_board() -> void:
	if _board != null and is_instance_valid(_board):
		_board.call("interrupt_work", _player)
	_board = null
	_board_plank = null


## Prkno přibité: zmizí z ruky (vrátí se až s resetem pokusu, jako vypitá láhev).
func _on_boarded() -> void:
	if _board_plank != null and hand_item() == _board_plank:
		consume_hand()
	_board_plank = null


## Prkno odbité (pravidlo 11): vrátí se hráči do prázdné ruky, jinak spadne k nohám.
func _on_unboarded() -> void:
	var item := (load(PICKUP_SCENE) as PackedScene).instantiate() as PickupItem
	item.data = load(PLANK_DATA) as ItemData
	var parent := get_tree().current_scene if get_tree().current_scene != null else _player.get_parent()
	parent.add_child(item)
	item.global_position = _player.global_position
	if hand_item() == null:
		_equip(item)
		Events.item_picked.emit(_player, item)
		Events.inventory_changed.emit(_player)
	else:
		item.drop_at(_drop_point(item))


## Má hráč předmět s tagem `tag` v ruce nebo v batohu?
func _has_tag(tag: String) -> bool:
	var hand := hand_item()
	if hand != null and hand.data != null and hand.data.tags.has(tag):
		return true
	var inv := _inventory()
	if inv == null:
		return false
	for it: Variant in inv.slots:
		var pi := it as PickupItem
		if pi != null and pi.data != null and pi.data.tags.has(tag):
			return true
	return false


func _release_door() -> void:
	if _door != null and is_instance_valid(_door):
		_door.set_held(_player, false)
		_door.interrupt(_player)
	_door = null


func _start_pickup() -> void:
	var item := _find_candidate()
	# Neprohledaný kontejner blíž než předmět: E patří hledání (0.0.6, `LootContainer`), ne sebrání.
	var container := LootContainer.nearest(get_tree(), _player.global_position, tune_pickup_radius)
	if container != null and (item == null or container.edge_distance(_player.global_position)
			< Logic._flat(_player.global_position, item.global_position)):
		return
	if item == null:
		return
	_pickup_target = item
	_action = Action.PICKUP
	_t = 0.0
	if tune_pickup_time <= 0.0:
		_finish_pickup(params())


## Batoh hráče (0.0.6), null = hráč ho nemá (starší scény).
func _inventory() -> Inventory:
	return _player.get("inventory") as Inventory if _player != null else null


## Předmět v ruce: náklad, nebo zbraň (null = prázdné ruce).
func hand_item() -> PickupItem:
	return carried if carried != null else held


## Veřejně: dá `item` rovnou do ruky bez sebrání (ladění, boti, scénáře). Dosavadní věc v ruce zůstane viset,
## proto volat jen s prázdnou rukou. `null` nedělá nic.
func give_in_hand(item: PickupItem) -> void:
	if item == null:
		return
	_equip(item)


## Vezme `item` do ruky: náklad (`cargo`) do `carried`, jinak do `held`. Předchozí věc musí být už pryč.
func _equip(item: PickupItem) -> void:
	var inv := _inventory()
	held = null
	carried = null
	if inv != null and Carry.is_cargo(item.data, inv.carry_params()):
		carried = item
	else:
		held = item
	item.attach_to(_hand, _player)


## Dokončí sebrání podle `InventoryLogic.pickup` (pravidlo 4): prázdná ruka bere do ruky, další malé věci jdou do
## batohu, plno = výměna s rukou (stará věc spadne k nohám), moc těžké = gesto „nejde“ (pravidlo 32).
func _finish_pickup(p: Dictionary) -> void:
	var item := _pickup_target
	_action = Action.NONE
	_t = 0.0
	_pickup_target = null
	if item == null or not item.is_available():
		return
	var inv := _inventory()
	if inv == null:
		if hand_item() != null:
			drop(p)
		_equip(item)
		Events.item_picked.emit(_player, item)
		_show_pickup_label(p)
		return
	var cp := inv.carry_params()
	var cur := hand_item()
	var cur_packable := cur != null and Carry.is_packable(cur.data, cp)
	var r := InvLogic.pickup(item, Carry.class_of(item.data, cp), inv.view(), cur, cur_packable)
	match StringName(r["result"]):
		&"deny":
			_player.call("deny", Buf.Action.INTERACT)
			_show_text("%s: příliš těžké, jde jen tlačit" % item.data.display_name)
			return
		&"slot":
			inv.stash(item, int(r["slot"]))
			Events.item_picked.emit(_player, item)
			_show_text("%s do batohu (%d)" % [item.data.display_name, int(r["slot"]) + 1])
			return
		&"swap":
			drop(p)
		_:
			if int(r["slot"]) >= 0 and cur != null:
				held = null
				carried = null
				inv.stash(cur, int(r["slot"]))
	_equip(item)
	Events.item_picked.emit(_player, item)
	_show_pickup_label(p)
	Events.inventory_changed.emit(_player)


## Spotřebuje věc v ruce (vypití): zmizí, vrátí se až s resetem pokusu.
func consume_hand() -> void:
	var item := hand_item()
	held = null
	carried = null
	if item != null:
		item.break_apart()
		Events.inventory_changed.emit(_player)


## Klávesa 1–8 (pravidlo 5): výměna ruky s místem batohu. Vrací false, když nejde (gesto „nejde“).
func swap_slot(index: int) -> bool:
	var inv := _inventory()
	if inv == null or _player.is_grabbed() or _player.is_recovering() or _player.is_vaulting():
		return false
	if _action == Action.READY:
		_cancel_action()
	if _action != Action.NONE:
		_player.call("deny", Buf.Action.INTERACT)
		return false
	if is_aiming():
		_aim = Aim.aim_state()
		_attack_released = false
	var cp := inv.carry_params()
	var cur := hand_item()
	var cur_packable := cur != null and Carry.is_packable(cur.data, cp)
	var r := InvLogic.swap_slot(inv.view(), cur, cur_packable, index)
	if not bool(r["ok"]):
		_player.call("deny", Buf.Action.INTERACT)
		return false
	var incoming := r["hand"] as PickupItem
	held = null
	carried = null
	if cur != null:
		inv.stash(cur, index)
	else:
		inv.clear_slot(index)
	if incoming != null:
		_equip(incoming)
		inv.draw_left = inv.tune_draw_time if held != null else 0.0
		_show_pickup_label(params())
	else:
		inv.draw_left = 0.0
	Events.inventory_changed.emit(_player)
	return true


## Krátký text nad hráčem (`tune_pickup_label_time` s).
func _show_text(text: String) -> void:
	if _label == null or tune_pickup_label_time <= 0.0:
		return
	_label.text = text
	_label_left = tune_pickup_label_time
	Events.item_label_shown.emit(_player, text)


## Nápis „PŘEDMĚT · síla: slovo“ a nápadné vlastnosti na `tune_pickup_label_time` s (pravidla 90, 91). Slovo podle poškození
## do trupu vědomé zombie (bez únavy) a zdraví zombie ve scéně.
func _show_pickup_label(p: Dictionary) -> void:
	if held == null and carried != null and carried.data != null:
		_show_text("%s: náklad, bez zbraně a pomaleji" % carried.data.display_name)
		return
	if held == null or held.data == null or tune_pickup_label_time <= 0.0 or _label == null:
		return
	var stats := current_stats(p).duplicate()
	# Síla podle skutečné rány do trupu (pravidlo 102 zvedá lehké zbraně).
	var lp := p.duplicate()
	lp["health"] = _zombie_health()
	var frac := Stats.strength_fraction(Logic.light_damage(stats, lp), _zombie_health())
	# Křehkost (pravidlo 91) podle zbývající výdrže, ne plné.
	stats["durability"] = held.durability_left(int(stats["durability"]))
	_label.text = Stats.pickup_label(held.data.display_name, Stats.strength_word(frac, p), Stats.item_traits(stats))
	_label_left = tune_pickup_label_time
	Events.item_label_shown.emit(_player, _label.text)


## `tune_health` první zombie ve scéně (všechny mají stejné), jinak `DEFAULT_ZOMBIE_HEALTH`.
func _zombie_health() -> float:
	for node in get_tree().get_nodes_in_group("zombie"):
		var health: Variant = node.get("tune_health")
		if health != null:
			return float(health)
	return DEFAULT_ZOMBIE_HEALTH


## Položí držený předmět k nohám (G, pravidlo 7) s hlukem podle hmotnosti a materiálu.
func drop(p: Dictionary = {}) -> void:
	var item := hand_item()
	if item == null:
		return
	if p.is_empty():
		p = params()
	var noise := float(Stats.compute(item.data, Stats.material_constants(item.data.material), p)["drop_noise"])
	held = null
	carried = null
	var at := _drop_point(item)
	item.drop_at(at)
	if noise > 0.0:
		Events.noise_emitted.emit(at, noise, _player)
	Events.item_dropped.emit(_player, item)


## BUG-18: první místo z `Logic.drop_candidates`, kam nevede zeď a kde předmět nebude ve zdi.
func _drop_point(item: PickupItem) -> Vector3:
	var origin := _player.global_position
	var candidates := Logic.drop_candidates(origin, _player.facing_yaw, DROP_AHEAD)
	var space := _player.get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = (item.data.size if item.data != null else Vector3.ONE * 0.1) - Vector3.ONE * 0.01
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = WALL_MASK
	var blocked: Array = []
	for at in candidates:
		query.transform = item.ground_transform(at)
		var through_wall := at.distance_to(origin) > 0.001 and _wall_between(origin, at)
		blocked.append(through_wall or not space.intersect_shape(query, 1).is_empty())
	return Logic.pick_drop_point(candidates, blocked)


# --- Debug (F3) ----------------------------------------------------------------

## Loot v F3 (pravidlo 33): ruka, třída nesení, batoh, nejbližší kontejner.
func loot_debug_text() -> String:
	var inv := _inventory()
	if inv == null:
		return ""
	var cp := inv.carry_params()
	var item := hand_item()
	var hand := "–"
	if item != null:
		hand = "%s [%s]%s" % [item.data.display_name, Carry.class_name_cs(Carry.class_of(item.data, cp)),
			" NÁKLAD" if carried != null else ""]
	var names: Array[String] = []
	for it: Variant in inv.view():
		names.append(String((it as PickupItem).data.id) if it != null else "·")
	var text := "ruka: %s  |  batoh %d/%d: %s  |  přebírání %.2f s" % [hand, inv.count(), inv.tune_pack_slots,
		" ".join(names), inv.draw_left]
	var container := LootContainer.nearest(get_tree(), _player.global_position, 3.0)
	if container != null:
		var field := container.field
		text += "\nkontejner %s (%s) postup %.2f bohatost %.2f" % [container.container_id, container.kind,
			container.progress, float(field.call("richness_at", container.global_position, container.zone_id))
			if field != null else 1.0]
	return text


## Řádek pro F3: držený předmět a jeho vypočtené statistiky (pravidlo 33).
func debug_text() -> String:
	var p := params()
	var st := current_stats(p)
	var label := "holé ruce (odstrčení)"
	var dur := "–"
	if held != null:
		label = held.data.display_name
		var full := int(st["durability"])
		dur = "%d/%d" % [held.durability_left(full), full]
	var tired := ""
	if _action == Action.SWING and bool(_profile.get("tired", false)):
		tired = "  UNAVENÝ ÚDER"
	elif _action == Action.READY:
		tired = "  ČEKÁ %.2f s" % float(_swing["waited"])
	var last := "–"
	if not last_swing.is_empty():
		last = "naprázdno"
		if bool(last_swing["hit"]):
			var zone := int(last_swing["zone"])
			last = "%s %s%s  KE×H %.0f J  hit-stop %.2f s" % ["KOPNUTÍ" if bool(last_swing["kick"]) else "ZÁSAH",
				ZONE_NAMES[zone], "  " + Logic.down_word(zone) if bool(last_swing["knocked"]) else "",
				last_swing["energy_h"], last_swing["hitstop"]]
	var cycle_text := "%.2f s" % float(st["cycle"])
	if bool(st.get("hit_ends", false)):
		cycle_text = "zásah %.2f s / minutí %.2f s" % [st["cycle"], st["miss_cycle"]]
	return "%s: dmg %.1f  dosah %.2f m  cyklus %s  stamina %.1f  hluk %.1f m  výdrž %s%s\n" % [
		label, st["damage"], st["reach"], cycle_text, st["stamina"], st["hit_noise"], dur, tired] \
		+ "poslední úder: %s  |  zásahy %d/%d (%s), přerušeno %d\n" % [last, hits, swings,
			Brain.hit_ratio_text(swings, hits), interrupted] \
		+ "nápřah do hlavy: %.2f s%s" % [charge_time(p),
			"  NABÍJÍ %d %%" % roundi(charge_fraction() * 100.0) if is_aiming() else ""]
