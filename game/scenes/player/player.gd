class_name Player
extends CharacterBody3D
## Hráč v greyboxu: chůze, běh, sprint, plížení se staminou a hlukem po krocích.
## Pohyb je relativní ke kameře, takže W jde vždy „nahoru“ na obrazovce.
## V chůzi, plížení a ve stoje se postava otáčí k ukazateli myši (jako v Path of Exile); v běhu
## a sprintu po směru pohybu a ke kurzoru jen při úderu (Tělo a útěk, pravidlo 62).

const Stamina := preload("res://scripts/player/stamina.gd")
const Footsteps := preload("res://scripts/player/footsteps.gd")
const SprintInput := preload("res://scripts/player/sprint_input.gd")
const Vault := preload("res://scripts/level/vault_logic.gd")
const Motion := preload("res://scripts/player/player_motion.gd")
const StaminaRing := preload("res://scenes/player/stamina_ring.gd")
const BodyLean := preload("res://scripts/anim/body_lean.gd")
const PlayerBodySound := preload("res://scenes/player/player_body_sound.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")
const MoveMetrics := preload("res://scripts/player/move_metrics.gd")
const View := preload("res://scripts/player/view_logic.gd")
const DarkBump := preload("res://scripts/player/dark_bump.gd")
## Výška dechu nad zemí (m), u hlavy.
const BREATH_HEIGHT: float = 1.5

@export var tune_walk_speed: float = 3.5
## Běh (Tělo a útěk, pravidlo 1): stejně rychle jako zombie v CHASE, honičku rozhoduje prostředí.
@export_range(4.0, 6.0, 0.05) var tune_run_speed: float = 4.5
@export var tune_sprint_speed: float = 6.5
@export var tune_sneak_speed: float = 1.6
## Poloměr hluku kroku plížení (m), výchozí 2 m z GDD. BUG-25: ladí riziko útoku zezadu; bot O7
## při 1,8–2,0 zasáhne nic netušící zombii ve ~40 % pokusů, při ≤ 1,5 skoro vždy.
@export_range(0.5, 3.0, 0.05) var tune_sneak_step_noise: float = 2.0
## Čtyři zrychlení (pravidlo 70, nahrazuje `tune_acceleration`), m/s²: rozjezd pod chůzí, zrychlení nad
## chůzí, zpomalení (i po puštění kláves) a ztráta rychlosti kolmé nebo proti novému směru (zatáčka, obrat).
@export_range(30.0, 120.0, 1.0) var tune_accel_initial: float = 60.0
@export_range(10.0, 40.0, 0.5) var tune_accel: float = 20.0
@export_range(25.0, 80.0, 1.0) var tune_decel: float = 45.0
@export_range(40.0, 120.0, 1.0) var tune_reverse_accel: float = 70.0
## Výdrž (pravidla 3–5), dřív konstanty `Stamina`. Pravidlo 61: sprint 15/s, prodleva 0,5 s, vyčerpání
## končí na 15.
@export_range(1.0, 4.0, 0.1) var tune_run_drain: float = 2.0
@export_range(15.0, 35.0, 0.5) var tune_sprint_drain: float = 15.0
@export_range(8.0, 25.0, 0.5) var tune_stamina_regen: float = 15.0
@export_range(0.5, 2.0, 0.05) var tune_regen_delay: float = 0.5
@export_range(15.0, 50.0, 1.0) var tune_unlock_at: float = 15.0
## Unavený běh vyčerpaného hráče (pravidlo 58), m/s: pomalejší než zombie v CHASE, rychlejší než chůze.
@export_range(3.5, 4.5, 0.05) var tune_tired_run_speed: float = 4.0
## Hluk kroku běhu (m) a interval kroků (s), pravidlo 2.
@export_range(10.0, 14.0, 0.5) var tune_run_step_noise: float = 12.0
@export_range(0.35, 0.5, 0.01) var tune_run_step_interval: float = 0.42
## Krok (hluk i zvuk) jen při skutečné rychlosti aspoň této (m/s), proti zdi se nekrokuje (pravidlo 72).
@export_range(0.2, 1.5, 0.05) var tune_step_min_speed: float = 0.5
## Zvuky těla jen pro hráče (pravidla 77, 78), dB: krok v běhu (plížení −18, chůze −6, sprint +3 proti
## němu) a dopad po přeskoku (unavený +4).
@export_range(-30.0, 0.0, 0.5) var tune_step_volume_db: float = -12.0
@export_range(-30.0, 0.0, 0.5) var tune_land_volume_db: float = -8.0
## Ovládání sprintu (pravidla 8–12): 0 = A (ťuk Shiftu = běh, držení = sprint), 1 = B (Shift = běh,
## dvojité ťuknutí směru = sprint), 2 = HOLD (jen držený Shift = běh, bez sprintu). Platí hned.
@export_range(0, 2, 1) var tune_sprint_scheme: int = 0
@export_range(0.15, 0.3, 0.01) var tune_sprint_tap_time: float = 0.2
@export_range(0.2, 0.4, 0.01) var tune_sprint_double_tap: float = 0.3
## Rychlost natáčení ke kurzoru (kolo 2 obrany, pravidlo 39: 12 → 25).
@export_range(10.0, 40.0, 0.5) var tune_turn_speed: float = 25.0
## Pravidlo 62: 1 = v běhu, unaveném běhu a sprintu natočení po směru pohybu (ke kurzoru jen úder,
## nápřah a kop), 0 = vždy ke kurzoru jako dřív. Celé číslo, protože panel F1 neumí bool.
@export_range(0, 1, 1) var tune_face_move_when_running: int = 1
## Smysly (smysly.md, pravidla 2–4): rychlost otáčení pohledu ke kurzoru (°/s), odklon pohledu od směru
## pohybu zadarmo (°) a násobič rychlosti při pohledu přesně dozadu (od volného úhlu k 180° lineárně).
## Nahrazuje `tune_backpedal_factor` (pravidlo 63 obrany).
@export_range(180.0, 1440.0, 10.0) var tune_view_turn_speed: float = 720.0
@export_range(0.0, 120.0, 1.0) var tune_look_free_angle: float = 90.0
@export_range(0.4, 1.0, 0.01) var tune_look_back_factor: float = 0.7
## Zorné pole (pravidla 7–15): střed (poloviční úhel °, dosah m), periferie (úhel °, dosah m), blízký
## dotek (m; 0 = za zády opravdu nic), plynulé mizení a držení proti blikání (s), vyhodnocení (Hz).
@export_range(30.0, 80.0, 1.0) var tune_view_half_angle: float = 55.0
@export_range(60.0, 140.0, 1.0) var tune_view_peripheral_angle: float = 100.0
@export_range(10.0, 30.0, 0.5) var tune_view_range: float = 20.0
@export_range(3.0, 20.0, 0.5) var tune_view_peripheral_range: float = 10.0
@export_range(0.0, 4.0, 0.1) var tune_view_sense_radius: float = 1.5
@export_range(0.0, 0.5, 0.01) var tune_view_fade_time: float = 0.15
@export_range(0.0, 0.4, 0.01) var tune_view_hold_time: float = 0.12
@export_range(5.0, 30.0, 1.0) var tune_view_update_rate: float = 15.0
## Čitelnost skrytých postav (pravidla 28–35): síla a šířka okraje ztmavení mimo pohled (0 = vypnuto), doba
## doznívání obrysu poslední polohy (s, 0 = bez obrysu) a počet jeho kuliček.
@export_range(0.0, 0.8, 0.01) var tune_view_shade_alpha: float = 0.35
@export_range(0.5, 8.0, 0.1) var tune_view_shade_soft: float = 3.0
## Barva ztmavení (ne černá, režisér 2026-12-17); alfu určuje `tune_view_shade_alpha`. Panel F1 umí jen čísla,
## barva se mění v inspektoru. Stejný tón má kryt místností v interiérech (0.0.5a).
@export var tune_view_shade_color: Color = DayClock.SHADE_TINT
@export_range(0.0, 6.0, 0.1) var tune_view_memory_time: float = 2.5
@export_range(20, 120, 1) var tune_view_memory_dots: int = 60
## Stín za překážkami (pravidla 37–40): náběh stínu za lícem překážky (m, 0 = ostrá hrana) a nejvyšší
## frekvence přepočtu (Hz; počítá se jen při pohybu, otočení pohledu nebo změně překážek).
@export_range(0.0, 3.0, 0.05) var tune_view_shadow_soft: float = 0.5
@export_range(15.0, 60.0, 1.0) var tune_view_shadow_rate: float = 60.0
## Režim viditelnosti (zivy_svet.md, pravidla 29–32): 0 = zorné pole, 1 = normální viditelnost (mimo pole
## tmavá silueta s jasem a neprůhledností níž). Průhled budov a ztmavení platí v obou režimech.
@export_range(0, 1, 1) var tune_view_mode: int = 0
@export_range(0.1, 0.4, 0.01) var tune_view_silhouette_luma: float = 0.2
@export_range(0.3, 1.0, 0.05) var tune_view_silhouette_alpha: float = 0.6
## Obloučky slyšených, neviděných zvuků (pravidla 42–49): poloměr kruhu kolem hráče (m), doba doznění (s),
## rozmazání směru (± °) a síla (0 = vypnuto).
@export_range(1.5, 5.0, 0.1) var tune_sound_cue_radius: float = 2.5
@export_range(0.3, 2.0, 0.05) var tune_sound_cue_time: float = 0.8
@export_range(0.0, 45.0, 1.0) var tune_sound_cue_spread: float = 20.0
@export_range(0.0, 1.0, 0.05) var tune_sound_cue_alpha: float = 0.6
## Jen F3: sytost ducha skryté postavy.
@export_range(0.0, 1.0, 0.05) var tune_view_ghost_alpha: float = 0.25
## Pravidlo 64: největší náklon těla podle zrychlení (°) a rychlost jeho vyhlazení (1/s). Jen obraz.
@export_range(0.0, 15.0, 0.5) var tune_lean_max: float = 8.0
## Unavený běh: shrbení dopředu navíc k náklonu (°, pravidlo 69).
@export_range(0.0, 20.0, 0.5) var tune_tired_hunch: float = 10.0
@export_range(4.0, 20.0, 0.5) var tune_lean_speed: float = 10.0
## Přeskok (Tělo a útěk, pravidla 27–31): dosah od hrany (m), největší úhel pohybu k překážce (°),
## od jaké vzdálenosti se hrana zvýrazní (m), doba přeskoku a unaveného přeskoku (s), cena ve výdrži
## a hluk (m).
@export_range(0.6, 1.5, 0.05) var tune_vault_reach: float = 1.0
@export_range(30.0, 60.0, 1.0) var tune_vault_angle: float = 45.0
@export_range(1.0, 3.0, 0.1) var tune_vault_hint_distance: float = 2.0
@export_range(0.3, 0.7, 0.01) var tune_vault_time: float = 0.45
@export_range(0.6, 1.2, 0.05) var tune_vault_tired_time: float = 0.8
@export_range(5.0, 20.0, 1.0) var tune_vault_stamina: float = 10.0
@export_range(8.0, 16.0, 0.5) var tune_vault_noise: float = 12.0
## Odezva na každý stisk (pravidla 65, 66): gesto „nejde“ = cuk vizuálu do strany (m) na dobu (s);
## buffer vstupu (s), stisk, jehož zámek skončí do té doby, se provede později (0 = bez bufferu).
@export_range(0.0, 0.15, 0.005) var tune_deny_shake: float = 0.06
# Náraz ve tmě (0.0.9b, proud_a_voda.md pravidla 42–45).
## Od jaké míry noci `n` platí tma pro náraz (za soumraku se nenaráží).
@export_range(0.3, 0.8, 0.05) var tune_dark_min_n: float = 0.5
## Nejmenší rychlost do věci (m/s), aby se narazilo.
@export_range(2.0, 4.0, 0.1) var tune_dark_bump_speed: float = 3.0
## Polovina kuželu pohledu (°), kde hráč věc „cítí“ a při chůzi do ní nenarazí.
@export_range(30.0, 90.0, 1.0) var tune_dark_feel_angle: float = 50.0
## Dosah hluku nárazu (m).
@export_range(8.0, 20.0, 0.5) var tune_dark_bump_noise: float = 14.0
## Odstup nárazů na tutéž věc (s).
@export_range(0.5, 4.0, 0.1) var tune_dark_bump_cooldown_s: float = 1.5
@export_range(0.05, 0.25, 0.01) var tune_deny_time: float = 0.12
@export_range(0.0, 0.3, 0.01) var tune_input_buffer: float = 0.15
## Pravidlo 94: buffer jen pro přeskok (s), ať hráč, kterému hrana blikla, k ní stihne doběhnout.
@export_range(0.0, 0.5, 0.01) var tune_vault_buffer: float = 0.3
## Od jakého úhlu mezi pohybem a natočením je chůze pozpátku (pravidlo 63), °.
const BACKPEDAL_ANGLE_DEG: float = 110.0
## Natočení kamery kolem osy Y (radiány). Nastavuje CameraRig.
var camera_yaw: float = deg_to_rad(45.0)
# Držení úhlu pohybu při otočce kamery (BUG-35).
var _prev_camera_yaw: float = deg_to_rad(45.0)
var _held_move_yaw: float = 0.0
var _move_yaw_hold: bool = false
var _prev_dirs: int = 0
## Stav staminy (viz Stamina). Čte ho debug overlay.
var stamina_state: Dictionary = Stamina.initial()
## Režim pohybu v posledním kroku (Stamina.Mode). Čte ho debug overlay.
var current_mode: Stamina.Mode = Stamina.Mode.IDLE
## Drží hráč plížení (Ctrl)? I ve stoje (BUG-16 kolo 2): pro blízký smysl zombie se počítá jako plížení.
var sneak_held: bool = false
## Jde hráč pozpátku (pravidlo 63)? Čte ho `PlayerVisual` (klip pozpátku) a overlay. Jen animace.
var backpedaling: bool = false
## Kam se hráč dívá (smysly, pravidlo 1): yaw, který sleduje kurzor rychlostí `tune_view_turn_speed`.
## Jediný zdroj pravdy pro zorné pole i F3; tělo se otáčí zvlášť (`facing_yaw`).
var view_yaw: float = 0.0
## Násobič rychlosti z ohlédnutí v posledním kroku (1 = bez ceny), pro záznam a F3.
var look_factor: float = 1.0
## Den / noc (0.0.8): nastavuje `DayNight` každý snímek. `view_factor` = násobič dosahu zraku hráče ve tmě,
## `concealment` = skrytost 0–1, `sight_factor` = kolik dosahu zraku zůstane zombiím (`1 − effect · c`), `lit` = hráč
## stojí ve světle (baterka, kaluž lampy, okno). Bez `DayNight` je den: 1, 0, 1, false.
var view_factor: float = 1.0
var flashlight: Flashlight = null
var concealment: float = 0.0
var sight_factor: float = 1.0
var lit: bool = false
## Je hráč uvnitř budovy (z `Events.player_room_changed`)? Pro náraz ve tmě.
var indoors: bool = false
var _bump_cooldowns: Dictionary = {}
var _dark_hint_said: bool = false
## Poslední směr vstupu z kláves vůči kameře (vodorovně, délka 0–1), pro záznam pokusů.
var input_dir: Vector3 = Vector3.ZERO
## Kam postava hledí (yaw ve světě, 0 = do -Z). Čte ho budoucí kužel výhledu / světlo / zbraň.
var facing_yaw: float = 0.0
## Stav výkladu Shiftu a směrů (`SprintInput`): přepínač běhu, ťuknutí.
var sprint_input: Dictionary = SprintInput.initial()
## Zbývající doba chycení zombií (s). Dokud je > 0, hráč se nemůže hýbat (zástupná rvačka).
var grab_time_left: float = 0.0
## Obrana 12.5: chycení v aréně drží až do resetu (`hold_grab`).
var _held: bool = false
## Mrtvý po rvačce (0.0.3e+), do `reset_to`.
var _dead: bool = false
## Rvačka při chycení (0.0.3e+, `TurnScenario.grab_mode`): co chycení udělá. 0 = drží do resetu
## (obrana 12.5, `hold_grab`), 1 = rvačka (`Grapple`), 2 = chycení z 0.0.3 (pustí po 2 s).
const GRAB_HOLD: int = 0
const GRAB_GRAPPLE: int = 1
const GRAB_LEGACY: int = 2
var grab_mode: int = GRAB_GRAPPLE
## Rvačka při chycení: dítě `Grapple`, vzniká v `_ready`.
var grapple: PlayerGrapple = null
## Batoh (0.0.6 Loot), vytvořený v `_ready`.
var inventory: Inventory = null
## Potřeby (0.0.6 Loot): žízeň, kašel, pití.
var needs: Needs = null
## Kolikrát byl hráč chycen od startu scény. Čte ho debug overlay.
var grab_count: int = 0
## Kolikrát hráč přeskočil od startu scény (F3).
var vault_count: int = 0
## Místo bufferu akcí tělem (pravidlo 66, `InputBuffer`): mezerník, LMB, RMB, E. Čte ho i `Melee`.
var input_slot: Dictionary = Buf.empty_slot()

@onready var _visual: Node3D = $Visual
## Boj zblízka (0.0.3d): dítě `Melee`, když ho scéna má (bez něj hráč jen chodí).
@onready var melee: PlayerMelee = get_node_or_null("Melee") as PlayerMelee

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
## Výška oblouku přeskoku (m), jen vzhled.
const VAULT_HOP: float = 0.5
var _step_timer: float = 0.0
## Zbývající hit-stop (obrana kolo 2, pravidlo 63), s. Zastaví jen tohoto hráče, ne svět.
var _freeze_left: float = 0.0
## Probíhající přeskok: odkud kam, uplynulý čas, doba (s) a rychlost po dopadu (m/s).
var _vaulting: bool = false
var _vault_from: Vector3 = Vector3.ZERO
var _vault_to: Vector3 = Vector3.ZERO
var _vault_t: float = 0.0
var _vault_duration: float = 0.0
## Unavený přeskok (pro hlasitost dopadu, pravidlo 78).
var _vault_tired: bool = false
var _vault_exit_speed: float = 0.0
## Náklon vizuálu (předklon, úklon) a vodorovná rychlost minulého snímku (pravidlo 64).
var _lean: Vector2 = Vector2.ZERO
var _lean_prev_velocity: Vector3 = Vector3.ZERO
## Oddychování vyčerpaného hráče (pravidlo 60), vzniká v `_ready`.
var _breath: PlayerBreath = null
## Oblouk výdrže (pravidlo 59), pulzuje při gestu u Shiftu (65).
var _ring: StaminaRing = null
## Měření pohybu a počitadla stisků za pokus (pravidlo 89), nuluje je `Events.attempt_started`.
var _move_metrics: Dictionary = MoveMetrics.initial()
var _press_counts: Dictionary = MoveMetrics.press_counts()
## Bílá čárka na zemi před postavou se zapnutým přepínačem běhu (pravidlo 69), vzniká v `_ready`.
var _run_mark: MeshInstance3D = null
## Čas od posledního gesta „nejde“ (s), INF = žádné.
var _deny_elapsed: float = INF
## Mezerník stisknutý v tomto snímku ve volném stavu (vyhodnotí `_update_vault`).
var _vault_pressed_now: bool = false
@onready var _char_visual: CharacterVisual = get_node_or_null("Visual/PlayerVisual") as CharacterVisual


## Papírová mapa je otevřená: hráč stojí (0.0.10, start_a_finale.md pravidlo 19).
var _map_open: bool = false


func _ready() -> void:
	add_to_group("player")
	add_to_group("tunable")
	Events.player_room_changed.connect(_on_dark_room_changed)
	# Výdrž u postavy (pravidlo 59), i mimo debug build.
	_ring = StaminaRing.new()
	_ring.name = "StaminaRing"
	add_child(_ring)
	# Dech vyčerpaného hráče (pravidlo 60), jen zvuk, žádný hluk pro zombie.
	_breath = PlayerBreath.new()
	_breath.name = "Breath"
	_breath.position = Vector3(0.0, BREATH_HEIGHT, 0.0)
	add_child(_breath)
	# Zvuky těla (pravidla 65, 77, 78), jen pro hráče.
	var body_sound := PlayerBodySound.new()
	body_sound.name = "BodySound"
	add_child(body_sound)
	# Baterka z opasku (den_noc.md 0.0.8), vlastní každému hráči; bez předmětu je nečinná.
	flashlight = Flashlight.new()
	flashlight.name = "Flashlight"
	add_child(flashlight)
	# Zorné pole hráče (smysly, pravidla 6–15), vlastní každému hráči.
	var field := ViewField.new()
	field.name = "ViewField"
	add_child(field)
	var scape := SoundScape.new()
	scape.name = "SoundScape"
	add_child(scape)
	# Obloučky slyšených, neviděných zvuků (smysly, pravidla 42–49).
	var cues := SoundCues.new()
	cues.name = "SoundCues"
	add_child(cues)
	_build_run_mark()
	# Rvačka při chycení (0.0.3e+): tune_* rvačky jsou v F1 pod `Grapple`.
	grapple = PlayerGrapple.new()
	grapple.name = "Grapple"
	add_child(grapple)
	inventory = Inventory.new()
	inventory.name = "Inventory"
	add_child(inventory)
	needs = Needs.new()
	needs.name = "Needs"
	add_child(needs)
	Events.action_denied.connect(_on_action_denied)
	Events.press_resolved.connect(_on_press_resolved)
	Events.attempt_started.connect(_on_attempt_started)
	Events.map_toggled.connect(func(open: bool) -> void: _map_open = open)


func _physics_process(delta: float) -> void:
	# Stisky se čtou i během hit-stopu a přeskoku (pravidla 66, 67).
	_poll_presses(delta)
	if is_dead():
		# Rvačka (pravidla 17 a 23): mrtvý leží, nic se nehýbe, F4 ho vrátí.
		velocity = Vector3.ZERO
		return
	if _freeze_left > 0.0:
		# Hit-stop: pohyb, stamina, kroky i natáčení stojí (časovače úderu zastaví `Melee`).
		_freeze_left = maxf(_freeze_left - delta, 0.0)
		_set_anim_paused(_freeze_left > 0.0)
		return
	grab_time_left = grab_step(grab_time_left, delta)
	if _vaulting:
		# Shift a směry se čtou i během přeskoku: režim po dopadu určí výstupní rychlost (pravidlo 71).
		_update_mode(_input_direction(), delta, false)
		_tick_vault(delta)
		_update_lean(Vector3.ZERO, delta)
		return
	var direction := _input_direction()
	# Během rvačky se výdrž neobnovuje (pravidlo 6 rvačky), ubírá ji jen `Grapple`.
	_update_mode(direction, delta, not in_grapple())

	if not is_grabbed() and not is_recovering() and _update_vault(direction):
		return

	view_yaw = View.step_view_yaw(view_yaw, aim_yaw(), tune_view_turn_speed, delta)
	# Cena ohlédnutí (pravidla 3–5): násobí cílovou rychlost před akcelerací, odezva kláves zůstává okamžitá.
	var back := 1.0 if is_grabbed() else View.look_slow_factor(direction, view_yaw, tune_look_free_angle,
		tune_look_back_factor)
	look_factor = back
	backpedaling = moving_backward(current_mode, direction, facing_yaw)
	var horizontal := Motion.accel_step(velocity, direction * _move_speed() * back, tune_walk_speed,
		motion_params(), delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= _gravity * delta

	if melee != null:
		# Domov 16: tlačená věc se posune dřív, hráč pak dojde do uvolněného místa.
		melee.push_step(delta)
	var pre_slide := velocity
	move_and_slide()
	_check_dark_bump(pre_slide, delta)
	if melee != null:
		# Dokročení po zásahu (pravidlo 102): posun k zombii navíc ke klávesám, zastaví ho překážka.
		var follow: Vector3 = melee.followup_motion(delta)
		if follow != Vector3.ZERO:
			move_and_collide(follow)
	_move_metrics = MoveMetrics.step(_move_metrics, Vector2(velocity.x, velocity.z),
		Vector2(direction.x, direction.z), _move_speed() * back, tune_run_speed, tune_sprint_speed, delta)
	var flat_velocity := Vector3(velocity.x, 0.0, velocity.z)
	_update_lean((flat_velocity - _lean_prev_velocity) / delta, delta)

	var footstep := Footsteps.step(_step_timer, current_mode, delta, tune_run_step_interval,
		flat_velocity.length(), tune_step_min_speed)
	_step_timer = footstep["timer"]
	if footstep["stepped"]:
		Events.noise_emitted.emit(global_position,
			Footsteps.radius(current_mode, tune_sneak_step_noise, tune_run_step_noise) * _noise_mult(), self)
		Events.player_stepped.emit(self, current_mode)

	# Od začátku úderu do zásahu je směr zamčený, tělo se za myší neotáčí (kolo 2, pravidlo 36).
	var locked: bool = melee != null and melee.is_aim_locked()
	var target_yaw: Variant = null
	if not locked:
		target_yaw = facing_target(current_mode, tune_face_move_when_running != 0, _in_combat(), cursor_yaw(),
			direction)
	if target_yaw != null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, tune_turn_speed * delta)
		facing_yaw = _visual.rotation.y


func _on_dark_room_changed(player: Node3D, building_id: String, floor_index: int, _room_id: String) -> void:
	if player == self:
		indoors = building_id != "" and floor_index >= 0


## Tma pro náraz (pravidlo 42) tohoto hráče.
func is_dark_here() -> bool:
	return DarkBump.is_dark(indoors, DayClock.night(Events.daylight), tune_dark_min_n, lit)


## Náraz ve tmě (pravidla 43–45): dotyk `bump_prop` po pohybu. Hluk, ne pád; rychlost hráče se nemění.
func _check_dark_bump(pre_slide: Vector3, delta: float) -> void:
	_bump_cooldowns = DarkBump.tick_cooldowns(_bump_cooldowns, delta)
	var dark := is_dark_here()
	if dark and not _dark_hint_said:
		_dark_hint_said = true
		Events.item_label_shown.emit(self, "Potmě opatrně.")
	if not dark:
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var prop := hit.get_collider() as Node3D
		if prop == null or not prop.is_in_group("bump_prop") or _bump_cooldowns.has(prop.get_instance_id()):
			continue
		var into := maxf(-hit.get_normal().dot(Vector3(pre_slide.x, 0.0, pre_slide.z)), 0.0)
		var angle := DarkBump.angle_to_view_deg(view_yaw, global_position, prop.global_position)
		if not DarkBump.should_bump(true, current_mode, into, angle, tune_dark_bump_speed, tune_dark_feel_angle):
			continue
		_bump_cooldowns[prop.get_instance_id()] = tune_dark_bump_cooldown_s
		Events.noise_emitted.emit(prop.global_position, tune_dark_bump_noise, self)
		Events.dark_bumped.emit(self, prop, angle)
		break


## Požadovaný směr pohybu z kláves vůči kameře (chycený hráč stojí). Poslední hodnotu drží `input_dir`
## (záznam pokusů, tools/feel_curves.py).
func _input_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if is_grabbed() or _map_open:
		input = Vector2.ZERO
	# BUG-35: při otočce Q/R drží úhel pohybu z doby před ní, dokud se nezmění sada kláves.
	var dirs := held_dirs()
	var rotating := absf(wrapf(camera_yaw - _prev_camera_yaw, -PI, PI)) > 0.00001
	var was_holding := _move_yaw_hold
	_move_yaw_hold = next_move_hold(dirs, _prev_dirs, was_holding, rotating)
	if not was_holding and _move_yaw_hold:
		_held_move_yaw = _prev_camera_yaw
	_prev_dirs = dirs
	_prev_camera_yaw = camera_yaw
	input_dir = camera_relative(input, _held_move_yaw if _move_yaw_hold else camera_yaw)
	return input_dir


## Výklad Shiftu a směrů (`SprintInput`) a režim pohybu. `spend` = krok výdrže a dech (ne během přeskoku).
func _update_mode(direction: Vector3, delta: float, spend: bool) -> void:
	sneak_held = Input.is_action_pressed("sneak")
	var dirs := 0 if is_grabbed() else held_dirs()
	if direction.length_squared() <= 0.001:
		dirs = 0
	sprint_input = SprintInput.tick(sprint_input, tune_sprint_scheme, Input.is_action_pressed("sprint"), dirs,
		sneak_held, delta, tune_sprint_tap_time, tune_sprint_double_tap)
	var requested: Stamina.Mode = sprint_input["mode"]
	if is_recovering() and (requested == Stamina.Mode.RUN or requested == Stamina.Mode.SPRINT):
		# Vzpamatování po vyproštění (pravidlo 18 rvačky): jen chůze.
		requested = Stamina.Mode.WALK
	elif melee != null and bool(melee.is_pushing()) \
			and (requested == Stamina.Mode.RUN or requested == Stamina.Mode.SPRINT):
		# Tlačení nábytku (Domov, pravidlo 14): bez sprintu.
		requested = Stamina.Mode.WALK
	current_mode = Stamina.effective_mode(stamina_state, requested)
	if spend:
		stamina_state = Stamina.step(stamina_state, requested, delta, stamina_params())
		if needs != null:
			# Vyschlý hráč má nižší strop výdrže (pravidlo 25).
			stamina_state["value"] = minf(float(stamina_state["value"]), needs.stamina_cap())
		_breath.update(Stamina.is_exhausted(stamina_state))


## Náklon vizuálu podle skutečného zrychlení (pravidlo 64). Jen `Visual.rotation.x/z`:
## kolize, `facing_yaw` ani směr úderu se nemění. Skok rychlosti (zeď, konec přeskoku) utne strop.
func _update_lean(accel: Vector3, delta: float) -> void:
	# Plný náklon odpovídá obratu (pravidlo 70: reference je `tune_reverse_accel`).
	var goal := BodyLean.target(accel, facing_yaw, tune_reverse_accel, deg_to_rad(tune_lean_max))
	goal.x += hunch(current_mode, tune_tired_hunch)
	_lean = BodyLean.step(_lean, goal, tune_lean_speed, delta)
	_lean_prev_velocity = Vector3(velocity.x, 0.0, velocity.z)
	_visual.rotation.x = _lean.x
	_visual.rotation.z = _lean.y


## Zvýraznění hran a start přeskoku (pravidla 28–31, 66). Hrana se zvýrazní jen s pohybem k ní.
## Mezerník (právě teď nebo z bufferu) přeskočí, když jsou podmínky splněné; stisk ve volném stavu
## u hrany do `tune_vault_hint_distance`, kde podmínky ještě neplatí, se uloží do bufferu a hrana blikne.
## Vrací true, když přeskok začal.
func _update_vault(direction: Vector3) -> bool:
	var pressed := _vault_pressed_now
	_vault_pressed_now = false
	var chosen: Vaultable = null
	if direction.length_squared() > 0.001:
		var angle := deg_to_rad(tune_vault_angle)
		var best := INF
		for node in get_tree().get_nodes_in_group("vaultable"):
			var v := node as Vaultable
			if v == null or not v.can_vault(global_position, direction, tune_vault_hint_distance, angle):
				continue
			v.hint()
			var d := float(v.crossing(global_position)["distance"])
			if d <= tune_vault_reach and d < best:
				best = d
				chosen = v
	var can_go := chosen != null and _can_start_vault()
	if pressed:
		if can_go:
			_start_vault(chosen)
			return true
		var near := _nearest_edge()
		if near != null:
			near.flash()
			_defer(Buf.Action.VAULT)
		return false
	if can_go and Buf.holds(input_slot, Buf.Action.VAULT):
		_take(Buf.Action.VAULT)
		_start_vault(chosen)
		return true
	return false


## Nejbližší přelezitelná hrana do `tune_vault_hint_distance` bez ohledu na směr pohybu, nebo null.
func _nearest_edge() -> Vaultable:
	var nearest: Vaultable = null
	var best := INF
	for node in get_tree().get_nodes_in_group("vaultable"):
		var v := node as Vaultable
		if v == null or not Vault.is_vaultable_size(v.size):
			continue
		var c := v.crossing(global_position)
		var d := float(c["distance"])
		if bool(c["in_span"]) and d <= tune_vault_hint_distance and d < best:
			best = d
			nearest = v
	return nearest


# --- Odezva na stisk (pravidla 65–67) ------------------------------------------

## Stisky mezerníku a Shiftu, krok místa bufferu a jeho propadnutí. Volá se první ve snímku.
func _poll_presses(delta: float) -> void:
	_vault_pressed_now = false
	if is_grabbed():
		# Chycen: mezerník a E se zahodí bez gesta, uložený stisk taky (tabulka 67).
		input_slot = Buf.clear(input_slot)
		return
	input_slot = Buf.tick(input_slot, delta)
	var expired := int(input_slot["expired"])
	if expired >= 0:
		deny(expired)
	if Input.is_action_just_pressed("sprint") and Stamina.is_exhausted(stamina_state):
		# Vyčerpaný hráč: unavený běh a gesto, oblouk výdrže pulzne (pravidla 65, 68).
		deny(Buf.Action.SPRINT)
	if Input.is_action_just_pressed("vault"):
		_press_vault()


## Mezerník podle tabulky 67: ve volném stavu ho vyhodnotí `_update_vault`, jinak odložit / zahodit.
## Bez přelezitelné hrany poblíž nedělá nic (ani gesto).
func _press_vault() -> void:
	if _nearest_edge() == null:
		return
	if press_body(Buf.Action.VAULT) == Buf.Result.EXECUTE:
		_vault_pressed_now = true


## Řádek tabulky 67, ve kterém hráč právě je.
func buffer_state() -> int:
	var busy: bool = melee != null and (bool(melee.is_swinging()) or bool(melee.is_picking_up()))
	var aiming: bool = melee != null and bool(melee.is_aiming())
	return Buf.player_state(is_grabbed(), is_frozen(), _vaulting, false, busy, aiming)


## Za kolik sekund skončí všechny zámky, které teď drží akce tělem (hit-stop, přeskok, švih, kop,
## sebrání; držený nápřah = INF).
func lock_left() -> float:
	var left := _freeze_left
	if _vaulting:
		left += maxf(_vault_duration - _vault_t, 0.0)
	if melee != null:
		left += float(melee.lock_left())
	return left


## Stisk akce tělem `action` (`Buf.Action`) podle pravidel 66 a 67. Odložený se uloží do místa,
## zahozený zahraje gesto. Vrací `Buf.Result`; EXECUTE = volající ho provede hned sám.
func press_body(action: int) -> int:
	var result := Buf.decide(buffer_state(), action, lock_left(), buffer_for(action))
	match result:
		Buf.Result.DEFER:
			_defer(action)
		Buf.Result.DROP:
			deny(action)
	return result


## Vezme z místa uložený stisk `action`, když tam je (provede ho volající). Započte ho jako provedený
## z bufferu (pravidlo 89).
func take_buffered(action: int) -> bool:
	if not Buf.holds(input_slot, action):
		return false
	_take(action)
	return true


## Buffer pro stisk `action`: přeskok `tune_vault_buffer` (94), ostatní `tune_input_buffer` (66).
func buffer_for(action: int) -> float:
	return Buf.buffer_for(action, tune_input_buffer, tune_vault_buffer)


func _defer(action: int) -> void:
	input_slot = Buf.store(input_slot, action, buffer_for(action))
	Events.press_resolved.emit(self, action, Buf.Outcome.DEFERRED)


func _take(action: int) -> void:
	input_slot = Buf.clear(input_slot)
	Events.press_resolved.emit(self, action, Buf.Outcome.BUFFERED)


## Gesto „nejde“ (pravidlo 65) pro stisk `kind` (`Buf.Action`). Chycený hráč gesto nehraje.
func deny(kind: int) -> void:
	if is_grabbed():
		return
	Events.press_resolved.emit(self, kind, Buf.Outcome.DROPPED)
	Events.action_denied.emit(self, kind)


func _on_press_resolved(player: Node3D, kind: int, outcome: int) -> void:
	if player == self:
		_press_counts = MoveMetrics.count_press(_press_counts, kind, outcome)


func _on_attempt_started(_index: int, _quick: bool) -> void:
	_move_metrics = MoveMetrics.initial()
	_press_counts = MoveMetrics.press_counts()


## Měření za pokus pro F2 `[auto]` a záznam pokusu (pravidlo 89): {"move": průměry, "presses": počty}.
func metrics_record() -> Dictionary:
	return {"move": MoveMetrics.summary(_move_metrics), "presses": _press_counts.duplicate(true)}


func _on_action_denied(player: Node3D, kind: int) -> void:
	if player != self:
		return
	_deny_elapsed = 0.0
	if kind == Buf.Action.SPRINT and _ring != null:
		_ring.pulse()


## Shrbení unaveného běhu (rad, záporné = dopředu jako předklon `BodyLean`), jinak 0 (pravidlo 69).
static func hunch(mode: Stamina.Mode, hunch_deg: float) -> float:
	return -deg_to_rad(hunch_deg) if mode == Stamina.Mode.TIRED_RUN else 0.0


## Je vidět čárka přepínače běhu? Jen varianta A se zapnutým přepínačem (pravidlo 69).
static func run_mark_visible(scheme: int, sprint_state: Dictionary) -> bool:
	return scheme == SprintInput.SCHEME_A and bool(sprint_state.get("toggle", false))


## Délka (m) a odstup čárky přepínače běhu před středem postavy (m).
const RUN_MARK_LENGTH: float = 0.4
const RUN_MARK_AHEAD: float = 0.9
const RUN_MARK_HEIGHT: float = 0.02


func _build_run_mark() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.01, RUN_MARK_LENGTH)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_run_mark = MeshInstance3D.new()
	_run_mark.name = "RunMark"
	_run_mark.mesh = mesh
	_run_mark.material_override = mat
	_run_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_run_mark.visible = false
	add_child(_run_mark)


## Čárka leží na zemi ve směru natočení postavy (vizuál i mimo debug build).
func _update_run_mark() -> void:
	if _run_mark == null:
		return
	_run_mark.visible = run_mark_visible(tune_sprint_scheme, sprint_input) and not _vaulting
	if _run_mark.visible:
		var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
		_run_mark.position = forward * RUN_MARK_AHEAD + Vector3(0.0, RUN_MARK_HEIGHT, 0.0)
		_run_mark.rotation = Vector3(0.0, facing_yaw, 0.0)


## Gesto „nejde“ jen vizuálem (kolize se nehýbe): posun do strany v rámci natočení postavy.
## K tomu čárka přepínače běhu (pravidlo 69).
func _process(delta: float) -> void:
	_update_run_mark()
	if _deny_elapsed == INF:
		return
	_deny_elapsed += delta
	var off := Buf.deny_offset(_deny_elapsed, tune_deny_time, tune_deny_shake)
	# Výšku drží kulhání zraněného (rvačka, pravidlo 22).
	var y := _visual.position.y
	_visual.position = Basis(Vector3.UP, facing_yaw) * Vector3(off, 0.0, 0.0)
	_visual.position.y = y
	if _deny_elapsed >= tune_deny_time:
		_deny_elapsed = INF
		_visual.position = Vector3(0.0, y, 0.0)


## Přeskok jde jen bez rozdělaného úderu a sbírání (pravidlo 30).
func _can_start_vault() -> bool:
	if melee == null:
		return true
	return not melee.is_swinging() and not melee.is_picking_up()


func _start_vault(v: Vaultable) -> void:
	var c := v.crossing(global_position)
	_vault_from = global_position
	_vault_to = c["landing"]
	_vault_to.y = global_position.y
	_vault_t = 0.0
	var value := float(stamina_state["value"])
	_vault_duration = Vault.duration(value, tune_vault_stamina, tune_vault_time, tune_vault_tired_time)
	var tired := value < tune_vault_stamina
	_vault_tired = tired
	stamina_state = Stamina.spend(stamina_state, tune_vault_stamina, tune_regen_delay)
	_vault_exit_speed = Vector3(velocity.x, 0.0, velocity.z).length()
	_vaulting = true
	vault_count += 1
	velocity = Vector3.ZERO
	Events.noise_emitted.emit(global_position, tune_vault_noise * _noise_mult(), self)
	Events.player_vaulted.emit(self, tired)


## Krok přeskoku: oblouk přes překážku, bez řízení, útoku a sbírání; chycení ho ukončí na bližší
## straně. Po dopadu pokračuje ve směru přeskoku rychlostí, kterou měl před skokem, nejvýš ale cílem
## režimu, který právě drží (pravidlo 71).
func _tick_vault(delta: float) -> void:
	_vault_t += delta
	var k := _vault_t / maxf(_vault_duration, 0.01)
	if is_grabbed():
		k = 0.0 if k < 0.5 else 1.0
	global_position = Vault.arc(_vault_from, _vault_to, k, VAULT_HOP)
	velocity = Vector3.ZERO
	if k < 1.0 and not is_grabbed():
		return
	_vaulting = false
	if not is_grabbed():
		Events.player_landed.emit(self, _vault_tired)
		var dir := (_vault_to - _vault_from)
		dir.y = 0.0
		velocity = dir.normalized() * Motion.exit_speed(_vault_exit_speed, _move_speed())


## Přeskakuje hráč právě překážku? (Melee pak nepřijímá stisky.)
func is_vaulting() -> bool:
	return _vaulting


## Laditelná čísla výdrže pro `Stamina.step` (pravidlo 4).
func stamina_params() -> Dictionary:
	# Žízeň (0.0.6, pravidlo 25) zpomaluje jen obnovu výdrže, ne odezvu.
	var regen := tune_stamina_regen * (needs.regen_mult() if needs != null else 1.0)
	return Stamina.params(tune_run_drain, tune_sprint_drain, regen, tune_regen_delay, tune_unlock_at)


## Laditelná čísla zrychlení pro `Motion.accel_step` (pravidlo 70).
func motion_params() -> Dictionary:
	return Motion.params(tune_accel_initial, tune_accel, tune_decel, tune_reverse_accel)


## Bity držených směrů (`SprintInput.DIR_*`) pro dvojité ťuknutí varianty B.
static func held_dirs() -> int:
	var dirs := 0
	if Input.is_action_pressed("move_forward"):
		dirs |= SprintInput.DIR_FORWARD
	if Input.is_action_pressed("move_back"):
		dirs |= SprintInput.DIR_BACK
	if Input.is_action_pressed("move_left"):
		dirs |= SprintInput.DIR_LEFT
	if Input.is_action_pressed("move_right"):
		dirs |= SprintInput.DIR_RIGHT
	return dirs


## Bojuje hráč (nápřah, úder, kopnutí, čekající úder)? Pak se i v běhu otáčí ke kurzoru (pravidlo 62).
func _in_combat() -> bool:
	if melee == null:
		return false
	return melee.is_aiming() or melee.is_swinging() or melee.is_ready_waiting()


## Kam se má postava otočit (pravidlo 62), nebo null (zůstat). `cursor` = yaw ke kurzoru (null bez
## kamery nebo myši, headless), `direction` = požadovaný směr pohybu. V běhu, unaveném běhu a sprintu
## s pohybem po směru pohybu (když `face_move` a hráč nebojuje), jinak ke kurzoru. Bez kurzoru po
## směru pohybu, ve stoje zůstává. Statická kvůli testům.
static func facing_target(mode: Stamina.Mode, face_move: bool, combat: bool, cursor: Variant,
		direction: Vector3) -> Variant:
	var moving := direction.length_squared() > 0.001
	var running := mode == Stamina.Mode.RUN or mode == Stamina.Mode.TIRED_RUN or mode == Stamina.Mode.SPRINT
	if moving and running and face_move and not combat:
		return atan2(-direction.x, -direction.z)
	if cursor != null:
		return cursor
	if moving:
		return atan2(-direction.x, -direction.z)
	return null


## Yaw od hráče k bodu kurzoru na zemi, nebo null (bez kamery, headless).
func cursor_yaw() -> Variant:
	var camera := get_viewport().get_camera_3d()
	if camera == null or DisplayServer.get_name() == "headless":
		return null
	var mouse := get_viewport().get_mouse_position()
	var hit: Variant = ground_point(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse), global_position.y)
	if hit == null:
		return null
	return yaw_towards(global_position, hit)


## Směr úderu (kolo 2 obrany, pravidlo 35): ke kurzoru, bez kurzoru směr natočení.
func aim_yaw() -> float:
	var cursor: Variant = cursor_yaw()
	return float(cursor) if cursor != null else facing_yaw


## Okamžitě otočí tělo do `yaw` bez plynulého natáčení (kolo 2 obrany, pravidlo 36).
func face_now(yaw: float) -> void:
	_visual.rotation.y = yaw
	facing_yaw = yaw


## Zombie hráče chytila: znehybní ho na `duration` s a započítá chycení.
func grab(duration: float) -> void:
	grab_time_left = maxf(duration, 0.0)
	grab_count += 1


func is_grabbed() -> bool:
	return grab_time_left > 0.0 or _held or in_grapple() or is_dead()


## Běží rvačka při chycení (0.0.3e+)?
func in_grapple() -> bool:
	return grapple != null and grapple.is_active()


## Vzpamatovává se po vyproštění z rvačky (pravidlo 18)? Jen chůze, bez sprintu, úderu a přeskoku.
func is_recovering() -> bool:
	return grapple != null and grapple.is_recovering()


## Mrtvý po rvačce (pravidla 17 a 23)?
func is_dead() -> bool:
	return _dead


## Smrt (rvačka, pravidla 17 a 23): kapsle padne a hráč do F4 nic nedělá. Volá `Grapple`.
func die() -> void:
	_dead = true
	velocity = Vector3.ZERO
	_vaulting = false
	_visual.rotation = Vector3(-PI * 0.5, _visual.rotation.y, 0.0)
	_visual.position = Vector3(0.0, 0.35, 0.0)


## Značka ceny vytržení na oblouku výdrže (rvačka, pravidlo 6). Volá `Grapple` každý snímek rvačky.
func set_stamina_mark(value: float) -> void:
	if _ring != null:
		_ring.set_mark(value)


func _speed_mult() -> float:
	var wounded := grapple.speed_mult() if grapple != null else 1.0
	if inventory == null or melee == null:
		return wounded
	# Náklad v rukou (0.0.6, pravidlo 6): × `tune_hands_slow`, se zraněním nejníž `tune_slow_floor`.
	return inventory.speed_mult(wounded, melee.get("carried") != null)


func _noise_mult() -> float:
	return grapple.noise_mult() if grapple != null else 1.0


## Obrana 12.5 (pravidlo 96): chycení drží do `reset_to` (F4 / Shift+F4), ne `duration`.
func hold_grab() -> void:
	_held = true


func is_held() -> bool:
	return _held


## Hit-stop po zásahu (pravidlo 63): hráč na `duration` s ztuhne, zbytek světa běží dál.
func freeze(duration: float) -> void:
	_freeze_left = maxf(_freeze_left, duration)
	_set_anim_paused(_freeze_left > 0.0)


func is_frozen() -> bool:
	return _freeze_left > 0.0


## Zbývající hit-stop (s), pro buffer kamery (pravidlo 66).
func freeze_left() -> float:
	return _freeze_left


func _set_anim_paused(on: bool) -> void:
	if _char_visual != null:
		_char_visual.anim_paused = on


## Reset pokusu (0.0.3c, F4): přesun na `pos`, plná stamina, konec chycení.
## Čítač chycení zůstává (počítá od startu scény).
func reset_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	stamina_state = Stamina.initial()
	sprint_input = SprintInput.initial()
	grab_time_left = 0.0
	_held = false
	_dead = false
	_step_timer = 0.0
	_freeze_left = 0.0
	_vaulting = false
	input_slot = Buf.empty_slot()
	_vault_pressed_now = false
	_deny_elapsed = INF
	_visual.position = Vector3.ZERO
	backpedaling = false
	_lean = Vector2.ZERO
	_lean_prev_velocity = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.rotation.z = 0.0
	_set_anim_paused(false)
	if grapple != null:
		grapple.reset()
	if melee != null:
		melee.reset()
	if inventory != null:
		inventory.reset()
	if needs != null:
		needs.reset()


## Kořen vzhledu (otáčí se k myši). Melee na něj věší ruku s předmětem. Bez `@onready`,
## protože děti (Melee) ho chtějí už ve svém `_ready`, dřív než hráč.
func visual_root() -> Node3D:
	return $Visual as Node3D


func _move_speed() -> float:
	# Zraněný (rvačka, pravidlo 21): všechny rychlosti pohybu × `tune_wounded_speed_mult`.
	var speed := speed_for(current_mode) * _speed_mult()
	if melee == null:
		return speed
	# Tlačení nábytku (Domov, pravidlo 13): nejvýš rychlost tlačení podle hmotnosti věci.
	speed = minf(speed, float(melee.push_speed_cap()))
	# Připravený úder zpomalí jako švih (sekce 12.3, pravidlo 85).
	var swinging: bool = melee.is_move_slowed()
	return melee_speed(speed, tune_sneak_speed, melee.is_picking_up(), swinging,
		melee.tune_swing_move_slow, melee.is_aiming(), melee.tune_aim_move_slow)


func speed_for(mode: Stamina.Mode) -> float:
	match mode:
		Stamina.Mode.SNEAK:
			return tune_sneak_speed
		Stamina.Mode.SPRINT:
			return tune_sprint_speed
		Stamina.Mode.RUN:
			return tune_run_speed
		Stamina.Mode.TIRED_RUN:
			return tune_tired_run_speed
		Stamina.Mode.WALK:
			return tune_walk_speed
	return 0.0


## Jde hráč chůzí nebo plížením pozpátku (pohyb víc než `BACKPEDAL_ANGLE_DEG` od natočení)? Jen pro
## animaci chůze pozpátku, rychlost řeší `View.look_slow_factor` (smysly, pravidlo 4). Statická kvůli testům.
static func moving_backward(mode: Stamina.Mode, direction: Vector3, facing: float) -> bool:
	if mode != Stamina.Mode.WALK and mode != Stamina.Mode.SNEAK:
		return false
	if direction.length_squared() <= 0.001:
		return false
	var move_yaw := atan2(-direction.x, -direction.z)
	return absf(angle_difference(facing, move_yaw)) > deg_to_rad(BACKPEDAL_ANGLE_DEG)


## Plíží se hráč pro blízký smysl zombie (BUG-16 kolo 2)? Plížení, nebo stání s drženým plížením.
## Hluk ani rychlost to nemění (stání je dál tiché, režim zůstává IDLE).
static func sneak_stance(mode: Stamina.Mode, held: bool) -> bool:
	return mode == Stamina.Mode.SNEAK or (mode == Stamina.Mode.IDLE and held)


## Dá hráči baterku (pravidlo 23): true, když ji ještě neměl.
func give_flashlight() -> bool:
	if flashlight == null or flashlight.has_item:
		return false
	flashlight.give()
	return true


## Zapne / vypne baterku (boti, scénáře); bez předmětu nic.
func set_flashlight(on: bool) -> void:
	if flashlight != null:
		flashlight.set_on(on)


func is_sneaking() -> bool:
	return sneak_stance(current_mode, sneak_held)


## Má se úhel pohybu držet na hodnotě před otočkou kamery? Drží se od začátku otočky při nezměněné
## (neprázdné) sadě směrových kláves, dokud se sada nezmění nebo hráč nepustí; pak platí úhel kamery.
static func next_move_hold(dirs: int, prev_dirs: int, holding: bool, rotating: bool) -> bool:
	if dirs == 0 or dirs != prev_dirs:
		return false
	return holding or rotating


## Převede vstup (osa X = doleva/doprava, osa Y = dopředu/dozadu, -1 = dopředu)
## na směr ve světě podle natočení kamery. Statická kvůli testům.
static func camera_relative(input: Vector2, yaw: float) -> Vector3:
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	return dir.limit_length(1.0)


## Průsečík paprsku s vodorovnou rovinou ve výšce `height`. Vrací null, když paprsek
## míří nahoru nebo rovnoběžně s rovinou. Statická kvůli testům.
static func ground_point(ray_origin: Vector3, ray_dir: Vector3, height: float) -> Variant:
	if ray_dir.y > -0.0001:
		return null
	var t := (height - ray_origin.y) / ray_dir.y
	if t < 0.0:
		return null
	return ray_origin + ray_dir * t


## Yaw (kolem osy Y) k cíli; výška se ignoruje. Model hledí při yaw 0 do -Z. Statická kvůli testům.
static func yaw_towards(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## Zbývající doba chycení po `delta` sekundách (neklesne pod 0). Statická kvůli testům.
static func grab_step(time_left: float, delta: float) -> float:
	return maxf(time_left - delta, 0.0)


## Rychlost během boje (0.0.3d, pravidla 5 a 11 obrany): při sebrání nejvýš plížení,
## během cyklu úderu × `swing_slow`, při míření výšky rány × `aim_slow` (kolo 2B, pravidlo 46).
## Statická kvůli testům.
static func melee_speed(base: float, sneak_speed: float, picking_up: bool, swinging: bool, swing_slow: float,
		aiming: bool = false, aim_slow: float = 1.0) -> float:
	if picking_up:
		return minf(base, sneak_speed)
	if swinging:
		return base * swing_slow
	if aiming:
		return base * aim_slow
	return base
