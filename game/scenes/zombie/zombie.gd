class_name Zombie
extends CharacterBody3D
## Infikovaný (milník 0.0.3): bloudí, slyší hluk, vidí v kuželu, pronásleduje, hledá
## a chytí hráče. Rozhodování je v ZombieBrain (čisté funkce), tady je jen scéna:
## smysly (paprsky proti zdím), pohyb po navmesh a barva kapsle podle stavu.
## Hráče bere jen přes skupinu `player`, hluk jen přes `Events.noise_emitted`.

const SafeAreas := preload("res://scripts/level/safe_areas.gd")
const Probe := preload("res://scripts/debug/perf_probe.gd")
const Lod := preload("res://scripts/zombie/ai_lod.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")
const Stamina := preload("res://scripts/player/stamina.gd")
const Wander := preload("res://scripts/zombie/wander_logic.gd")
const Turn := preload("res://scripts/neighbour/neighbour_brain.gd")
const Melee := preload("res://scripts/player/melee_logic.gd")
const Hunt := preload("res://scripts/zombie/hunt_logic.gd")
const NoiseStop := preload("res://scripts/zombie/noise_stop_logic.gd")
const Feel := preload("res://scripts/player/hit_feel_logic.gd")
const Peripheral := preload("res://scripts/zombie/peripheral_logic.gd")
const Voice := preload("res://scenes/zombie/zombie_voice.gd")
const Vault := preload("res://scripts/level/vault_logic.gd")
const BodyLean := preload("res://scripts/anim/body_lean.gd")
const Body := preload("res://scripts/zombie/zombie_body.gd")
const IrritationState := preload("res://scenes/zombie/zombie_irritation.gd")
const Irritation := preload("res://scripts/zombie/irritation_logic.gd")
const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const ChokeToken := preload("res://scripts/building/choke_token.gd")
const PassageHearing := preload("res://scripts/zombie/passage_hearing.gd")
const LiveBody := preload("res://scenes/zombie/zombie_live_body.gd")

## Podstavy procházení (0.0.3b) uvnitř WANDER; automat `next_state` je nezná.
## BACK není samostatný podstav: je to WALK na úseku zpět na předchozí POI.
enum WanderSub { WALK, PAUSE, LOOK, GLANCE }
## Podstavy hledání (zombie_honicka, pravidla 13–18) uvnitř SEARCH: cesta do středu, chůze
## k bodu, naslouchání na bodu, rozhlížení po posledním bodu.
enum SearchSub { TO_CENTER, GO, LISTEN, LOOK }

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
## Rvačka při chycení (0.0.3e+) nahradila `tune_grab_duration` a `tune_post_grab_daze`; chycení
## z 0.0.3 (`Player.grab_mode` 0 a 2, regresní boti) je drží jako konstanty: jak dlouho zombie drží (s)
## a jak dlouho je pak „omámená“ (nevidí, s).
const GRAB_DURATION_LEGACY: float = 2.0
const POST_GRAB_DAZE_LEGACY: float = Brain.POST_GRAB_DAZE_DEFAULT
## Náklon `Visual` od rány při zapotácení (greybox, bez animace), rad.
const STAGGER_TILT: float = 0.35
## Ucuknutí hlavy od rány do strany při cuku (pravidlo 101), rad; jen obraz, kužel vidění se nemění.
const HEAD_RECOIL: float = 0.5
## Barva mrtvé zombie (pravidlo 22).
const DEAD_COLOR: Color = Color(0.45, 0.45, 0.45)
## Výpad před chycením (BUG-17): předklon `Visual` (rad) a natažení dopředu (m) na konci nápřahu.
const LUNGE_TILT: float = 0.45
const LUNGE_REACH_OUT: float = 0.25
## Ohlášení výpadu (pravidlo 20): předklon `Visual` (rad) a barva greyboxu.
const BURST_TELEGRAPH_TILT: float = 0.3
const BURST_TELEGRAPH_COLOR: Color = Color(1.0, 0.85, 0.75)
## Kratší přestřelení F3 neukazuje (m), jde o běžné dorovnávání za pohybujícím se hráčem.
const OVERRUN_MIN: float = 0.3
## Přelézání: od jaké vzdálenosti od líce (m, poloměr kapsle 0,35 + rezerva) a do jakého úhlu
## pohybu k překážce se začne lézt, výška oblouku (m).
const CLIMB_REACH: float = 0.55
const CLIMB_ANGLE: float = deg_to_rad(60.0)
const CLIMB_HOP: float = 0.6
## Kolo 2B (pravidla 61, 62, 72): podlomení nohy (rad kolem Z, s), kymácení při kulhání
## (rad na 1 − kulhání), délka kroku pro rytmus kymácení (m) a jak dlouho F3 ukazuje zónu (s).
const BUCKLE_TILT: float = 0.2
const BUCKLE_TIME: float = 0.3
const LIMP_SWAY: float = 0.25
const LIMP_STEP_LENGTH: float = 0.7
const LAST_ZONE_SHOW: float = 1.0

## Fyzikální vrstva zdí (bit 2): paprsek zraku a sluchu se ptá jen na ni.
const WALL_MASK: int = 2
## Výška „očí“ a uší pro paprsky (zdi a překážky jsou vyšší).
const SENSE_HEIGHT: float = 1.0
# Honička a hledání (0.0.3d, docs/design/zombie_honicka.md, sekce 10).
## Jak často se měří délka cesty k hráči pro krátkou stopu, s.
const TRACK_SAMPLE: float = 0.1
## Konec cesty k hráči smí ležet nejvýš tolik od něj, jinak cesta „neexistuje“ (stopa končí), m.
const TRACK_REACH_TOLERANCE: float = 1.0
# Periferní vidění a signál pozornosti (periferni_videni.md, pravidla 9, 24 a 28).
## Ohlédnutí: tělo je natočené k místu, když se liší o méně (stupně), pak se dívá `look_time`.
const LOOK_BACK_REACHED_DEG: float = 8.0
## Jak dlouho F3 ukazuje čáru ke zahlédnutému místu, s.
const GLIMPSE_LINE_TIME: float = 1.0
## Náklon kapsle bez kosti hlavy ke zdroji při zaražení, rad.
const ALERT_LEAN: float = 0.1
## Výška hlasu (zachrčení) nad zemí, m.
const VOICE_HEIGHT: float = 1.6
## Hluk do tolika metrů od hráče, který ho udělal, je jeho krok (pravidlo 82; krok i přeskok vznikají
## přesně na místě hráče, úder a rozbití jinde).
const STEP_AT_SOURCE: float = 0.05
## Obrácené obcházení (pravidlo 83): cíl o tolik rad po kruhu dál, nejmenší poloměr kruhu (m).
const LOOP_STEP: float = 1.5
## Pravidlo 80: bod cesty dál než tolik m od přímky k cíli = cesta není přímá (překážka mezi).
const PATH_BEND_MIN: float = 0.05
## Pravidlo 93: cíl cesty (poslední bod) se odškrtne jen v tomhle okruhu (m), cíl se nepřeskakuje;
## mezilehlé rohy v `tune_waypoint_reach` nebo když jsou „za zombií“.
const PATH_GOAL_REACH: float = 0.35
## Metrika návratu k odškrtnutému rohu (pravidlo 93): okno (s) a shoda bodu (m, vodorovně).
const RETURN_WINDOW: float = 1.0
const RETURN_EPS: float = 0.2
## Návrat se počítá, jen když je zombie od rohu dál než `tune_waypoint_reach` + tolik m (přepočet cesty
## těsně u rohu, který ho vrátí na stejné místo, návrat není).
const RETURN_MARGIN: float = 0.3
const LOOP_MIN_R: float = 1.0
## Bod hledání se přichytí na navmesh; když se posune víc, neplatí (navmesh tam není), m.
const SEARCH_SNAP_TOLERANCE: float = 1.0
## BUG-37: cesty k bodům hledání se rozloží do snímků, nejpozději po 0,1 s jsou všechny (producent).
const SEARCH_PATH_MAX_WAIT: float = 0.1
## Honička přepočítá cestu až po posunu cíle o víc než 1 m nebo po 0,1 s (BUG-37, kolo 2, rozhodnutí producenta).
const CHASE_REPATH_MOVE: float = 1.0
const CHASE_REPATH_AGE: float = 0.1
const SEARCH_LEN_TODO: float = -2.0
## Směr od zombie ke středu hledání je nulový, když stála blíž než tolik (pravidlo 13), m.
const SEARCH_DIR_MIN: float = 0.5
## Délka jednoho rozhlédnutí po posledním bodu hledání (pravidlo 18), s.
const SEARCH_LOOK_ROUND: float = 1.5
## Předpověď z kroků (zombie_honicka 10): kroky s odstupem nad 1 s se nepárují, rychlost nejvýš 7 m/s.
## Pokusy o dosažitelný bod zastavení u hluku (pravidlo 8).
## Čas hledání, který vidí mozek během vzdání (jen kladný, aby SEARCH_EXPIRED počkal).
const GIVEUP_HOLD: float = 0.001
const NOISE_STOP_TRIES: int = 3
const NOISE_VEL_GAP: float = 1.0
const NOISE_VEL_CAP: float = 7.0
## Strojový řádek (zombie_honicka 28): chycení „ve stopě“ = během stopy nebo do 2 s po jejím konci.
const TRACK_RECENT: float = 2.0
## Bouchání (Tělo a útěk 37–38, Interiéry 26–27): jak často se zkouší, jestli cestu nezatarasily
## dveře nebo okno (s), jak daleko od konce cesty smí překážka být (m), jak blízko konce cesty musí
## zombie stát (m) a odkdy se cíl bere jako nedosažený (m).
const BANG_CHECK: float = 0.2
const BANG_REACH: float = 2.0
const BANG_START_DISTANCE: float = 1.2
## Domov 25: přilákaná zombie, která má k otvoru s plnými sloty blíž než tohle (konec cesty), zastaví a čeká.
const BANG_WAIT_DISTANCE: float = 3.0
const BANG_UNREACHED: float = 1.0
## Odbočka k zavřené překážce (pravidlo 37): jen překážky do tohoto okruhu od cíle a místo před nimi.
const DETOUR_RADIUS: float = 15.0
const BANG_SPOT_OFFSET: float = 0.6
## Úzké místo (Domov 27–29): „v otvoru“ = do CHOKE_DEPTH m od roviny povolených dveří (obě strany) a do půlky
## šířky + CHOKE_SIDE od osy; token potřebuje i zombie do CHOKE_APPROACH m před rovinou s cestou skrz (čeká
## tam za držitelem). U rozbitého okna začne lézt do WINDOW_CLIMB_START m od středu, přistane WINDOW_LAND m
## za oknem.
const CHOKE_DEPTH: float = 1.0
const CHOKE_SIDE: float = 0.3
const CHOKE_APPROACH: float = 1.4
const WINDOW_CLIMB_START: float = 1.0
const WINDOW_LAND: float = 0.6

## Pevný domov procházení (BUG-8): úroveň ho nastaví (aréna = střed), jinak je domovem místo startu
## nebo aktivace. Po SEARCH platí dál pravidlo 10 (domov = aktuální pozice). Nejsou to `tune_*`.
@export var fixed_wander_home: bool = false
@export var wander_home: Vector3 = Vector3.ZERO
## Zóna vzniku ve městě (0.0.4b, pravidlo 31): procházení bere jen POI s meta `zone_id` téže zóny.
## Prázdná = všechna POI (aréna, hřiště).
@export var home_zone: StringName = &""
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
@export_range(3.5, 6.5, 0.05) var tune_chase_speed: float = 4.5
## Setrvačnost v CHASE (Tělo a útěk, pravidla 16–18): o kolik m/s za s se smí změnit vektor rychlosti.
## Menší = zombie víc přestřeluje v zatáčkách a útěk je snazší.
@export_range(5.0, 14.0, 0.5) var tune_chase_accel: float = 8.0
## Zblízka (Tělo a útěk, pravidla 80 a 81): do `tune_close_range` m od posledního známého místa hráče
## se nenadbíhá, a když hráče nevidí (zná ho z hluku nebo doteku), otáčí se ostře `tune_close_accel`.
@export_range(0.0, 4.0, 0.1) var tune_close_range: float = 2.5
@export_range(8.0, 40.0, 1.0) var tune_close_accel: float = 30.0
## Sledování cesty (pravidlo 93): roh cesty se odškrtne do `tune_waypoint_reach` m (nebo když je za zombií)
## a zombie dál od úseku cesty než `tune_path_max_distance` m cestu přepočítá z místa, kde je. Okruh nad
## ~0,35 m už zombii (poloměr 0,35) vede přes roh sloupu (navmesh 0,5 m): bot H1 s 0,6 = medián 11,5 s
## místo 6,3 s (log 2026-12-17), proto výchozí 0,35 a minutý roh řeší kritérium „za zombií“.
@export_range(0.2, 1.0, 0.05) var tune_waypoint_reach: float = 0.35
@export_range(0.5, 3.0, 0.1) var tune_path_max_distance: float = 1.0
## Krok hráče (ne plížení) slyšený do tolika metrů spustí CHASE, ne INVESTIGATE (pravidlo 82).
@export_range(0.0, 4.0, 0.1) var tune_step_chase_range: float = 2.5
## Podráždění a strhnutí (zivy_svet.md B a C, pravidla 9–19; stav a pravidla v `zombie_irritation.gd`).
@export_range(2.0, 15.0, 0.5) var tune_irritation_window: float = 6.0
@export_range(5.0, 30.0, 0.5) var tune_irritation_hold: float = 12.0
@export_range(2.4, 4.4, 0.1) var tune_irritated_speed: float = 3.4
@export_range(6.0, 25.0, 0.5) var tune_irritated_turn_speed: float = 14.0
@export_range(2.5, 10.0, 0.5) var tune_irritated_step_chase_range: float = 6.0
@export_range(1.0, 3.0, 0.1) var tune_irritation_zone_factor: float = 1.5
@export_range(0.0, 12.0, 0.5) var tune_pull_radius: float = 8.0
@export_range(2.5, 5.0, 0.1) var tune_pull_min_speed: float = 3.5
@export_range(0.0, 1.5, 0.05) var tune_pull_delay_min: float = 0.3
@export_range(0.0, 1.5, 0.05) var tune_pull_delay_max: float = 0.6
## Noční světlo (den_noc.md pravidla 26–27): zombie v dosahu s volným výhledem a v klidném stavu jde na místo světla
## jako na hluk. Nikdy nespustí CHASE (zdroj světla není hráč) a nepřebíjí hluk, který je blíž.
func _on_light(light_pos: Vector3, radius: float, _source: Node = null) -> void:
	if debug_deaf or scripted or not active:
		return
	if state != Brain.State.WANDER and state != Brain.State.INVESTIGATE and state != Brain.State.SEARCH:
		return
	var dist := _flat_distance(global_position, light_pos)
	if dist > radius:
		return
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	if _wall_between(eye, Vector3(light_pos.x, global_position.y + SENSE_HEIGHT, light_pos.z)):
		return
	if _pending_noise_valid and _flat_distance(global_position, _pending_noise) <= dist:
		return
	_pending_noise = light_pos
	_pending_noise_vel = Vector3.ZERO
	_pending_step = false
	_pending_lure = Brain.Lure.LIGHT
	_pending_noise_valid = true


## Kroužení (pravidlo 83): v CHASE nebo SEARCH otočení o víc než 360° za `tune_loop_detect_time` s
## v kruhu o poloměru `tune_loop_radius` m obrátí směr obcházení na `tune_loop_reverse_time` s.
@export_range(2.0, 8.0, 0.5) var tune_loop_detect_time: float = 4.0
@export_range(2.0, 5.0, 0.1) var tune_loop_radius: float = 3.0
@export_range(0.5, 3.0, 0.1) var tune_loop_reverse_time: float = 1.5
## Dojití (pravidlo 84): ve WANDER, INVESTIGATE a SEARCH od `tune_arrive_slow_radius` m před cílem
## zpomaluje úměrně vzdálenosti až na `tune_arrive_min_factor` rychlosti. CHASE nikdy.
@export_range(0.0, 4.0, 0.1) var tune_arrive_slow_radius: float = 2.0
@export_range(0.1, 1.0, 0.05) var tune_arrive_min_factor: float = 0.3
## Náklon těla podle zrychlení (Tělo a útěk, pravidlo 64): největší náklon (°) a vyhlazení (1/s).
## Plný náklon dá zrychlení `tune_chase_accel`, takže je vidět hlavně přestřelení v zatáčce. Jen obraz.
@export_range(0.0, 12.0, 0.5) var tune_lean_max: float = 6.0
@export_range(4.0, 20.0, 0.5) var tune_lean_speed: float = 10.0
## Opakovaný výpad v CHASE (Tělo a útěk, pravidla 19–21): rychlost, délka, rozestup dvou výpadů
## (od konce jednoho do začátku dalšího), ohlášení před výpadem (aspoň 0,3 s, pravidlo 95) a do jaké vzdálenosti
## od viděného hráče se spustí.
@export_range(5.5, 7.0, 0.05) var tune_burst_speed: float = 6.0
@export_range(1.5, 3.5, 0.1) var tune_burst_duration: float = 2.5
@export_range(5.0, 12.0, 0.5) var tune_burst_cooldown: float = 7.0
@export_range(0.3, 0.6, 0.05) var tune_burst_telegraph: float = 0.4
@export_range(6.0, 14.0, 0.5) var tune_burst_trigger_distance: float = 10.0
## Smysly (pravidlo 26): výpad nezačne blíž než tolik m od hráče, zombie pak chytá běžně (`tune_grab_windup`),
## takže hráč má aspoň jeden korekční cyklus na uhnutí.
@export_range(0.8, 3.0, 0.1) var tune_burst_min_distance: float = 1.5
@export_range(0.0, 1.0, 0.05) var tune_notice_time: float = 0.35
@export_range(0.5, 6.0, 0.1) var tune_lose_sight_time: float = 2.5
## Hledání od příchodu do středu (zombie_honicka: 18 s, dřív 6).
@export_range(6.0, 30.0, 0.5) var tune_search_time: float = 18.0
## Bouchání do zavřených dveří a okna (Tělo a útěk 37, Interiéry 26): jak dlouho, interval úderů, hluk úderu.
@export_range(1.0, 15.0, 0.5) var tune_door_bang_time: float = 6.0
@export_range(0.3, 2.0, 0.05) var tune_door_bang_interval: float = 0.8
@export_range(0.0, 30.0, 0.5) var tune_door_bang_noise: float = 15.0
@export_range(0.5, 2.0, 0.05) var tune_arrive_distance: float = 1.0
@export_range(6.0, 30.0, 0.5) var tune_sight_range: float = 14.0
@export_range(20.0, 80.0, 1.0) var tune_sight_half_angle: float = 45.0
@export_range(0.2, 1.0, 0.05) var tune_sight_sneak_factor: float = 0.5
@export_range(0.0, 4.0, 0.1) var tune_sense_radius: float = 1.5
## Blízký smysl, když se hráč plíží (BUG-16, 0.0.3d): pod dosahem nože, útok zezadu jde.
@export_range(0.0, 2.0, 0.05) var tune_close_sense_sneak: float = 0.8
## Dotek (Tělo a útěk, pravidlo 79): do tolika metrů cítí hráče bez paprsku, přes sloup i roh.
@export_range(0.0, 1.5, 0.05) var tune_touch_range: float = 1.0
@export_range(0.5, 2.0, 0.05) var tune_hearing_factor: float = 1.0
@export_range(0.0, 1.0, 0.05) var tune_wall_muffle: float = 0.5
## Sluch po průchodech (zivy_svet 35, 37): dosah × tato hodnota za zavřený průchod; blok nedosažitelného, s.
@export_range(0.0, 1.0, 0.05) var tune_hear_closed_passage_factor: float = 0.6
@export_range(1.0, 30.0, 0.5) var tune_unreachable_retry_s: float = 8.0
## Hluk jiné zombie (Tělo a útěk, pravidlo 87): poloměr × tato hodnota; nikdy nevede k CHASE.
@export_range(0.0, 1.0, 0.05) var tune_zombie_noise_factor: float = 1.0
@export_range(0.0, 0.5, 0.01) var tune_hearing_error: float = 0.15
# Viditelné vzdání hledání (zivost_z_knih, bod 1): zombie chvíli stojí, otočí hlavu a vzdychne.
@export_range(0.0, 2.5, 0.1) var tune_giveup_time: float = 1.2
@export_range(0.0, 90.0, 1.0) var tune_giveup_head_sweep: float = 60.0
# Hledání v okruhu kolem hluku (docs/design/zivost_z_knih.md, bod 3): zombie nedojde přesně k hluku.
@export_range(0.0, 5.0, 0.1) var tune_noise_stop_radius: float = 3.0
@export_range(0.0, 2.0, 0.1) var tune_noise_stop_min: float = 0.6
@export_range(4.0, 20.0, 0.5) var tune_noise_stop_ref: float = 8.0
@export_range(0.3, 1.0, 0.05) var tune_noise_shrink: float = 0.65
@export_range(4.0, 30.0, 1.0) var tune_noise_repeat_window: float = 12.0
## První bod hledání ve směru útěku (zombie_honicka: 4 m, dřív 3).
@export_range(0.0, 8.0, 0.5) var tune_search_extrapolate: float = 4.0
@export_range(2.0, 15.0, 0.5) var tune_turn_speed: float = 6.0
# Honička a hledání (0.0.3d, docs/design/zombie_honicka.md, sekce 4).
## Otáčení v CHASE a ATTACK (jinde `tune_turn_speed`), rad/s.
@export_range(6.0, 25.0, 0.5) var tune_chase_turn_speed: float = 14.0
## Předstih předpovědi cíle, s.
@export_range(0.0, 1.0, 0.05) var tune_lead_time: float = 0.5
## Krátká stopa po ztrátě zraku: jak dlouho (s) a do jaké vzdálenosti po navmesh (m). 0 s = vypnuto.
@export_range(0.0, 3.0, 0.05) var tune_track_time: float = 1.5
@export_range(2.0, 10.0, 0.5) var tune_track_radius: float = 5.0
@export_range(2, 6, 1) var tune_search_points: int = 4
@export_range(3.0, 8.0, 0.5) var tune_search_radius: float = 5.0
@export_range(5.0, 15.0, 0.5) var tune_search_path_max: float = 8.0
## Poloviční úhel kolem směru útěku, kam patří aspoň polovina bodů hledání, stupně.
@export_range(20.0, 180.0, 5.0) var tune_search_cone: float = 60.0
## Naslouchání na bodu hledání: délka (s) a násobič sluchu.
@export_range(0.5, 3.0, 0.1) var tune_listen_time: float = 1.5
@export_range(1.0, 2.5, 0.05) var tune_listen_hearing: float = 1.5
## Dohledávání po hledání: jak dlouho (s) a poloměr domácí oblasti kolem středu hledání (m).
@export_range(0.0, 90.0, 1.0) var tune_linger_time: float = 30.0
@export_range(5.0, 20.0, 0.5) var tune_linger_radius: float = 10.0
## Předpověď z kroků (zombie_honicka 10, P2): podíl `tune_lead_time`, o který nadbíhá podle kroků.
@export_range(0.0, 1.0, 0.05) var tune_noise_lead_factor: float = 0.6
## Hystereze SEARCH ↔ INVESTIGATE (nález z playtestu): nejkratší doba ve stavu (s), než ho hluk
## nebo příchod k hluku změní.
@export_range(0.0, 2.0, 0.05) var tune_state_min_time: float = 0.5
@export_range(0.5, 2.0, 0.05) var tune_attack_distance: float = 1.0
## Výpad před chycením (BUG-17, 0.0.3d): jak dlouho se zombie v dosahu napřahuje, než chytí (s).
## Zásah, který ji během výpadu zapotácí, výpad zruší. 0 = chytí hned jako v 0.0.3.
@export_range(0.0, 1.0, 0.05) var tune_grab_windup: float = 0.4
## O kolik dál než `tune_attack_distance` může být hráč na konci výpadu, aby ho chytila (m).
@export_range(0.0, 1.0, 0.05) var tune_grab_lunge_reach: float = 0.3
## Domov: dosah chycení zombie v otvoru (token dveří, lezení oknem), m. Nevrhá se, jen natáhne ruce.
@export_range(0.2, 1.0, 0.05) var tune_opening_grab_reach: float = 0.6
# Obrana (0.0.3d, docs/design/obrana.md, pravidla 17–22).
## Zdraví; neobnovuje se, F4 a aktivace ho vrátí na plné.
@export_range(40.0, 250.0, 5.0) var tune_health: float = 100.0
## Jak dlouho po konci zapotácení zombie další zásah nezastaví (s).
@export_range(0.0, 2.0, 0.05) var tune_stagger_immunity: float = 0.8
## Pravidlo 101 (Tělo a útěk): nejkratší zapotácení zásahu, který zombii nesrazí (s). Lehká rána tak
## zombii čitelně rozhodí; odolnost `tune_stagger_immunity` platí dál.
@export_range(0.15, 0.4, 0.01) var tune_stagger_floor: float = 0.25
## Obrana kolo 2 (pravidlo 64): jak dlouho zasažená zombie svítí bíle, s.
@export_range(0.0, 0.2, 0.01) var tune_hit_flash_time: float = 0.08
## Sekce 12.1 obrany (pravidlo 74): cuk při každém nezabíjejícím zásahu, náklon dozadu (rad)
## od nejslabší (S = 0) po nejsilnější ránu (S = 1) a doba návratu (s). Jen obraz (75).
@export_range(0.0, 0.2, 0.01) var tune_flinch_min: float = 0.08
@export_range(0.15, 0.6, 0.01) var tune_flinch_max: float = 0.35
@export_range(0.08, 0.4, 0.01) var tune_flinch_time: float = 0.18
## Obrana kolo 2B (pravidla 53, 54, 58–60, 100): podražení nohou a sražení hlavy od hybnosti p
## (kg·m/s), nejnižší násobič rychlosti kulhání, pád, ležení a vstávání (s) a odolnost po vstání (s).
@export_range(8.0, 30.0, 0.5) var tune_trip_impulse: float = 15.0
@export_range(8.0, 30.0, 0.5) var tune_head_knockdown_impulse: float = 15.0
@export_range(0.4, 0.9, 0.05) var tune_limp_floor: float = 0.6
@export_range(0.1, 0.5, 0.05) var tune_fall_time: float = 0.25
## Ležení 2,0 a vstávání 0,3 s: naladěno botem O1z podle pravidla 112 (sekce 14, log 2026-12-16).
## Kolo 2B mělo 3,0 + 1,0 (pravidlo 103); s kopnutím a dorážením do hlavy bez nápřahu by bot
## ležící zombii dorazil skoro vždy (KILLED 18/20, cíl 40–60 %).
@export_range(2.0, 3.0, 0.1) var tune_down_time: float = 2.0
@export_range(0.3, 1.2, 0.05) var tune_get_up_time: float = 0.3
@export_range(0.0, 6.0, 0.5) var tune_down_immunity: float = 3.0
## Tělo a útěk (pravidla 22–24): přelezení přelezitelné překážky (s), pravděpodobnost pádu po
## přelezení v CHASE a jak dlouho pak leží (s, místo `tune_down_time`; platí `tune_down_immunity`).
@export_range(0.7, 1.4, 0.05) var tune_climb_time: float = 1.0
@export_range(0.0, 0.6, 0.05) var tune_climb_fall_chance: float = 0.3
@export_range(0.6, 1.6, 0.05) var tune_climb_fall_time: float = 1.0
# Periferní vidění (docs/design/periferni_videni.md, sekce 4). Dosah 0 periferii vypne (A/B).
## Poloviční úhel periferie (stupně); pásmo je mezi `tune_sight_half_angle` a tímto úhlem.
@export_range(60.0, 150.0, 1.0) var tune_peripheral_half_angle: float = 100.0
## Dosah periferie (m) a dosah na plížícího se hráče (m, nejvýš `tune_peripheral_range`).
@export_range(0.0, 12.0, 0.5) var tune_peripheral_range: float = 7.0
@export_range(0.0, 5.0, 0.1) var tune_peripheral_sneak_range: float = 3.0
## Jak dlouho (s) musí měřič zahlédnutí růst, než zombie hráče zahlédne, a jak rychle klesá (×).
@export_range(0.4, 2.5, 0.05) var tune_peripheral_notice_time: float = 1.0
@export_range(0.25, 4.0, 0.05) var tune_peripheral_decay: float = 1.0
## Nejmenší vodorovná rychlost hráče (m/s), kterou periferie vidí. Stání a otáčení na místě ne.
@export_range(0.2, 1.5, 0.05) var tune_peripheral_min_speed: float = 0.5
## Jak dlouho se po zahlédnutí dívá na místo (s), než k němu vyrazí. Nejméně `tune_notice_time`.
@export_range(0.35, 2.0, 0.05) var tune_peripheral_look_time: float = 0.6
# Signál pozornosti (periferni_videni.md, sekce 3F).
## Zaražení na místě při zaslechnutí / zahlédnutí (s), rychlost škubnutí hlavou (rad/s).
@export_range(0.0, 0.6, 0.01) var tune_alert_freeze: float = 0.2
@export_range(4.0, 25.0, 0.5) var tune_alert_head_speed: float = 12.0
## Dosah zachrčení (m, 0 = bez zvuku) a nejkratší doba mezi dvěma signály (s).
@export_range(0.0, 20.0, 0.5) var tune_alert_sound_range: float = 8.0
@export_range(0.0, 6.0, 0.1) var tune_alert_cooldown: float = 2.0
## Živý svět, tělo (zivy_svet.md §4, pravidla 1–7, 20, 21): pád o zeď nebo roh, zakopnutí o ležící a
## odstrčení v hloučku. Stav a vyhodnocení drží `zombie_live_body.gd`, tady jen čísla pro F1.
@export_range(0.0, 0.5, 0.01) var tune_wall_fall_base: float = 0.15
@export_range(0.1, 0.6, 0.01) var tune_wall_fall_max_chance: float = 0.35
@export_range(2.2, 4.5, 0.1) var tune_wall_fall_min_speed: float = 3.0
@export_range(0.0, 2.0, 0.1) var tune_wall_fall_turn_weight: float = 1.0
@export_range(0.0, 2.0, 0.1) var tune_wall_fall_crowd_weight: float = 1.0
@export_range(0.2, 1.0, 0.05) var tune_wall_fall_wall_margin: float = 0.5
@export_range(0.6, 2.0, 0.1) var tune_wall_fall_lie: float = 1.2
@export_range(10.0, 90.0, 1.0) var tune_wall_fall_cooldown: float = 30.0
@export_range(20.0, 180.0, 5.0) var tune_wall_fall_global_cooldown: float = 60.0
@export_range(15.0, 40.0, 1.0) var tune_wall_fall_radius: float = 25.0
@export_range(0.0, 12.0, 0.5) var tune_wall_fall_noise: float = 6.0
@export_range(0.3, 1.2, 0.05) var tune_body_trip_radius: float = 0.7
@export_range(0.15, 0.8, 0.05) var tune_body_trip_stagger: float = 0.35
@export_range(0.0, 0.4, 0.01) var tune_body_trip_fall_chance: float = 0.1
@export_range(0.1, 1.0, 0.05) var tune_shove_block_time: float = 0.4
@export_range(1.0, 5.0, 0.1) var tune_shove_speed: float = 2.5
@export_range(1.0, 10.0, 0.5) var tune_shove_cooldown: float = 3.0

var state: Brain.State = Brain.State.WANDER
## Důvod posledního přechodu stavu (Brain.Reason, pravidlo 88), F3 ho ukáže.
var last_reason: int = Brain.Reason.NONE
## Cítí cíl jen dotekem, mimo kužel i blízký smysl (pravidla 79 a 80).
var _touch_only: bool = false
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
## Tělo (pravidlo 86, `Body`): souběžný automat vedle mozku. `_bt` = časovače těla (hit-stop `freeze`,
## vstávání po proměně `rise`/`rise_total`, zapotácení `stagger` a odolnost `immunity`, sražení `down_t`,
## `down_lie`, odolnost po vstání `down_immunity`, přelézání `climbing`), `_body_state` = stav z posledního kroku.
var _bt: Dictionary = Body.initial_timers()
var _body_state: int = Body.State.FREE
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
## LOD AI (BUG-37): klidná bloudící zombie dál než `tune_ai_lod_radius` m od všech hráčů přemýšlí jen každý
## `tune_ai_lod_every`-tý fyzikální snímek (1 = vypnuto), mezi tím jde dál. Poloměr je za dohledem, periferií
## i okrajem obrazovky; hluk nebo zahlédnutí ji probudí hned.
@export_range(1, 6, 1) var tune_ai_lod_every: int = 3
@export_range(20.0, 80.0, 1.0) var tune_ai_lod_radius: float = 35.0
var _lod_acc: float = 0.0
var scripted: bool = false
## Poslední příčina vyrušení z krmení (0 blízkost, 1 zrak, 2 hluk), -1 = nevyrušena.
var disturb_cause: int = -1
var _scripted_goal: Vector3 = Vector3.ZERO
var _scripted_speed: float = 0.0
var _scripted_reach: float = 0.0
var _scripted_arrived_sent: bool = false
var _feed_victim: Vector3 = Vector3.ZERO
var _feed_elapsed: float = 0.0

## Živý svět, tělo (0.0.11): pád o zeď, zakopnutí, odstrčení (`zombie_live_body.gd`).
var live_body: LiveBody = null
var _home: Vector3
var _rng := RandomNumberGenerator.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_i: int = 0
var _path_ready: bool = false
## Pravidlo 93: odškrtnuté rohy cesty [x, z, čas `_clock`] pro metriku návratu a bod, na který zombie
## naposledy mířila (návrat se počítá jen při změně bodu).
var _ticked: PackedVector3Array = PackedVector3Array()
var _follow_wp: Vector3 = Vector3.ZERO
var _has_follow_wp: bool = false
## BUG-33: od tohoto času `_clock` platí odškrtnuté rohy. Odhoz, pád, přelézání a změna stavu zombii
## přesunou nebo jí dají nový druh cíle; nová cesta přes dřív minutý roh pak není návrat.
var _ticked_since: float = -INF
var _pending_noise_valid: bool = false
## Co přilákalo čekající INVESTIGATE (noční světlo), a co zombii přilákalo naposledy; maže se při návratu do bloudění.
## `lure_source` čte i bouchání (Domov 22): INVESTIGATE od světla je podnět „ano“ `Stimulus.LIGHT`.
var _pending_lure: int = Brain.Lure.NOISE
var lure_source: int = Brain.Lure.NONE
## Podráždění 0–2 a strhnutí (zivy_svet 9–19), vedle `lure_source`, ne stav mozku.
var irritation: IrritationState = IrritationState.new(self)
var _pending_noise: Vector3 = Vector3.ZERO
## Čekající hluk je krok hráče zblízka, spustí CHASE (pravidlo 82).
var _pending_step: bool = false
## Detektor kroužení (pravidlo 83): okno, zbývající čas obrácení, střed a nový směr obcházení,
## cíl hledání, ke kterému se po obrácení vrátí.
var _loop_acc: Dictionary = {}
var _loop_reverse_left: float = 0.0
var _loop_center: Vector2 = Vector2.ZERO
var _loop_dir: int = 0
var _loop_saved_target: Vector3 = Vector3.ZERO
var _loop_had_target: bool = false
var _notice_progress: float = 0.0
var _lost_time: float = 0.0
var _search_time_left: float = 0.0
## Běží čas hledání (zombie došla do středu)?
var _search_looking: bool = false
var _attack_time_left: float = 0.0
## Přelézání (pravidla 22–24): běží, odkud kam, uplynulý čas a zda začalo v CHASE.
var _climb_from: Vector3 = Vector3.ZERO
var _climb_to: Vector3 = Vector3.ZERO
var _climb_t: float = 0.0
var _climb_chasing: bool = false
var _climb_will_fall: bool = false
## Délka a výška oblouku běžícího přelézání (překážka `tune_climb_time` a CLIMB_HOP, okno podle Domov 28).
var _climb_dur: float = 1.0
var _climb_hop: float = CLIMB_HOP
## Domov 28: okno, kterým zombie právě leze (drží jeho token), jinak null.
var _climb_window: Node3D = null
## Domov 27: povolené dveře, jejichž token zombie drží, a zda teď čeká za držitelem (F3).
var _choke_node: Node3D = null
var choke_waiting: bool = false
## Fáze opakovaného výpadu (`Brain.burst_step`).
var _burst: Dictionary = Brain.burst_initial()
## Setrvačnost (F3, pravidlo 17): požadovaná rychlost v CHASE, rozběhnuté a poslední dokončené přestřelení (m).
var _desired_velocity: Vector3 = Vector3.ZERO
var _overrun_acc: float = 0.0
var _last_overrun: float = 0.0
var _daze_left: float = 0.0
## Obrana 12.5: arénový scénář chtěl, ať chycení drží až do resetu (`hold_grab`).
var _grab_hold: bool = false
## Rvačka (0.0.3e+): drží hráče v rvačce? Póza odpočtu (0–1, záporná = žádná), náklon (°) a přiblížení (m)
## z `grapple_pose`; omámení po konci rvačky (s, záporné = `POST_GRAB_DAZE_LEGACY`).
var in_grapple: bool = false
var _grapple_k: float = -1.0
var _grapple_lean: float = 0.0
var _grapple_approach: float = 0.0
var _release_daze: float = -1.0
var _material: StandardMaterial3D

# --- Obrana (0.0.3d) ---
var health: float = 100.0
var dead: bool = false
var _knockback_vel: Vector3 = Vector3.ZERO
var _knockback_left: float = 0.0
## Kdo zombii naposledy zasáhl: po zapotácení ho honí bez reakční doby (pravidlo 21).
var _hit_by: Node3D = null
## Zbývající nápřah výpadu (s), 0 = žádný výpad (BUG-17).
var _lunge_left: float = 0.0
var _dead_overlay: StandardMaterial3D
## Záblesk zásahu (pravidlo 64): zbývající čas a bílý materiál přes model i kapsli.
var _flash_left: float = 0.0
var _flash_overlay: StandardMaterial3D
## Barva záblesku podle účinku rány (sekce 12.4, pravidlo 93).
var _flash_color: Color = Color(1.0, 1.0, 1.0, 0.9)
## Náklon `Visual` z fyziky (výpad dopředu = záporný, zapotácení dozadu = kladný), rad. Cuk se k němu
## skládá v `_apply_tilt` jako max (pravidlo 76), takže fyzika a obraz cuku si nepřepisují náklon.
var _pose_tilt: float = 0.0
## Cuk (pravidlo 74): úhel zásahu (rad) a čas od zásahu (s); INF = žádný cuk neběží.
var _flinch_angle: float = 0.0
var _flinch_t: float = INF
## Kam ucukne trup a hlava od poslední rány (`Body.recoil_dir`, pravidlo 101); (1, 0) = záklon.
var _recoil: Vector2 = Vector2(1.0, 0.0)
## Tělesný projev přechodu stavu (pravidlo 96, `Body.Cue`) a čas od jeho začátku (s); jen obraz.
var _cue: int = Body.Cue.NONE
var _cue_t: float = 0.0
# --- Kolo 2B (pravidla 53, 58–62, 100) ---
## Násobič rychlosti z kulhání (1 = zdravá, nejníž `tune_limp_floor`), do F4 nebo smrti.
var limp: float = 1.0
## Zóna, která zombii poslala na zem (`Melee.Zone`: nohy = podražení, hlava = sražení; BUG-31).
var _down_zone: int = Melee.Zone.LEGS
## Zóna posledního zásahu a kolik s ji ještě ukazuje F3 (pravidlo 72).
var last_hit_zone: int = Melee.Zone.TORSO
var _last_zone_left: float = 0.0
## Podlomení nohy po zásahu do nohou bez podražení (pravidlo 61), čas od zásahu (s).
var _buckle_t: float = INF
## Fáze kymácení kulhající zombie v rytmu kroku (pravidlo 62), rad.
var _limp_phase: float = 0.0

## Natočení hlavy vůči tělu (rad); směr pohledu = `view_yaw()` (pravidlo 18).
var head_yaw: float = 0.0

# --- Periferní vidění (periferni_videni.md, pravidla 6–18) ---
## Měřiče zahlédnutí (s) podle `instance_id` hráče (co-op: každý hráč zvlášť).
var _glimpse_meters: Dictionary = {}
## Zahlédnutí v tomto snímku čeká na mozek jako hluk (pravidlo 8).
var _glimpse_pending: bool = false
## Poslední zahlédnuté místo (přesně, bez chyby sluchu) a kolik s ho ještě ukazuje F3.
var last_glimpse_pos: Vector3 = Vector3.ZERO
var _glimpse_line_left: float = 0.0
## Ohlédnutí (podstav INVESTIGATE, pravidlo 9): kam, a jak dlouho se už dívá (−1 = otáčí se).
var _look_back: bool = false
var _look_back_pos: Vector3 = Vector3.ZERO
var _look_back_held: float = -1.0
# --- Signál pozornosti (3F, pravidla 26–30) ---
## Zbývající zaražení (s), kam se škubne hlava, s od posledního signálu a náklon kapsle (x, z).
var _alert_left: float = 0.0
var _alert_pos: Vector3 = Vector3.ZERO
var _since_alert: float = INF
var _alert_lean: Vector2 = Vector2.ZERO
## Náklon podle zrychlení (předklon, úklon) a vodorovná rychlost minulého snímku (pravidlo 64).
var _lean: Vector2 = Vector2.ZERO
var _lean_prev_velocity: Vector3 = Vector3.ZERO
var _voice: Voice = null
## Bouchání (pravidla 37, 26, 27): zbývá s, do dalšího úderu s, překážka, její střed, jestli na ni
## zombie dosáhne (okno v patře = jen vrčí), odpočet další kontroly.
var _bang_left: float = 0.0
var _bang_tick_left: float = 0.0
var _bang_node: Node3D = null
var _bang_pos: Vector3 = Vector3.ZERO
var _bang_hits: bool = true
var _bang_check_left: float = 0.0
## Seed osobního násobiče úderu do barikády (Domov 23, `BarricadeLogic.bang_multiplier`).
var bang_seed: int = 0
## Domov 22: poslední podnět „ano“ z tabulky 22 a kdy přišel (hodiny `_clock`). Čím je zombie
## přilákaná do INVESTIGATE, drží `lure_source` (`Brain.Lure`, světlo z 0.0.8).
var bang_reason: int = BarricadeLogic.Stimulus.NONE
var _lure_clock: float = -1000.0
## Má slot u otvoru (bouchá); bez slotu jen čeká (pravidlo 25).
var _bang_slot: bool = false
## Iterace navigační mapy, ze které je spočítaná `_path` (zavřené dveře mění síť, pravidlo 36).
var _path_map_iter: int = -1
## Počet dotazů `map_get_path` této zombie (bot D6: čekající u otvoru cestu nepřepočítává, Domov 25).
var path_queries: int = 0
var _passages := PassageHearing.new()
## Jen pro řidiče bota (P6, sekce 9), ne `tune_*`: `debug_hold` = WANDER bez chůze, pauz, pohledů
## a GLANCE (končí odchodem z WANDER), `debug_deaf` = neslyší hluk.
var debug_hold: bool = false
var debug_deaf: bool = false

# --- Honička (0.0.3d, zombie_honicka.md, pravidla 1–8) ---
## Hráč, kterého zombie naposledy viděla v CHASE; stopa platí jen pro něj (co-op).
var _track_target: Node3D = null
## Stopa je „nabitá“ od posledního zrakového kontaktu do jejího konce (pravidlo 5).
var _track_armed: bool = false
var _tracking: bool = false
var _track_elapsed: float = 0.0
var _track_sample_left: float = 0.0
var _track_path_len: float = INF
## Předpovězený cíl (pravidlo 3), pro F3.
var _chase_aim: Vector3 = Vector3.ZERO
var _has_chase_aim: bool = false
## Odkud zombie naposledy vnímala `last_known` (směr ke středu hledání, pravidlo 13).
var _approach_from: Vector3 = Vector3.ZERO

# --- Hledání a dohledávání (pravidla 13–22) ---
var _ssub: SearchSub = SearchSub.TO_CENTER
var _search_center: Vector3 = Vector3.ZERO
var _search_dir: Vector3 = Vector3.ZERO
var _search_arrive: float = 1.0
var _search_points: Array[Vector3] = []
## Rozpracovaný výběr bodů hledání (BUG-37): kandidáti na navmeshi, délky cest (`SEARCH_LEN_TODO` = ještě ne).
var _sp_pending: bool = false
var _sp_center: Vector3 = Vector3.ZERO
var _sp_candidates: Array[Vector3] = []
var _sp_lengths: Array[float] = []
var _sp_waited: float = 0.0
var _search_i: int = 0
var _listen_left: float = 0.0
## Podstav vzdání uvnitř SEARCH (zbývá s), celková doba, strana otočky hlavy (±1) a „už se hrálo“.
var _giveup_left: float = 0.0
var _giveup_total: float = 0.0
var _giveup_side: float = 1.0
var _giveup_done: bool = false
var _listen_total: float = 0.0
var _listen_looks: Array[float] = []
var _linger_left: float = 0.0
## Doba v aktuálním stavu (s), pro hysterezi SEARCH ↔ INVESTIGATE.
var _state_time: float = 0.0
## Předpověď z kroků (P2): poslední slyšený hluk a odhad rychlosti k čekajícímu hluku.
var _heard_prev_pos: Vector3 = Vector3.ZERO
var _heard_prev_t: float = -INF
## Historie slyšených hluků pro opakování (noise_stop_logic) a poslední bod zastavení (F3, záznam pokusů).
var _noise_history: Array[Dictionary] = []
var last_noise_stop: Vector3 = Vector3.ZERO
var last_noise_stop_dist: float = -1.0
var _pending_noise_vel: Vector3 = Vector3.ZERO
## Stopa pro strojový řádek: ohlášená v této ztrátě, s od posledního sledování.
var _track_reported: bool = false
var _since_track: float = INF

# --- Procházení (0.0.3b) ---
var _wsub: WanderSub = WanderSub.PAUSE
## Hodiny procházení (s od startu): paměť POI, blokace.
var _clock: float = 0.0
var _target_set_at: float = -100.0  # `_clock` posledního nového cíle (stáří cesty honičky)
var _pois_ready: bool = false
## Šíření (0.0.9a): zóna, ve které zombie bloumá (prázdné = všechny body zájmu); POI se filtrují
## podle metadata `zone_id`. Změna zóny znovu načte body zájmu.
var zone_id: String = "":
	set(value):
		if value != zone_id:
			zone_id = value
			_pois_ready = false
			_poi_pos.clear()
			_poi_type.clear()
			_poi_blocked_until.clear()
			_memory.clear()
			_recent.clear()
			_cur_poi = -1
			_prev_poi = -1
## Pomalá zombie (m/s při honičce, 0 = běžná); tmavší a nakloněná, bez výpadů.
var slow_speed: float = 0.0
const SLOW_LEAN: float = 0.18
## Člen fronty: míří k `front_target` rychlostí `front_speed` (m/s), bez pauz a bez POI.
var front_member: bool = false
var front_target: Vector3 = Vector3.ZERO
var front_speed: float = 1.0
var _poi_pos: Array[Vector3] = []
var _poi_type: Array[String] = []
var _poi_blocked_until: Array[float] = []
## Fronta cest (BUG-37, sireni.md Výkon): rozpočet dotazů `map_get_path` na fyzikální snímek pro všechny zombie
## (nastavuje ředitel šíření z `tune_paths_per_frame`, 0 = bez omezení) a kolik jich v snímku `_path_slot_frame` padlo.
static var path_budget: int = 0
static var _path_slot_frame: int = -1
static var _path_slot_used: int = 0
## Rozpracovaný úsek bloudění: cesty k prvním POI (zbytek v dalších snímcích) a odkud se plánuje.
var _plan_paths: Array[PackedVector3Array] = []
var _plan_from: Vector3 = Vector3.INF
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
	add_to_group("viewable")
	add_to_group("tunable")
	_rng.randomize()
	bang_seed = _rng.randi()
	_home = Wander.wander_home(global_position, fixed_wander_home, wander_home)
	_material = StandardMaterial3D.new()
	_body.material_override = _material
	_apply_color()
	_start_wander_pause()
	Events.noise_emitted.connect(_on_noise)
	Events.light_emitted.connect(_on_light)
	_voice = Voice.new()
	_voice.name = "Voice"
	_voice.position = Vector3(0.0, VOICE_HEIGHT, 0.0)
	add_child(_voice)
	_collision_layer_on = collision_layer
	_collision_mask_on = collision_mask
	live_body = LiveBody.new()
	live_body.name = "LiveBody"
	live_body.zombie = self
	add_child(live_body)
	health = tune_health
	if not start_active:
		deactivate()


## Záblesk a cuk běží ve vykreslovacím snímku, ať doběhnou i během hit-stopu (záblesk i po smrti).
## Cuk je jen obraz: mění jen `Visual.rotation.x`, nic z `_physics_process` (pravidlo 75).
func _process(delta: float) -> void:
	var tilting := false
	if _flinch_t < tune_flinch_time:
		_flinch_t += delta
		tilting = true
	if _cue != Body.Cue.NONE:
		_cue_t += delta
		tilting = true
	if tilting:
		_apply_tilt()
	if _cue != Body.Cue.NONE and _cue_t >= Body.cue_time(_cue):
		_cue = Body.Cue.NONE
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left <= 0.0:
		_set_flash(false)


func _physics_process(frame_delta: float) -> void:
	_lod_acc += frame_delta
	if tune_ai_lod_every > 1 and _lod_calm() and not Lod.think_now(Engine.get_physics_frames(),
			get_instance_id() % tune_ai_lod_every, tune_ai_lod_every, _nearest_player_distance(),
			tune_ai_lod_radius, true):
		var t_skip := Probe.now()
		_apply_gravity_and_slide(frame_delta)
		Probe.add(&"z_lod_skip", t_skip)
		return
	# Po vynechaných snímcích LOD mozek a časovače dostanou celý uplynulý čas.
	var delta := _lod_acc
	_lod_acc = 0.0
	var t_all := Probe.now()
	var step := Body.body_step(_body_state, _bt, _body_inputs(), delta)
	_bt = step["timers"]
	_body_state = step["state"]
	if step["frozen"]:
		# Hit-stop: pohyb, mozek, časovače i klip stojí; zbytek světa běží dál (ne `Engine.time_scale`).
		_set_anim_paused(float(_bt["freeze"]) > 0.0)
		return
	if step["rising"]:
		_tick_rise(delta, step["rose"])
		return
	var stagger_ended: bool = step["stagger_ended"]
	if stagger_ended:
		_on_stagger_ended()
	var got_up: bool = step["got_up"]
	_tick_down(delta, got_up)
	if scripted:
		_tick_scripted(delta)
		return
	last_noise_age += delta
	_daze_left = maxf(_daze_left - delta, 0.0)
	_clock += delta
	_glance_cooldown_left = maxf(_glance_cooldown_left - delta, 0.0)
	_bias_left = maxf(_bias_left - delta, 0.0)
	_state_time += delta
	_since_alert += delta
	_glimpse_line_left = maxf(_glimpse_line_left - delta, 0.0)

	var t_sense := Probe.now()
	var players := _player_nodes()
	var sight := _sense_players(players)
	var target: Node3D = sight["target"]
	if _daze_left > 0.0:
		target = null
	# Periferie (pravidlo 8): zahlédnutí je podnět jako hluk, proto před `heard`.
	_tick_glimpse(players, sight["in_view"], delta)
	Probe.add(&"z_sense", t_sense)
	var t_brain := Probe.now()
	var sees: bool = target != null
	sees_target = sees
	# Pravidlo 79: cítí hráče dotekem (důvod přechodu); jen dotekem = nevidí (pravidlo 80).
	var touched: bool = sees and bool(sight["touch"])
	_touch_only = sees and bool(sight["touch_only"])
	var heard := _pending_noise_valid
	var tracked := _tick_track(target, delta)

	# BUG-28: během zaražení reakce středu stojí (pravidlo 27, signál nezrychlí CHASE).
	_notice_progress = Peripheral.notice_step(_notice_progress, sees, _alert_left > 0.0, delta)
	if state == Brain.State.CHASE:
		# Pravidlo 6 (zombie_honicka): stopa nuluje časovač ztráty jako slyšený hluk.
		_lost_time = Brain.update_lose_timer(_lost_time, sees, heard or tracked, delta)
	else:
		_lost_time = 0.0

	_tick_state_timers(delta)
	if state == Brain.State.CHASE:
		_update_last_known(target, heard, tracked)
		if sees:
			_note_lure(BarricadeLogic.Stimulus.PLAYER_SENSED)
	elif state == Brain.State.INVESTIGATE and lure_source == Brain.Lure.LIGHT:
		_note_lure(BarricadeLogic.Stimulus.LIGHT)
	_tick_loop(delta)

	var distance := INF
	if sees:
		distance = Brain.level_distance(global_position, target.global_position)
	_tick_burst(sees, distance, delta, target)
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
	# Ležící a vstávající zombie nechytá, rozběhnutý výpad se zruší (pravidlo 58).
	var in_opening := _choke_node != null or _climb_window != null
	var lunge := Brain.lunge_step(_lunge_left, state == Brain.State.CHASE, distance,
		Brain.grab_reach(in_opening, tune_attack_distance, tune_opening_grab_reach),
		Brain.grab_bonus(in_opening, tune_grab_lunge_reach), tune_grab_windup, is_staggered() or is_down() or bool(_bt["climbing"]), delta)
	if _lunge_left <= 0.0 and float(lunge["lunge_left"]) > 0.0:
		Events.zombie_lunge_started.emit(self)
	_lunge_left = lunge["lunge_left"]
	# Hystereze SEARCH ↔ INVESTIGATE: hluk zblízka ji nepřepíná každý snímek (nález z playtestu).
	var settled := Hunt.settle_inputs(state, _state_time, tune_state_min_time, heard, _arrived())
	var search_left := _tick_giveup(delta)
	var inputs := {
		"sees_target": sees,
		"touched": touched,
		"heard_noise": settled["heard"],
		"heard_step": heard and _pending_step,
		"notice_progress": _notice_progress,
		"notice_time": tune_notice_time,
		"lost_time": _lost_time,
		"lose_sight_time": tune_lose_sight_time,
		"search_time_left": search_left,
		"arrived": settled["arrived"],
		# Zapotácená zombie nechytá (pravidla 13 a 19 obrany); chytá jen konec výpadu (BUG-17).
		"distance_to_target": 0.0 if lunge["grab"] else INF,
		"attack_distance": tune_attack_distance,
		"attack_time_left": _attack_time_left,
		"grab_hold": _grab_hold,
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
		_burst = Brain.burst_initial()
		if disturbed == Brain.DISTURB_PROXIMITY and target == null:
			target = nearest
	var irritated := false
	if heard and next == Brain.State.INVESTIGATE:
		lure_source = _pending_lure
		if _pending_lure == Brain.Lure.LIGHT:
			Events.zombie_lured.emit(self, Brain.Lure.LIGHT, _flat_distance(global_position, _pending_noise))
		var was := irritation.level
		# Zivy_svet 10–14: hluk i světlo zvedá podráždění, zahlédnutí ne. Na úrovni 2 bez zaražení.
		irritated = not _glimpse_pending and irritation.stimulate(_pending_lure)
		_update_investigate_target(_pending_noise)
		if irritated and next == previous and was < Irritation.IRRITATED:
			enter_irritated(_pending_noise, Brain.Reason.IRRITATED)
		if _glimpse_pending:
			# Pravidla 9 a 13: po zahlédnutí (i novém v INVESTIGATE) začíná ohlédnutím.
			_start_look_back(_pending_noise)
	if next != previous:
		var reason: int = result["reason"]
		if irritated:
			_end_alert()
			reason = Brain.Reason.IRRITATED
		_enter_state(next, previous, target, not irritated, reason)
		if disturbed != Brain.DISTURB_NONE:
			Events.biter_disturbed.emit(self, disturb_cause)
		if result["emit_caught"] and target != null:
			_grab(target)
	_pending_noise_valid = false
	_pending_step = false
	_glimpse_pending = false
	if stagger_ended or got_up:
		# Po vstání honí útočníka bez reakční doby (pravidlo 60, jako 21).
		_chase_attacker()
	_tick_bang(delta)
	irritation.tick(delta)
	Probe.add(&"z_brain", t_brain)
	var t_move := Probe.now()

	if bool(_bt["climbing"]):
		# Přelézá (pravidlo 23): kinematicky přes překážku, neotáčí se, nechytá, nic ho nepřeruší.
		_tick_climb(delta)
		return
	if is_down():
		# Leží nebo vstává: nechodí, vidí a slyší dál (pravidlo 58). Kolize zůstává.
		velocity.x = 0.0
		velocity.z = 0.0
		_lean = Vector2.ZERO
		_apply_down_pose()
	elif is_staggered():
		# Stojí, neotáčí se, jen ji nese odhození (pravidlo 19 obrany). Vidí a slyší dál.
		var pushing := _knockback_left > 0.0
		velocity.x = _knockback_vel.x if pushing else 0.0
		velocity.z = _knockback_vel.z if pushing else 0.0
		_knockback_left = maxf(_knockback_left - delta, 0.0)
		# Zapotácení má vlastní náklon (`_pose_tilt`), náklon ze zrychlení se nesčítá.
		_lean = Vector2.ZERO
	else:
		_move(delta, target)
		# Kulhání (pravidlo 53) zpomalí každý pohyb z mozku; výpad je jen póza, nemění se.
		# V CHASE už je v požadované rychlosti (setrvačnost nese rychlost mezi snímky).
		if state != Brain.State.CHASE:
			velocity.x *= limp
			velocity.z *= limp
		if _choke_gate():
			# Domov 27: před povolenými dveřmi čeká za zombií, která v nich je.
			velocity.x = 0.0
			velocity.z = 0.0
			_desired_velocity = Vector3.ZERO
		_tick_limp_sway(delta)
		_tick_lean(delta)
		_apply_lunge_pose()
		if _try_start_climb():
			return
	Probe.add(&"z_move", t_move)
	var t_slide := Probe.now()
	var pre_slide := velocity
	_apply_gravity_and_slide(frame_delta)
	Probe.add(&"z_slide", t_slide)
	live_body.after_slide(pre_slide, delta, is_irritated())
	Probe.add(&"z_all", t_all)
	_lean_prev_velocity = Vector3(velocity.x, 0.0, velocity.z)
	if state == Brain.State.FEEDING:
		_apply_feed_pose()


## LOD AI: klidná = bloudí, bez čekajícího podnětu a s tělem, které nic nedělá.
func _lod_calm() -> bool:
	var busy := scripted or _bang_left > 0.0 or _alert_left > 0.0 or _daze_left > 0.0 or is_staggered() \
		or is_down() or bool(_bt.get("climbing", false)) or float(_bt.get("freeze", 0.0)) > 0.0 \
		or float(_bt.get("rise", 0.0)) > 0.0 \
		or _glimpsing()
	return Lod.calm(state == Brain.State.WANDER, _pending_noise_valid or _glimpse_pending, busy)


## Roste některý měřič zahlédnutí (periferie)?
func _glimpsing() -> bool:
	for m: float in _glimpse_meters.values():
		if m > 0.0:
			return true
	return false


func _nearest_player_distance() -> float:
	var best := INF
	for node in Actors.players(get_tree()):
		var p := node as Node3D
		if p != null:
			best = minf(best, _flat_distance(global_position, p.global_position))
	return best


# --- Bouchání do dveří a okna (Tělo a útěk 37–38, Interiéry 26–27, 32) ----------

## Bouchání: běží-li, odpočítá ho a vydá údery (hluk se zdrojem zombie); jinak občas zkusí, jestli
## cestu k cíli nezatarasily zavřené dveře nebo okno. Žádný nový stav mozku (Interiéry 29).
func _tick_bang(delta: float) -> void:
	if _bang_left > 0.0:
		var blocked := is_instance_valid(_bang_node) and bool(_bang_node.call("blocks"))
		if (state != Brain.State.CHASE and state != Brain.State.SEARCH and state != Brain.State.INVESTIGATE) \
				or not blocked:
			# Někdo dveře otevřel, nebo zombie přešla jinam: bouchání končí bez hledání.
			_stop_bang()
			return
		# Domov 24: odpočet běží od posledního podnětu „ano“, nový podnět ho obnoví.
		_bang_left = BarricadeLogic.bang_time_left(_clock, _lure_clock, tune_door_bang_time)
		if not _bang_slot:
			# Domov 25: čeká za bouchajícími, cestu nepřepočítává; slot zkouší každý krok.
			_bang_slot = _claim_bang_slot(_bang_node)
			_bang_tick_left = 0.0
		else:
			_bang_tick_left -= delta
		if _bang_slot and _bang_tick_left <= 0.0:
			_bang_tick_left += tune_door_bang_interval
			if _bang_hits:
				var node := _bang_node
				var broke := bool(node.call("bang", self))
				Events.noise_emitted.emit(_bang_pos, tune_door_bang_noise, self)
				Events.zombie_banged.emit(self, node)
				if broke:
					# Domov 5: otvor povolil, cesta je volná (navigace se přepočítá sama), bouchání končí.
					_stop_bang()
					return
			else:
				# Pravidlo 27: okno mimo dosah, jen vrčí.
				_voice.growl(tune_alert_sound_range)
		if _bang_left <= 0.0:
			_end_bang()
		return
	_bang_check_left -= delta
	if _bang_check_left > 0.0:
		return
	_bang_check_left = BANG_CHECK
	_try_start_bang()


## Pravidla 37 a 26: zombie došla na konec cesty, cíl (poslední známé místo, nebo hráč za oknem)
## je za zavřenými dveřmi nebo oknem u konce cesty → bouchá. Domov 22–25: jen přilákaná (podnět „ano“
## z tabulky 22 ne starší než `tune_door_bang_time`), nejvýš tolik, kolik má otvor slotů; ostatní čekají.
func _try_start_bang() -> void:
	if not (_hunting() or state == Brain.State.INVESTIGATE) or is_down() or is_staggered() or not _has_target \
			or not _path_ready or _path.is_empty():
		return
	var end := _path[_path.size() - 1]
	var goal := _target_pos
	if _flat_distance(end, goal) <= BANG_UNREACHED and absf(end.y - goal.y) < 1.5:
		return
	if _try_window_climb(end, goal):
		return
	var left := BarricadeLogic.bang_time_left(_clock, _lure_clock, tune_door_bang_time)
	if left <= 0.0:
		return
	var dist_end := _flat_distance(global_position, end)
	if dist_end > BANG_WAIT_DISTANCE:
		return
	var nodes: Array[Node3D] = []
	var infos: Array = []
	for node in get_tree().get_nodes_in_group("bang_barrier"):
		var n := node as Node3D
		if n != null and bool(n.call("blocks")):
			nodes.append(n)
			infos.append(n.call("bang_info"))
	var i := DoorLogic.bang_barrier(end, goal, infos, BANG_REACH)
	if i < 0:
		return
	var info: Dictionary = infos[i]
	var slot := _claim_bang_slot(nodes[i])
	if dist_end > BANG_START_DISTANCE:
		if slot:
			# Slot je volný: dojde až ke dveřím (čeká jen ten, komu slot chybí).
			_release_bang_slot(nodes[i])
			return
	_bang_node = nodes[i]
	_bang_slot = slot
	_bang_pos = info["pos"]
	_bang_hits = DoorLogic.window_reachable(float(info["sill"]), global_position.y)
	_bang_left = left
	_bang_tick_left = 0.0


## Domov 25: slot u otvoru (barikáda otvoru drží seznam bouchajících). Otvor bez barikády = vždy.
func _claim_bang_slot(node: Node3D) -> bool:
	var b: Object = node.get("barricade") if is_instance_valid(node) else null
	return bool(b.call("claim", self)) if b != null else true


func _release_bang_slot(node: Node3D) -> void:
	var b: Object = node.get("barricade") if is_instance_valid(node) else null
	if b != null:
		b.call("release", self)


## Konec bouchání bez hledání (otvor povolil nebo se otevřel, zombie přešla jinam): uvolní slot.
func _stop_bang() -> void:
	# Otvor mohl zmizet (přestavba interiéru): uvolní jen platný (uvolněný uzel do typovaného parametru nesmí).
	if is_instance_valid(_bang_node):
		_release_bang_slot(_bang_node)
	_bang_left = 0.0
	_bang_node = null
	_bang_slot = false


## Domov 22: podnět `stim` (vidí hráče, hluk) zaznamená jako „ano“, když podle tabulky přiláká k bouchání.
## Mimo CHASE se hodnotí jako INVESTIGATE (hluk zombii do INVESTIGATE přivede); rvačka a žraní ne.
func _note_lure(stim: int) -> void:
	if state == Brain.State.ATTACK or state == Brain.State.FEEDING:
		return
	var as_state := state if state == Brain.State.CHASE else Brain.State.INVESTIGATE
	if BarricadeLogic.should_bang(as_state, stim):
		_lure_clock = _clock
		bang_reason = stim


## Domov F3 a boti: odkdy (s) trvá poslední podnět „ano“ a jestli zombie u otvoru jen čeká bez slotu.
func bang_lure_age() -> float:
	return _clock - _lure_clock


func is_bang_waiting() -> bool:
	return _bang_left > 0.0 and not _bang_slot


## Otvor, u kterého zombie bouchá nebo čeká (null = žádný).
func bang_target() -> Node3D:
	return _bang_node if _bang_left > 0.0 else null


## Pravidlo 38: po bouchání SEARCH od dveří (střed = místo zombie, směr od dveří).
func _end_bang() -> void:
	if is_instance_valid(_bang_node):
		_release_bang_slot(_bang_node)
	_bang_slot = false
	_bang_left = 0.0
	_bang_node = null
	last_known = global_position
	has_last_known = true
	last_dir = Vector3.ZERO
	_approach_from = Vector3(_bang_pos.x, global_position.y, _bang_pos.z)
	_enter_state(Brain.State.SEARCH, state, null, true, Brain.Reason.LOST)


## Bouchá zombie právě do dveří nebo okna (F3, záznam)?
func is_banging() -> bool:
	return _bang_left > 0.0


## Hráči ve skupině `player` (co-op: žádný není „ten jediný“).
func _player_nodes() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in Actors.players(get_tree()):
		var p := node as Node3D
		if p != null:
			result.append(p)
	return result


## Vybere nejbližšího hráče, kterého zombie vidí. Vrací {"target": Node3D nebo null, "in_view": Array}.
func _sense_players(players: Array[Node3D]) -> Dictionary:
	var positions: Array[Vector3] = []
	var seen: Array = []
	var in_view_list: Array = []
	var touch_list: Array = []
	var touch_only_list: Array = []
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
		# Skrytost ve tmě (den_noc.md pravidlo 18): zkracuje jen dosah, úhel a blízký smysl zůstávají.
		range_m *= _sight_factor_of(pl)
		var target_eye := p.global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
		# Blízký smysl: plížení počítá i stání s drženým plížením (BUG-16 kolo 2); dosah zraku ne.
		var close_sneak := pl.is_sneaking() if pl != null else false
		var sense_r := Brain.close_sense_radius(tune_sense_radius, close_sneak, tune_close_sense_sneak)
		var in_view := Brain.can_see(eye, view_yaw(), p.global_position, range_m,
			deg_to_rad(tune_sight_half_angle), sense_r, false)
		# Dotek (pravidlo 79) bez paprsku; paprsek jen nad dosahem doteku a pro kandidáty,
		# kteří by jinak byli vidět (šetří fyziku).
		var touch := Brain.touches(Brain.level_distance(global_position, p.global_position), close_sneak,
			tune_touch_range, tune_close_sense_sneak)
		seen.append(touch or (in_view and not _wall_between(eye, target_eye)))
		touch_list.append(touch)
		touch_only_list.append(touch and not in_view)
		in_view_list.append(in_view)
	var idx := Brain.closest_visible(global_position, positions, seen)
	# `in_view` = ve středním kuželu nebo blízkém smyslu (bez zdi), periferie je nepočítá (pravidlo 5).
	# `touch` = cítí dotekem; `touch_only` = jen dotekem, mimo kužel i blízký smysl (nevidí, pravidlo 80).
	return {"target": players[idx] if idx >= 0 else null, "in_view": in_view_list,
		"touch": touch_list[idx] if idx >= 0 else false,
		"touch_only": touch_only_list[idx] if idx >= 0 else false}


## Násobič dosahu zraku vůči hráči podle jeho skrytosti (nastavuje `DayNight`); bez hráče / bez noci 1.
func _sight_factor_of(pl: Player) -> float:
	return pl.sight_factor if pl != null else 1.0


## Noční aktivita (pravidlo 21): rychlost bloudění a šance na pauzu podle `Events.daylight` a uzlu DayNight.
func _night_wander_mult() -> float:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn == null:
		return 1.0
	return DayClock.wander_speed_mult(Events.daylight, float(dn.get("tune_night_wander_speed")))


func _night_pause_mult() -> float:
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn == null:
		return 1.0
	return DayClock.pause_mult(Events.daylight, float(dn.get("tune_night_pause")))


func _wall_between(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Zeď pro hluk: jako `_wall_between`, ale prkna zatlučeného okna (skupina `sound_transparent`) hluk
## propouští jako celé okno (Domov 10), zrak ne.
func _noise_wall_between(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
	for i in 4:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		var body := hit["collider"] as Node
		if body == null or not body.is_in_group("sound_transparent"):
			return true
		var ex := query.exclude
		ex.append(hit["rid"])
		query.exclude = ex
	return true


## Periferní vidění (pravidla 1–7, 13–18): měřič zahlédnutí pro každého hráče. Po dosažení prahu
## zombie hráče zahlédla: přesné místo jde do mozku jako slyšený hluk (bez `noisy_target`,
## `last_noise_pos` se nemění) a všechny měřiče se vynulují. Zahlédnutí má přednost před hlukem
## ve stejném snímku (přesné místo). `in_view` = hráči ve středu nebo blízkém smyslu (pravidlo 5).
func _tick_glimpse(players: Array[Node3D], in_view: Array, delta: float) -> void:
	if tune_peripheral_range <= 0.0 or not Peripheral.active_in(state, _daze_left > 0.0, active):
		_glimpse_meters.clear()
		return
	# Během ohlédnutí a zaražení měřiče nerostou (pravidlo 13), jen klesají.
	var growing := not _look_back and _alert_left <= 0.0
	var eye := global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var center := deg_to_rad(tune_sight_half_angle)
	var peri := deg_to_rad(tune_peripheral_half_angle)
	var meters: Array = []
	var distances: Array = []
	for i in players.size():
		var p := players[i]
		var glimpsing := false
		if growing and not bool(in_view[i]):
			var pl := p as Player
			var sneaking := pl != null and pl.current_mode == Stamina.Mode.SNEAK
			var range_m := Peripheral.peripheral_range(tune_peripheral_range, tune_peripheral_sneak_range, sneaking) \
				* _sight_factor_of(pl)
			var speed := _flat_velocity(p).length()
			# Paprsek zdi jen pro kandidáty, kteří projdou ostatním (šetří fyziku, pravidlo 4).
			if Peripheral.can_glimpse(eye, view_yaw(), p.global_position, speed, center, peri, range_m,
					tune_peripheral_min_speed, false):
				glimpsing = not _wall_between(eye, p.global_position + Vector3(0.0, SENSE_HEIGHT, 0.0))
		var id := p.get_instance_id()
		var meter := Peripheral.step_meter(float(_glimpse_meters.get(id, 0.0)), glimpsing, delta, tune_peripheral_decay)
		_glimpse_meters[id] = meter
		meters.append(meter)
		distances.append(_flat_distance(global_position, p.global_position))
	var idx := Peripheral.pick_glimpsed(meters, distances, tune_peripheral_notice_time)
	if idx < 0:
		return
	var who := players[idx]
	_glimpse_meters.clear()
	var at := who.global_position
	_pending_noise = at
	_pending_noise_vel = Vector3.ZERO
	_pending_noise_valid = true
	_pending_lure = Brain.Lure.NONE
	_glimpse_pending = true
	last_glimpse_pos = at
	_glimpse_line_left = GLIMPSE_LINE_TIME
	var forward := Vector2(-sin(view_yaw()), -cos(view_yaw()))
	var to := Vector2(at.x - global_position.x, at.z - global_position.z)
	var who_player := who as Player
	Events.zombie_glimpsed.emit(self, who, rad_to_deg(absf(forward.angle_to(to))), to.length(),
		_flat_velocity(who).length(), who_player != null and who_player.current_mode == Stamina.Mode.SNEAK)


## Ohlédnutí (pravidlo 9): zastaví, otočí tělo k místu a dívá se `tune_peripheral_look_time`.
func _start_look_back(at: Vector3) -> void:
	_look_back = true
	_look_back_pos = at
	_look_back_held = -1.0


func _tick_look_back(delta: float) -> void:
	var error := angle_difference(facing_yaw, _yaw_to(_look_back_pos))
	_look_back_held = Peripheral.look_back_step(_look_back_held, error, deg_to_rad(LOOK_BACK_REACHED_DEG), delta)
	if _look_back_held >= tune_peripheral_look_time:
		_look_back = false


## Signál pozornosti (3F, pravidla 26–30): zaražení, škubnutí hlavou (bez hlavy náklon kapsle)
## a zachrčení. Ne v CHASE, ATTACK, při omámení, u neaktivní zombie a v cooldownu. Hluk nevysílá.
func _try_alert(source: StringName, at: Vector3) -> void:
	if not Peripheral.alert_allowed(state, _daze_left > 0.0, active and float(_bt["rise"]) <= 0.0, _since_alert,
			tune_alert_cooldown):
		return
	_since_alert = 0.0
	_alert_left = tune_alert_freeze
	_alert_pos = at
	_alert_lean = Vector2.ZERO
	if not _has_head() and tune_alert_freeze > 0.0:
		_alert_lean = Peripheral.alert_lean(angle_difference(facing_yaw, _yaw_to(at)), ALERT_LEAN)
	if _voice != null:
		_voice.growl(tune_alert_sound_range)
	Events.zombie_alerted.emit(self, source, at)


## Zaražení (pravidla 27 a 28): stojí, tělo se neotáčí, hlava se škubne ke zdroji rychlostí
## `tune_alert_head_speed`. Časovače podstavů stojí, doba se tak připočte na jejich začátek.
func _tick_alert_freeze(delta: float) -> void:
	_alert_left = maxf(_alert_left - delta, 0.0)
	velocity.x = 0.0
	velocity.z = 0.0
	_wander_speed = 0.0
	var head_max := _head_max()
	var wanted := Wander.head_target(facing_yaw, _yaw_to(_alert_pos), head_max)
	head_yaw = clampf(move_toward(head_yaw, wanted, tune_alert_head_speed * delta), -head_max, head_max)
	if _char_visual != null:
		_char_visual.set_head_yaw(head_yaw)
	if _alert_left <= 0.0:
		_alert_lean = Vector2.ZERO
	rotation.y = facing_yaw


func _end_alert() -> void:
	_alert_left = 0.0
	_alert_lean = Vector2.ZERO


func _has_head() -> bool:
	return _char_visual != null and _char_visual.has_head()


func _head_max() -> float:
	return deg_to_rad(tune_head_turn_max) if _has_head() else 0.0


## Pořadí (pravidlo 87): vlastní hluk pryč, pak dosah (levné), až potom paprsek zdi.
func _on_noise(noise_pos: Vector3, radius: float, source: Node = null) -> void:
	var t_noise := Probe.now()
	_hear_noise(noise_pos, radius, source)
	Probe.add(&"z_noise", t_noise)


func _hear_noise(noise_pos: Vector3, radius: float, source: Node = null) -> void:
	var kind := Brain.noise_source_kind(source, self)
	if not Brain.noise_counts(state, kind):
		return
	radius = Brain.heard_radius(radius, kind, tune_zombie_noise_factor)
	if radius <= 0.0 or state == Brain.State.ATTACK or debug_deaf or scripted:
		return
	var factor := Hunt.hearing_factor(tune_hearing_factor, is_listening(), tune_listen_hearing, _daze_left > 0.0)
	if state == Brain.State.FEEDING:
		# Žeroucí zombie slyší zmenšený poloměr (pravidlo 12 proměny), zeď tlumí jako vždy.
		radius = Brain.feeding_hear_radius(radius, tune_hearing_factor, tune_feed_hearing_factor)
		factor = 1.0
	var glance := state == Brain.State.WANDER and Wander.glance_noise(radius, tune_glance_min_radius)
	if not Brain.noise_in_reach(global_position, noise_pos, radius, factor,
			tune_distant_noise_factor if glance else 1.0):
		return
	# Sluch po průchodech (zivy_svet 35–36): jiný prostor → graf místo paprsku, cíl = průchod.
	var via := _passages.hear(self, noise_pos, radius * factor, tune_hear_closed_passage_factor, _clock)
	var wall := via.is_empty() and _noise_wall_between(global_position + Vector3(0.0, SENSE_HEIGHT, 0.0),
		Vector3(noise_pos.x, global_position.y + SENSE_HEIGHT, noise_pos.z))
	var effective: float = via.get("reach", radius * factor * (tune_wall_muffle if wall else 1.0))
	if not bool(via.get("heard", Brain.can_hear(global_position, noise_pos, radius, factor, wall, tune_wall_muffle))):
		# Pásmo „tuší“ (pravidlo 20) se vyhodnotí před návratem a `_pending_noise` nemění (ne přes průchody).
		if via.is_empty() and Wander.glance_noise(radius, tune_glance_min_radius):
			irritation.pending_kind = kind
			_maybe_glance(noise_pos, effective)
		return
	last_noise_pos = noise_pos
	last_noise_radius = effective
	last_noise_age = 0.0
	_note_lure(BarricadeLogic.stimulus_of_noise(kind))
	var perceived := Brain.noisy_target(noise_pos, global_position, tune_hearing_error, _rng)
	var step := _is_close_step(kind, source, noise_pos)
	if not step:
		perceived = via["target"] if via.has("target") else _noise_stop_point(noise_pos, perceived, radius)
	# Pravidlo 10 (P2): rychlost ze dvou posledních slyšených kroků.
	var vel := Hunt.noise_velocity(_heard_prev_pos, _heard_prev_t, noise_pos, _clock, NOISE_VEL_GAP, NOISE_VEL_CAP)
	_heard_prev_pos = noise_pos
	_heard_prev_t = _clock
	# Z více hluků v jednom kroku platí ten nejbližší.
	if not _pending_noise_valid or _flat_distance(global_position, perceived) < _flat_distance(global_position, _pending_noise):
		_pending_noise = perceived
		_pending_noise_vel = vel
		_pending_step = step
		_pending_lure = Brain.Lure.NOISE
		irritation.pending_kind = kind
	_pending_noise_valid = true


## Vzdání (zivost_z_knih, bod 1): po vypršení hledání zombie `tune_giveup_time` s stojí (vnímá dál, mozek
## ji může vrátit do INVESTIGATE / CHASE), otočí hlavu a vzdychne. Vrací čas hledání pro mozek:
## dokud vzdání běží, je kladný, takže SEARCH_EXPIRED přijde až po něm.
func _tick_giveup(delta: float) -> float:
	var left := _search_time_left if _search_looking else tune_search_time
	if state != Brain.State.SEARCH or not _search_looking or left > 0.0:
		return left
	if not _giveup_done and tune_giveup_time > 0.0:
		_giveup_done = true
		_giveup_total = tune_giveup_time
		_giveup_left = tune_giveup_time
		_giveup_side = -1.0 if _rng.randf() < 0.5 else 1.0
		if _voice != null:
			_voice.growl(tune_alert_sound_range)
		Events.zombie_gave_up.emit(self)
	if _giveup_left > 0.0:
		_giveup_left = Hunt.giveup_step(_giveup_left, delta)
		if _giveup_left > 0.0:
			return GIVEUP_HOLD
	return 0.0


## Vzdává zombie právě hledání (F3, záznam pokusů)?
func is_giving_up() -> bool:
	return state == Brain.State.SEARCH and _giveup_left > 0.0


## Bod zastavení u hluku (zivost_z_knih, pravidla 6-9): bod v okruhu kolem vnímaného cíle, přichycený na
## navmesh a dosažitelný (3 pokusy, pak vnímaný cíl). Nezávisí na poloze hráče. Opakovaný a silný hluk
## okruh zmenšuje; celková odchylka od hluku nejvýš 4 m.
func _noise_stop_point(noise_pos: Vector3, perceived: Vector3, noise_radius: float) -> Vector3:
	var repeats := NoiseStop.repeats(_noise_history, noise_pos, _clock, tune_noise_repeat_window)
	NoiseStop.remember(_noise_history, noise_pos, _clock)
	var r := NoiseStop.radius(tune_noise_stop_radius, noise_radius, tune_noise_stop_ref, repeats,
		tune_noise_shrink, tune_noise_stop_min)
	r = NoiseStop.fit_radius(r, noise_pos, perceived)
	var result := perceived
	if r > 0.0:
		var map := get_world_3d().navigation_map
		var ready := NavigationServer3D.map_get_iteration_id(map) > 0
		for attempt in NOISE_STOP_TRIES:
			var p := NoiseStop.pick(perceived, r, _rng.randf(), _rng.randf())
			if not ready:
				result = p
				break
			var snapped := NavigationServer3D.map_get_closest_point(map, p)
			if _flat_distance(snapped, p) <= r and _path_length_to(snapped) != INF:
				result = snapped
				break
	last_noise_stop = result
	last_noise_stop_dist = _flat_distance(result, noise_pos)
	return result


## Kroužení (pravidlo 83): v CHASE a SEARCH hlídá vlastní otáčení; když se zombie točí v kruhu, míří
## na `tune_loop_reverse_time` s po kruhu opačným směrem (přepíše cíl honičky i hledání).
func _tick_loop(delta: float) -> void:
	if state != Brain.State.CHASE and state != Brain.State.SEARCH:
		_loop_acc = {}
		_loop_reverse_left = 0.0
		return
	var pos := Vector2(global_position.x, global_position.z)
	if _loop_reverse_left > 0.0:
		_loop_reverse_left -= delta
		if _loop_reverse_left > 0.0:
			var pt := Hunt.orbit_point(_loop_center, pos, _loop_dir, LOOP_STEP, LOOP_MIN_R)
			var aim := Vector3(pt.x, global_position.y, pt.y)
			var map := get_world_3d().navigation_map
			if NavigationServer3D.map_get_iteration_id(map) > 0:
				aim = NavigationServer3D.map_get_closest_point(map, aim)
			_set_target(aim)
		elif state == Brain.State.CHASE and has_last_known:
			_set_target(last_known)
		elif _loop_had_target:
			_set_target(_loop_saved_target)
		return
	var res := Hunt.loop_step(_loop_acc, pos, facing_yaw, delta,
		{"detect_time": tune_loop_detect_time, "radius": tune_loop_radius})
	_loop_acc = res["acc"]
	if not res["looped"] or tune_loop_reverse_time <= 0.0:
		return
	var dist := _flat_distance(global_position, last_known) if has_last_known else INF
	if not Hunt.loop_reverse_allowed(state == Brain.State.CHASE, dist, tune_close_range):
		return
	var center: Vector2 = res["center"]
	var dir := Hunt.orbit_dir(center, pos, Vector2(velocity.x, velocity.z))
	if dir == 0:
		return
	_loop_center = center
	_loop_dir = -dir
	_loop_reverse_left = tune_loop_reverse_time
	_loop_saved_target = _target_pos
	_loop_had_target = _has_target


## Obrací právě směr obcházení (pravidlo 83; F3)?
func loop_reversing() -> bool:
	return _loop_reverse_left > 0.0


## Krok hráče zblízka (pravidlo 82): hluk se zdrojem hráč u jeho nohou, hráč se neplíží.
func _is_close_step(kind: Brain.NoiseSource, source: Node, noise_pos: Vector3) -> bool:
	var pl := source as Player
	if pl == null:
		return false
	var at_source := _flat_distance(pl.global_position, noise_pos) <= STEP_AT_SOURCE
	return Brain.step_starts_chase(kind, at_source, pl.current_mode == Stamina.Mode.SNEAK,
		_flat_distance(global_position, noise_pos),
		Irritation.step_chase_range(tune_step_chase_range, tune_irritated_step_chase_range, irritation.level))


func _tick_state_timers(delta: float) -> void:
	match state:
		Brain.State.ATTACK:
			_attack_time_left = maxf(_attack_time_left - delta, 0.0)
		Brain.State.SEARCH:
			if _bang_left > 0.0:
				# Bouchá (pravidlo 38): hledání začne až po bouchání, od dveří.
				pass
			elif _sp_pending:
				_continue_search_points(delta)
			elif _search_looking:
				_search_time_left = maxf(_search_time_left - delta, 0.0)
			elif not _has_target or _arrived() \
					or _flat_distance(global_position, _search_center) <= _search_arrive:
				_begin_search_points()
		Brain.State.WANDER:
			_linger_left = maxf(_linger_left - delta, 0.0)


## CHASE: kam zombie míří. Vidí nebo sleduje stopou → skutečná pozice a předpověď (pravidla 3, 6),
## jinak poslední slyšený hluk (pravidlo 7 z 0.0.3).
func _update_last_known(target: Node3D, heard: bool, tracked: bool) -> void:
	var known: Node3D = target if target != null else (_track_target if tracked else null)
	if known != null:
		var previous := last_known
		last_known = known.global_position
		has_last_known = true
		_approach_from = global_position
		var flat := _flat_velocity(known)
		if flat.length() > 0.2:
			last_dir = flat.normalized()
		elif previous.distance_to(last_known) > 0.05:
			last_dir = Vector3(last_known.x - previous.x, 0.0, last_known.z - previous.z).normalized()
		var aim := _predicted_aim(known)
		_chase_retarget(aim)
	elif heard:
		last_known = _pending_noise
		has_last_known = true
		_approach_from = global_position
		_has_chase_aim = false
		# Pravidlo 10 (P2): podle kroků nadbíhá o `v × tune_lead_time × tune_noise_lead_factor`.
		var lead := _pending_noise_vel * tune_lead_time * tune_noise_lead_factor
		var aim := _clip_aim(last_known, last_known + lead) if lead.length_squared() > 0.0001 else last_known
		_chase_retarget(aim)


static func _flat_velocity(node: Node3D) -> Vector3:
	var body := node as CharacterBody3D
	return Vector3(body.velocity.x, 0.0, body.velocity.z) if body != null else Vector3.ZERO


## Krátká stopa (pravidla 4, 5, 24, 26): po ztrátě zraku zná zombie ještě `tune_track_time` s pozici
## hráče, kterého ztratila, dokud k němu vede cesta po navmesh do `tune_track_radius`. Vrací, jestli
## v tomto kroku sleduje. Zrak stopu „nabije“, konec ji vybije až do dalšího zrakového kontaktu.
func _tick_track(target: Node3D, delta: float) -> bool:
	_tracking = false
	_since_track += delta
	if state != Brain.State.CHASE:
		_track_armed = false
		_track_target = null
		return false
	if target != null:
		_track_target = target
		_track_armed = true
		_track_reported = false
		_track_elapsed = 0.0
		_track_sample_left = 0.0
		_track_path_len = INF
		return false
	if not _track_armed or not is_instance_valid(_track_target):
		_track_armed = false
		return false
	if not Hunt.track_allowed_at_barrier(_bang_left > 0.0, false):
		# U otvoru bez zraku řídí zombii zvuk, ne poloha hráče (žádné přepočty cesty).
		_track_armed = false
		return false
	_track_elapsed += delta
	_track_sample_left -= delta
	if _track_sample_left <= 0.0:
		_track_sample_left = TRACK_SAMPLE
		_track_path_len = _path_length_to(_track_target.global_position)
	if not Hunt.can_track(_track_elapsed, _track_path_len, tune_track_time, tune_track_radius, _daze_left > 0.0):
		_track_armed = false
		return false
	_tracking = true
	_since_track = 0.0
	if not _track_reported:
		_track_reported = true
		Events.zombie_track_started.emit(self, _track_target)
	return true


## Strojový řádek (pravidlo 28): sleduje stopou teď nebo před nejvýš `TRACK_RECENT` s.
func tracked_recently() -> bool:
	return _since_track <= TRACK_RECENT


## Délka cesty po navmesh od zombie k bodu; INF, když cesta neexistuje nebo mapa není hotová.
func _path_length_to(pos: Vector3) -> float:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return INF
	path_queries += 1
	var path := NavigationServer3D.map_get_path(map, global_position, pos, true)
	if path.is_empty() or _flat_distance(path[path.size() - 1], pos) > TRACK_REACH_TOLERANCE:
		return INF
	return Wander.path_length(path)


## Předpověď (pravidlo 3): bod, kde hráč bude za `t` s, zkrácený před zeď a přichycený na navmesh.
func _predicted_aim(known: Node3D) -> Vector3:
	var own_speed := maxf(_chase_speed_now(), 0.1)
	var aim := Hunt.predict_target(known.global_position, _flat_velocity(known), global_position, own_speed,
		tune_lead_time)
	return _clip_aim(known.global_position, aim)


## Bod předpovědi `aim` od výchozího místa `origin` (hráč nebo hluk), přichycený na navmesh. Když paprsek
## k němu narazí do překážky nebo je hráč zblízka, platí `origin` (pravidlo 81). Uloží ho jako cíl pro F3.
func _clip_aim(origin: Vector3, aim: Vector3) -> Vector3:
	var from := origin + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var to := Vector3(aim.x, from.y, aim.z)
	var ray_hit := false
	if from.distance_squared_to(to) > 0.0001:
		var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
		ray_hit = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	# Pravidlo 81: u překážky nebo zblízka bez předpovědi, přímo na hráče nebo hluk.
	if not Hunt.lead_allowed(_flat_distance(global_position, origin), tune_close_range, ray_hit):
		aim = origin
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		aim = NavigationServer3D.map_get_closest_point(map, aim)
	_chase_aim = aim
	_has_chase_aim = true
	return aim


## Zrychlení CHASE teď (pravidlo 80): vzdálenost od posledního známého místa, „vidí“ = zrakem, ne jen dotekem.
func _chase_accel() -> float:
	var dist := _flat_distance(global_position, last_known) if has_last_known else INF
	# Upřesnění 2026-12-17: přímo = cesta navmeshe k cíli nemá roh (u sloupu ho má i při výhledu).
	var direct := not (_path_ready and Hunt.path_bends(global_position, _path, _path_i, PATH_BEND_MIN))
	return Hunt.chase_accel_now(dist, sees_target and not _touch_only and direct, tune_close_range,
		tune_close_accel, tune_chase_accel)


func _chase_speed_now() -> float:
	if slow_speed > 0.0:
		return slow_speed
	return Brain.burst_speed(_burst, tune_chase_speed, tune_burst_speed)


## Krok výpadu (pravidla 19–21). Ohlášení zavrčí, předkloní a přebarví zombie a vyšle
## `Events.zombie_burst_telegraphed`; konec výpadu vyšle `zombie_burst_ended` (minul = nechytil).
func _tick_burst(sees: bool, distance: float, delta: float, target: Node3D = null) -> void:
	if slow_speed > 0.0:
		return  # pomalá zombie nevýpadá (šíření, pravidlo mixu rychlostí)
	var before: int = _burst["phase"]
	# Pravidlo 25: výpad začne, jen když hráč ohlášení slyšel (SoundScape hráče; bez něj platí vždy).
	var audible := _burst_audible(target) if before == Brain.Burst.TELEGRAPH else true
	_burst = Brain.burst_step(_burst, state == Brain.State.CHASE, sees, distance, delta, burst_tune(), audible)
	var after: int = _burst["phase"]
	if after == Brain.Burst.TELEGRAPH and bool(_burst.get("replay", false)):
		# Ohlášení nebylo slyšet: přehraje se znovu a výpad se odloží (pravidlo 25).
		_burst.erase("replay")
		if _voice != null:
			_voice.growl(tune_alert_sound_range)
		Events.zombie_burst_telegraphed.emit(self)
		return
	if after == before:
		return
	if after == Brain.Burst.TELEGRAPH:
		if _voice != null:
			_voice.growl(tune_alert_sound_range)
		Events.zombie_burst_telegraphed.emit(self)
	elif after == Brain.Burst.BURST:
		Events.zombie_burst_started.emit(self)
	elif before == Brain.Burst.BURST:
		Events.zombie_burst_ended.emit(self, state != Brain.State.ATTACK)
		if state == Brain.State.CHASE:
			# Přestřelený výpad (pravidlo 96): honí dál, ale zakolísá.
			_play_cue(Body.Cue.SWAY)
	_apply_color()


## Slyší hráč `target` řev ohlášení této zombie (smysly, pravidla 25, 27)? Rozhoduje `SoundScape` hráče
## (dosah řevu, akustická zeď); bez něj (testy, scény bez hráče) ano.
func _burst_audible(target: Node3D) -> bool:
	if target == null:
		var players := _player_nodes()
		if players.is_empty():
			return true
		target = players[0]
	var scape := target.get_node_or_null("SoundScape")
	if scape == null or not scape.has_method("burst_audible"):
		return true
	return bool(scape.call("burst_audible", self))


## Má se postava kreslit i mimo zorné pole hráče (smysly, pravidlo 12)? Útočící zombie a ta, která hráče drží.
func view_forced() -> bool:
	return state == Brain.State.ATTACK or _grab_hold


## Laditelná čísla výpadu pro `Brain.burst_step`.
func burst_tune() -> Dictionary:
	return Brain.burst_tune(tune_burst_telegraph, tune_burst_duration, tune_burst_cooldown,
		tune_burst_trigger_distance, tune_burst_min_distance)


## Fáze výpadu (`Brain.Burst`) a čas v ní, pro F3 a záznam.
func burst_phase() -> int:
	return _burst["phase"]


func burst_phase_time() -> float:
	return _burst["t"]


## Cíl v CHASE: vždy nejkratší cesta k předpovědi (Tělo a útěk, K5). Hystereze strany je pryč,
## kmitání u překážky tlumí setrvačnost (`Hunt.steer_velocity`), ne skript.
func _chase_retarget(pos: Vector3) -> void:
	if _has_target and _target_pos.distance_squared_to(pos) < 0.0001:
		return
	if not Hunt.chase_repath_due(_has_target, _flat_distance(_target_pos, pos), _clock - _target_set_at,
			CHASE_REPATH_MOVE, CHASE_REPATH_AGE):
		return
	_set_target(pos)


## Nový slyšený hluk přepíše cíl, když zombie nešetřila, je blíž než dosavadní cíl, je dosavadní cíl
## dosažen nebo je zombie podrážděná (zivy_svet 14: podnět posune cíl na nový zdroj).
func _update_investigate_target(noise: Vector3) -> void:
	var replace := state != Brain.State.INVESTIGATE or not _has_target or irritation.is_irritated() or _arrived() \
		or _flat_distance(global_position, noise) < _flat_distance(global_position, _target_pos)
	if replace:
		_set_target(noise)
		last_known = noise
		has_last_known = true
		# Jen slyšela: směr útěku nezná, hledání vezme směr od zombie k hluku (pravidlo 13).
		last_dir = Vector3.ZERO
		_approach_from = global_position if is_inside_tree() else position


## `alert` = false: vstup do INVESTIGATE bez signálu pozornosti (zombie z F5 hned po objevení).
func _enter_state(next: Brain.State, previous: Brain.State, target: Node3D, alert: bool = true,
		reason: int = Brain.Reason.NONE) -> void:
	state = next
	if next != previous:
		_state_time = 0.0
	_apply_color()
	if previous == Brain.State.FEEDING and next != Brain.State.FEEDING:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO
	if next != previous:
		last_reason = reason
		_ticked_since = _clock
		Events.zombie_state_changed.emit(self, previous, next, reason)
	if previous == Brain.State.WANDER and next != Brain.State.WANDER:
		# BUG-9: vyrušení čekající na další snímek i zvýhodnění směru k hluku patří jen k procházení.
		_glance_requested = false
		_bias_left = 0.0
		debug_hold = false
	if next != Brain.State.SEARCH:
		_giveup_left = 0.0
		_giveup_done = false
	if next != Brain.State.INVESTIGATE:
		_look_back = false
	if next == Brain.State.CHASE or next == Brain.State.ATTACK:
		# Signál CHASE nezdrží (pravidlo 26, pilíř).
		_end_alert()
	if next == Brain.State.WANDER:
		lure_source = Brain.Lure.NONE
		irritation.reset()
	match next:
		Brain.State.WANDER:
			# Přerušený úsek se zahodí, paměť POI zůstává (pravidlo 28).
			_cur_poi = -1
			_prev_poi = -1
			_last_backtrack = false
			if previous == Brain.State.SEARCH:
				# Dohledávání (zombie_honicka 21, mění pravidlo 10 procházení): domov ve středu
				# hledání, chvíli menší oblast, první úsek k nejbližšímu POI.
				_home = _search_center
				_linger_left = tune_linger_time
				_nearest_first = true
				_has_target = false
				_enter_pause(0.0, 0, 0.0, false)
				_need_leg = true
			else:
				_start_wander_pause()
		Brain.State.INVESTIGATE:
			# Cíl nastavil _update_investigate_target (hluk nebo zahlédnutí vyvolalo přechod).
			if previous != Brain.State.INVESTIGATE and alert:
				var src := &"glimpse" if _look_back else &"noise"
				_try_alert(src, _look_back_pos if _look_back else (_target_pos if _has_target else last_known))
		Brain.State.CHASE:
			_lost_time = 0.0
			_has_chase_aim = false
			if target != null:
				last_known = target.global_position
				has_last_known = true
				_set_target(last_known)
			elif _pending_noise_valid:
				# Honička z kroku zblízka (pravidlo 82): hráče nevidí, běží na slyšené místo.
				last_known = _pending_noise
				has_last_known = true
				_approach_from = global_position
				_set_target(last_known)
		Brain.State.SEARCH:
			# Pravidlo 13: střed = `last_known`, směr útěku `last_dir`, jinak od zombie ke středu.
			_search_looking = false
			_giveup_left = 0.0
			_giveup_done = false
			_sp_pending = false
			_search_time_left = tune_search_time
			if has_last_known:
				_search_center = last_known
			else:
				_search_center = global_position if is_inside_tree() else position
			_search_dir = Hunt.search_dir(last_dir, _approach_from, _search_center, SEARCH_DIR_MIN)
			_search_arrive = tune_arrive_distance
			_search_points.clear()
			_search_i = 0
			_listen_left = 0.0
			_ssub = SearchSub.TO_CENTER
			_has_chase_aim = false
			if has_last_known:
				_set_target(last_known)
		Brain.State.ATTACK:
			_attack_time_left = GRAB_DURATION_LEGACY
			_has_target = false
	if previous == Brain.State.ATTACK:
		_daze_left = _release_daze if _release_daze >= 0.0 else POST_GRAB_DAZE_LEGACY
		_release_daze = -1.0
		_notice_progress = 0.0
	if next != previous:
		# Pravidlo 96: přechod má jeden tělesný projev; signál pozornosti (3F) je projevem sám.
		_play_cue(Body.transition_cue(previous, next, reason, _alert_left > 0.0))


func _grab(target: Node3D) -> void:
	var player := target as Player
	if player != null:
		if player.is_held() or player.is_dead():
			# Obrana 12.5, pravidlo 98: druhé chycení drženého hráče se nepočítá. Mrtvého taky ne.
			return
		# Domov 29: chycení opustí úzké místo, rvačka vtáhne oba dovnitř a další zombie může projít.
		_leave_choke(target)
		if player.grab_mode == Player.GRAB_GRAPPLE:
			# Rvačka (0.0.3e+): drží, dokud ji `Grapple` neukončí (`grapple_end`). Chycení během
			# běžící rvačky je smrt (pravidlo 17); tahle zombie pak zůstane nad mrtvým.
			_grab_hold = true
			in_grapple = not player.in_grapple()
			player.grab_count += 1
			player.grapple.begin(self)
		else:
			player.grab(GRAB_DURATION_LEGACY)
	last_known = target.global_position
	has_last_known = true
	last_dir = Vector3.ZERO
	# Po chycení stojí ve středu hledání: směr útěku není (pravidlo 13).
	_approach_from = last_known
	Events.player_grabbed.emit(target, self)


## Pauza na místě (start, návrat do WANDER, F4 reset souseda): stání s rozhlížením, pak úsek.
func _start_wander_pause() -> void:
	_has_target = false
	_need_leg = false
	_enter_pause(_rng.randf_range(tune_wander_pause_min, maxf(tune_wander_pause_min, tune_wander_pause_max)),
		Wander.look_count(false, _rng), _pause_hard_cap(tune_wander_pause_max), false)


# --- Pohyb ---------------------------------------------------------------

func _move(delta: float, target: Node3D) -> void:
	if _alert_left > 0.0:
		_tick_alert_freeze(delta)
		return
	if state == Brain.State.WANDER:
		_wander_move(delta, target)
		_update_head(delta)
		rotation.y = facing_yaw
		return
	_look_on = false
	if _bang_left > 0.0:
		# Bouchá do dveří nebo okna: stojí čelem k nim (pravidla 37, 26).
		_desired_velocity = Vector3.ZERO
		velocity.x = 0.0
		velocity.z = 0.0
		_turn_towards(_bang_pos.x - global_position.x, _bang_pos.z - global_position.z, delta, tune_turn_speed)
		_wander_speed = 0.0
		_update_head(delta)
		rotation.y = facing_yaw
		return
	var move_dir := Vector3.ZERO
	var speed := 0.0
	var face_target := Vector3.ZERO
	var has_face_target := false
	var turn_rate := tune_turn_speed
	match state:
		Brain.State.INVESTIGATE:
			if _look_back:
				# Ohlédnutí (pravidlo 9): stojí, tělo k místu `tune_turn_speed`, hlava napřed.
				_tick_look_back(delta)
				face_target = _look_back_pos
				has_face_target = true
				_look_on = true
				_look_yaw = _yaw_to(_look_back_pos)
			elif _has_target and not _arrived():
				speed = tune_irritated_speed if irritation.is_irritated() else tune_investigate_speed
			if irritation.is_irritated():
				turn_rate = tune_irritated_turn_speed
		Brain.State.CHASE:
			turn_rate = tune_chase_turn_speed
			speed = _chase_speed_now()
			var known: Node3D = target if target != null else (_track_target if _tracking else null)
			if known != null:
				# Pravidlo 2: kužel míří na hráče, pohyb jde dál po cestě k předpovědi.
				face_target = known.global_position
				has_face_target = true
		Brain.State.SEARCH:
			speed = _search_move(delta)
		Brain.State.ATTACK:
			turn_rate = tune_chase_turn_speed
			if target != null:
				face_target = target.global_position
				has_face_target = true
		Brain.State.FEEDING:
			face_target = _feed_victim
			has_face_target = true
	if (state == Brain.State.INVESTIGATE or state == Brain.State.SEARCH) and speed > 0.0 \
			and _has_target and not loop_reversing():
		speed *= Hunt.arrive_factor(_flat_distance(global_position, _target_pos), tune_arrive_slow_radius,
			tune_arrive_distance, tune_arrive_min_factor)
	# Reakční doba: zombie zastaví a otočí se ke zjištěnému hráči.
	if target != null and state != Brain.State.CHASE and state != Brain.State.ATTACK:
		face_target = target.global_position
		has_face_target = true
		speed = 0.0
		_look_on = false

	if speed > 0.0 and _has_target:
		var waypoint: Variant = _follow_path()
		if waypoint != null:
			var next_pos: Vector3 = waypoint
			var flat := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
			if flat.length() > 0.01:
				move_dir = flat.normalized()
	if state == Brain.State.CHASE:
		# Setrvačnost (pravidlo 16): k požadované rychlosti nejvýš o `tune_chase_accel` m/s za s;
		# zblízka bez zraku ostře (pravidlo 80).
		_desired_velocity = move_dir * speed * limp
		var steered := Hunt.steer_velocity(velocity, _desired_velocity, _chase_accel(), delta)
		velocity.x = steered.x
		velocity.z = steered.z
		var over := Hunt.overrun_step(_overrun_acc, velocity, _desired_velocity, delta)
		_overrun_acc = over["acc"]
		if float(over["finished"]) >= OVERRUN_MIN:
			_last_overrun = over["finished"]
	else:
		_desired_velocity = Vector3.ZERO
		_overrun_acc = 0.0
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed

	if has_face_target:
		_turn_towards(face_target.x - global_position.x, face_target.z - global_position.z, delta, turn_rate)
	elif _look_on and state == Brain.State.SEARCH:
		_turn_to_yaw(_look_yaw, tune_turn_speed, delta)
	elif move_dir != Vector3.ZERO:
		_turn_towards(move_dir.x, move_dir.z, delta, turn_rate)
	_wander_speed = Vector2(velocity.x, velocity.z).length()
	_update_head(delta)
	rotation.y = facing_yaw


func _turn_towards(dx: float, dz: float, delta: float, rate: float) -> void:
	_turn_to_yaw(atan2(-dx, -dz), rate, delta)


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
	var head_max := _head_max()
	var wanted := 0.0
	if is_giving_up():
		wanted = clampf(Hunt.giveup_head_yaw(_giveup_left, _giveup_total,
			deg_to_rad(tune_giveup_head_sweep) * _giveup_side), -head_max, head_max)
	elif (state == Brain.State.WANDER or state == Brain.State.SEARCH or _look_back) and _look_on:
		wanted = Wander.head_target(facing_yaw, _look_yaw, head_max)
	head_yaw = clampf(move_toward(head_yaw, wanted, HEAD_TURN_SPEED * delta), -head_max, head_max)
	if _char_visual != null:
		_char_visual.set_head_yaw(head_yaw)


# --- Hledání (0.0.3d, docs/design/zombie_honicka.md, pravidla 13–20) -------

## Po příchodu do středu: spustí čas hledání a vybere body (pravidla 14, 15, 18). Body závisí jen
## na středu, směru útěku, navmesh a náhodě (pravidlo 20).
func _begin_search_points() -> void:
	var t_sp := Probe.now()
	_begin_search_points_now()
	Probe.add(&"zp_search_points", t_sp)


## Kandidáti se vyberou hned, cesty k nim rozložené do 0,1 s (`_continue_search_points`). Kandidát se zvlášť
## nepřichytává (map_get_closest_point stojí na městě 0,26 ms), posoudí ho konec cesty (`Hunt.search_path_length`).
func _begin_search_points_now() -> void:
	_search_looking = true
	_search_time_left = tune_search_time
	_search_points.clear()
	_search_i = 0
	_sp_pending = false
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		var center := NavigationServer3D.map_get_closest_point(map, _search_center)
		var raw := Hunt.search_candidates(center, _search_dir, tune_search_radius, tune_search_extrapolate, _rng)
		_sp_candidates.clear()
		_sp_lengths.clear()
		for c in raw:
			_sp_candidates.append(c)
			_sp_lengths.append(SEARCH_LEN_TODO)
		_sp_center = center
		_sp_waited = 0.0
		_sp_pending = true
		_search_points_step(0.0)
		return
	_finish_search_points()


## Další snímek výběru bodů hledání (BUG-37).
func _continue_search_points(delta: float) -> void:
	var t_sp := Probe.now()
	_search_points_step(delta)
	Probe.add(&"zp_search_points", t_sp)


## Spočítá podíl cest na tento snímek (do `SEARCH_PATH_MAX_WAIT` s všechny, sloty fronty cest zabere),
## a když jsou všechny, vybere body (pravidla 14, 15, 18).
func _search_points_step(delta: float) -> void:
	_sp_waited += delta
	var todo: Array[int] = []
	for i in _sp_lengths.size():
		if _sp_lengths[i] == SEARCH_LEN_TODO:
			todo.append(i)
	var n: int = Hunt.search_paths_now(todo.size(), _sp_waited, SEARCH_PATH_MAX_WAIT,
		1.0 / float(Engine.physics_ticks_per_second))
	if n > 0:
		_take_paths(n)  # zabere sloty fronty, ať bloudění ostatních v tomhle snímku ustoupí
	var map := get_world_3d().navigation_map
	for k in n:
		var i: int = todo[k]
		path_queries += 1
		var path := NavigationServer3D.map_get_path(map, _sp_center, _sp_candidates[i], true)
		_sp_lengths[i] = Hunt.search_path_length(_sp_candidates[i], _sp_center, path, SEARCH_SNAP_TOLERANCE,
			tune_search_radius)
		if not path.is_empty():
			_sp_candidates[i] = path[path.size() - 1]  # bod na navmeshi
	if n < todo.size():
		return
	_sp_pending = false
	for i in Hunt.pick_search_points(_sp_center, _sp_candidates, _sp_lengths, tune_search_path_max, tune_search_points,
			_search_dir, tune_search_cone):
		_search_points.append(_sp_candidates[i])
	_finish_search_points()


func _finish_search_points() -> void:
	if _search_points.is_empty():
		_start_search_listen(false)
	else:
		_ssub = SearchSub.GO
		_set_target(_search_points[0])


## Naslouchání na bodu (`listening`, pravidla 16, 17) nebo rozhlížení po posledním bodu (18).
## 1–2 pohledy, první na bodu míří ve směru útěku; bez směru útěku navíc pohled ke středu (16a).
func _start_search_listen(listening: bool) -> void:
	_ssub = SearchSub.LISTEN if listening else SearchSub.LOOK
	_listen_total = tune_listen_time if listening else SEARCH_LOOK_ROUND
	_listen_left = _listen_total
	var has_dir := _search_dir != Vector3.ZERO and listening
	var dir_yaw := atan2(-_search_dir.x, -_search_dir.z) if has_dir else 0.0
	var count := 1 + _rng.randi_range(0, 1)
	_listen_looks = Hunt.listen_looks(dir_yaw, has_dir, facing_yaw, Wander.look_sequence(_rng, count, tune_look_angle))
	if _search_dir == Vector3.ZERO:
		# BUG-23 (zombie_honicka 16a): bez směru útěku se aspoň jednou podívá zpět ke středu.
		_listen_looks = Hunt.with_center_look(_listen_looks, global_position, _search_center, facing_yaw,
			SEARCH_DIR_MIN)
	_has_target = false


## Pohyb v SEARCH podle podstavu. Vrací rychlost (po cestě k `_target_pos`).
func _search_move(delta: float) -> float:
	match _ssub:
		SearchSub.TO_CENTER, SearchSub.GO:
			if _ssub == SearchSub.GO and _arrived():
				_start_search_listen(true)
				return 0.0
			return tune_investigate_speed if _has_target and not _arrived() else 0.0
		_:
			_listen_left -= delta
			if not _listen_looks.is_empty():
				var per := _listen_total / float(_listen_looks.size())
				var idx := clampi(int((_listen_total - _listen_left) / maxf(per, 0.01)), 0, _listen_looks.size() - 1)
				_look_yaw = _listen_looks[idx]
				_look_on = true
			if _listen_left <= 0.0:
				if _ssub == SearchSub.LISTEN:
					_search_i += 1
				if _ssub == SearchSub.LISTEN and _search_i < _search_points.size():
					_ssub = SearchSub.GO
					_set_target(_search_points[_search_i])
				else:
					_start_search_listen(false)
	return 0.0


## Naslouchá zombie právě na bodu hledání (zesílený sluch, F3)?
func is_listening() -> bool:
	return state == Brain.State.SEARCH and _ssub == SearchSub.LISTEN


# --- Procházení (0.0.3b, docs/design/zombie_prochazeni.md) ---------------

func _wander_move(delta: float, target: Node3D) -> void:
	_look_on = false
	if debug_hold and target == null:
		# Řidič bota (P6): stojí bez chůze, pauz, pohledů a GLANCE; podněty běží normálně.
		_glance_requested = false
		_wander_speed = 0.0
		velocity.x = 0.0
		velocity.z = 0.0
		return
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
	var factor := Hunt.arrive_factor(minf(_remaining, to_end), tune_arrive_slow_radius, tune_arrive_distance,
		tune_arrive_min_factor)
	return Vector2(_leg_speed * factor, 1.0)


func _on_leg_arrived() -> void:
	if front_member:
		_has_target = false
		_enter_pause(0.0, 0, 0.0, false)
		_need_leg = true
		return
	_prev_poi = _cur_poi
	_cur_poi = _leg_poi
	_last_backtrack = _leg_backtrack
	if _leg_poi >= 0:
		_memory = Wander.memory_visit(_memory, _leg_poi, _clock)
		_recent = Wander.recent_after_visit(_recent, _leg_poi)
	_has_target = false
	if _rng.randf() < tune_pause_chance * _night_pause_mult():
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
	if state != Brain.State.WANDER or _glance_cooldown_left > 0.0 or debug_hold:
		return
	if not Wander.distant_noise(_flat_distance(global_position, noise_pos), effective_radius, tune_distant_noise_factor):
		return
	var perceived := Brain.noisy_target(noise_pos, global_position, tune_hearing_error, _rng)
	if irritation.level >= Irritation.ALERT and not _pending_noise_valid:
		# Zivy_svet 12–13: druhý podnět v okně je i vzdálený hluk; mozek z něj udělá podrážděné INVESTIGATE.
		_pending_noise = perceived
		_pending_noise_vel = Vector3.ZERO
		_pending_step = false
		_pending_lure = Brain.Lure.NOISE
		_pending_noise_valid = true
		return
	irritation.stimulate(Brain.Lure.NOISE)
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
	_try_alert(&"glance", _glance_pos)


## Vybere a nastaví další úsek (pravidla 1-11, 26). False = navigace ještě není připravená
## nebo není kam jít; zkusí se znovu další snímek (stojí v PAUSE).
func _begin_leg() -> bool:
	var t_leg := Probe.now()
	var ok := _begin_leg_now()
	Probe.add(&"zp_begin_leg", t_leg)
	return ok


func _begin_leg_now() -> bool:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return false
	if front_member:
		return _begin_front_leg(map)
	_ensure_pois(map)
	# Fronta cest: kolik cest k POI tento snímek nedostal, dopočítá se v dalších (zombie zatím stojí v PAUSE).
	if _plan_from.distance_squared_to(global_position) > 0.25 or _plan_paths.size() > _poi_pos.size():
		_plan_paths.clear()
		_plan_from = global_position
	for _k in _take_paths(_poi_pos.size() - _plan_paths.size()):
		path_queries += 1
		_plan_paths.append(NavigationServer3D.map_get_path(map, global_position, _poi_pos[_plan_paths.size()], true))
	if _plan_paths.size() < _poi_pos.size():
		return false
	var paths: Array[PackedVector3Array] = _plan_paths.duplicate()
	_plan_paths.clear()
	_plan_from = Vector3.INF
	var lengths: Array[float] = []
	var here: Array[float] = []
	var blocked: Array[bool] = []
	for i in _poi_pos.size():
		var poi_path := paths[i]
		var reached := not poi_path.is_empty() \
			and _flat_distance(poi_path[poi_path.size() - 1], _poi_pos[i]) <= POI_REACH_TOLERANCE
		lengths.append(Wander.path_length(poi_path) if reached else -1.0)
		here.append(_flat_distance(global_position, _poi_pos[i]))
		blocked.append(_clock < _poi_blocked_until[i] or _in_safe_home(_poi_pos[i]))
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
		# Pravidlo 9: bez POI nebo kandidáta náhodný bod v kruhu (pár pokusů v tomtéž snímku, v rámci fronty cest).
		var tries := _take_paths(4)
		if tries == 0:
			return false
		for _attempt in tries:
			var goal := Wander.pick_fallback_target(_home, _home_radius(), global_position, tune_leg_min, _rng)
			if _in_safe_home(goal):
				continue
			path_queries += 1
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
	_leg_speed = Wander.leg_speed(tune_wander_speed * _night_wander_mult(), tune_pace_variation, _rng)
	_midleg_at = _remaining * _rng.randf_range(0.3, 0.7) if _rng.randf() < tune_midleg_stop_chance else -1.0
	_wsub = WanderSub.WALK
	_stuck_buf.clear()
	_stat_speed_min = minf(_stat_speed_min, _leg_speed)
	_stat_speed_max = maxf(_stat_speed_max, _leg_speed)
	_stat_octants[Wander.octant(_target_pos - global_position)] += 1
	return true


## Kolik z `want` dotazů na cestu smí zombie tento fyzikální snímek položit (fronta cest, `path_budget`).
func _take_paths(want: int) -> int:
	var slot := Wander.take_path_slots(Engine.get_physics_frames(), _path_slot_frame, _path_slot_used, path_budget, want)
	_path_slot_frame = slot["frame"]
	_path_slot_used = slot["used"]
	return slot["granted"]


## Úsek člena fronty: cesta po navmesh k `front_target` (šíření, kap. 6).
func _begin_front_leg(map: RID) -> bool:
	if _flat_distance(global_position, front_target) < 1.0:
		return false  # už stojí na místě, cestu nehledá (každý snímek)
	if _take_paths(1) == 0:
		return false  # fronta cest: zkusí se další snímek
	path_queries += 1
	var path := NavigationServer3D.map_get_path(map, global_position, front_target, true)
	if path.size() < 2:
		return false
	_leg_poi = -1
	_leg_backtrack = false
	_path = path
	_path_i = 0
	_path_ready = true
	_target_pos = path[path.size() - 1]
	_has_target = true
	_seg = 0
	_remaining = Wander.path_length(path)
	_leg_speed = front_speed
	_midleg_at = -1.0
	_wsub = WanderSub.WALK
	_stuck_buf.clear()
	return true


## Nový cíl člena fronty; úsek se vybere znovu.
func set_front_target(target: Vector3, speed: float) -> void:
	front_member = true
	front_target = target
	front_speed = speed
	_has_target = false
	_need_leg = true


## Člen fronty se vrací k bloumání (rozpuštění fronty, přilákání hlukem).
func clear_front() -> void:
	front_member = false
	_has_target = false
	_need_leg = true


func _wander_params() -> Dictionary:
	return {
		"leg_min": tune_leg_min, "leg_max": tune_leg_max, "wander_radius": _home_radius(),
		"arrive_distance": tune_arrive_distance, "gate_bonus": tune_poi_gate_bonus,
		"memory_decay": tune_memory_decay, "memory_floor": tune_memory_floor,
		"backtrack_chance": tune_backtrack_chance, "noise_bias": tune_noise_bias,
	}


## Poloměr domácí oblasti: během dohledávání `tune_linger_radius` (pravidlo 21).
func _home_radius() -> float:
	return Hunt.home_radius(_linger_left, tune_linger_radius, tune_wander_radius)


## Body zájmu ze skupiny `wander_poi`, přichycené na navmesh (jednou, až je mapa připravená).
## Cíle bloudění nevedou do domova hráče ani do okruhu evakuace ve stavu OPEN (`SafeAreas`); do honičky tam
## zombie vejde. Okruh vzniká až za běhu, proto se kontroluje i při výběru nohy, ne jen v cache POI.
func _in_safe_home(pos: Vector3) -> bool:
	return SafeAreas.contains(get_tree(), pos)


func _ensure_pois(map: RID) -> void:
	if _pois_ready:
		return
	_pois_ready = true
	for node in get_tree().get_nodes_in_group("wander_poi"):
		var marker := node as Node3D
		if marker == null or not Wander.poi_in_home_zone(StringName(marker.get_meta("zone_id", &"")), home_zone):
			continue
		if zone_id != "" and String(marker.get_meta("zone_id", zone_id)) != zone_id:
			continue
		if _in_safe_home(marker.global_position):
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


## Vynuluje stopu, předpověď, body hledání, naslouchání a dohledávání
## (zombie_honicka, sekce 10: nový život po proměně a rychlý reset Shift+F4).
func _reset_hunt() -> void:
	_stop_bang()
	_track_target = null
	_track_armed = false
	_tracking = false
	_track_elapsed = 0.0
	_track_sample_left = 0.0
	_track_path_len = INF
	_has_chase_aim = false
	_approach_from = Vector3.ZERO
	_ssub = SearchSub.TO_CENTER
	_search_center = Vector3.ZERO
	_search_dir = Vector3.ZERO
	_search_points.clear()
	_search_i = 0
	_listen_left = 0.0
	_giveup_left = 0.0
	_giveup_done = false
	_listen_looks.clear()
	_linger_left = 0.0
	_heard_prev_t = -INF
	_noise_history.clear()
	_pending_noise_vel = Vector3.ZERO
	_track_reported = false
	_since_track = INF


## Město 0.0.4b: body zájmu se při příštím úseku načtou znovu (nový výřez, jiná zóna domova
## `home_zone`). Volá úroveň před `activate`.
func reload_pois() -> void:
	_pois_ready = false
	_poi_pos.clear()
	_poi_type.clear()
	_poi_blocked_until.clear()
	_reset_wander()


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
	_target_set_at = _clock
	_path_ready = false
	_ensure_path()


## Spočítá cestu po navmesh (až je mapa připravená). Používá přímo NavigationServer3D:
## navmesh leží kousek nad podlahou a NavigationAgent3D měří 3D vzdálenost k bodům cesty,
## takže by je zombie nikdy „nedosáhla“. Vodorovné sledování bodů je spolehlivější.
func _ensure_path() -> void:
	if _path_ready or not _has_target:
		return
	if _bang_left > 0.0:
		# Domov 25: bouchající i čekající zombie stojí a cestu nepřepočítává (až po bouchání).
		return
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return
	var t_p := Probe.now()
	_path_i = 0
	_path_ready = true
	_path_map_iter = NavigationServer3D.map_get_iteration_id(map)
	# Pravidlo 37: k nedosažitelnému průchodu cestu nehledá, stojí a poslouchá (prázdná cesta = došla).
	if _passages.skip_path(_target_pos, _clock, _path_map_iter):
		_path = PackedVector3Array()
		return
	path_queries += 1
	_path = NavigationServer3D.map_get_path(map, global_position, _target_pos, true)
	Probe.add(&"zp_ensure_path", t_p)
	if not _hunting():
		_passages.path_result(self, _target_pos, _path, _clock, tune_unreachable_retry_s, _path_map_iter)
	_detour_to_barrier(map)


## Pravidla 37 a 26: cíl honičky je nedosažitelný (zavřené dveře, hráč za oknem) → cesta vede
## k místu před zavřenou překážkou, kudy by se k cíli šlo nejkratší cestou; tam pak zombie bouchá.
func _detour_to_barrier(map: RID) -> void:
	if not _hunting() or _path.is_empty():
		return
	var end := _path[_path.size() - 1]
	if _flat_distance(end, _target_pos) <= BANG_UNREACHED and absf(end.y - _target_pos.y) < 1.5:
		return
	var infos: Array = []
	var reach: Array = []
	var paths: Array[PackedVector3Array] = []
	for node in get_tree().get_nodes_in_group("bang_barrier"):
		# Domov 28: k rozbitému oknu na dosah taky (zombie jím poleze).
		if not bool(node.call("blocks")) and not _can_climb_window(node as Node3D):
			continue
		var info: Dictionary = node.call("bang_info")
		var pos: Vector3 = info["pos"]
		if _flat_distance(pos, _target_pos) > DETOUR_RADIUS:
			continue
		var n: Vector3 = info["normal"]
		var away := pos - n * signf((_target_pos - pos).dot(n))
		var spot := DoorLogic.bang_spot(pos, n, Vector3(away.x, global_position.y, away.z), BANG_SPOT_OFFSET)
		path_queries += 1
		var p := NavigationServer3D.map_get_path(map, global_position, spot, true)
		var length := INF
		if not p.is_empty() and _flat_distance(p[p.size() - 1], spot) <= BANG_SPOT_OFFSET:
			length = 0.0
			for k in range(1, p.size()):
				length += p[k - 1].distance_to(p[k])
		infos.append(info)
		reach.append(length)
		paths.append(p)
	var i := DoorLogic.detour_barrier(_target_pos, infos, reach, sees_target)
	if i >= 0:
		_path = paths[i]
		_path_i = 0


## Honí zombie cíl (CHASE, nebo SEARCH cestou k poslednímu známému místu)?
func _hunting() -> bool:
	return state == Brain.State.CHASE or (state == Brain.State.SEARCH and _ssub == SearchSub.TO_CENTER)


## Další nesplněný bod cesty nebo null, když je cesta dojitá. Odškrtnuté mezilehlé rohy si pamatuje
## pro metriku návratu (pravidlo 93).
func _advance_path() -> Variant:
	while _path_i < _path.size() and _waypoint_done(_path_i):
		if _path_i > 0 and _path_i < _path.size() - 1:
			var c := _path[_path_i]
			_ticked.append(Vector3(c.x, c.z, _clock))
		_path_i += 1
	if _path_i >= _path.size():
		return null
	return _path[_path_i]


## Je bod cesty `i` splněný (pravidlo 93)? Cíl jen v okruhu `PATH_GOAL_REACH`, roh v okruhu
## `tune_waypoint_reach` nebo když je za zombií (`Hunt.waypoint_passed`). První bod nemá příchozí úsek.
func _waypoint_done(i: int) -> bool:
	var corner := _path[i]
	if i == _path.size() - 1:
		return Brain.level_distance(global_position, corner) < PATH_GOAL_REACH
	var prev := _path[i - 1] if i > 0 else corner
	return Hunt.waypoint_passed(global_position, prev, corner, _path[i + 1], tune_waypoint_reach)


## Další bod cesty při honičce, hledání a scénce (pravidlo 93). Zombie dál od úseku cesty než
## `tune_path_max_distance` cestu přepočítá z místa, kde je. Když míří znovu na roh, který před chvílí
## odškrtla, pošle `Events.zombie_waypoint_returned` (metrika bota H1, cíl 0).
func _follow_path() -> Variant:
	if _path_ready and _path_map_iter >= 0 \
			and NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) != _path_map_iter:
		# Síť se změnila (dveře se zavřely nebo otevřely, vznikl interiér): stará cesta neplatí.
		_path_ready = false
	_ensure_path()
	if not _path_ready:
		return null
	if _path_i > 0 and _path_i < _path.size() \
			and Hunt.path_deviation(global_position, _path[_path_i - 1], _path[_path_i]) > tune_path_max_distance:
		_path_ready = false
		_ensure_path()
	var waypoint: Variant = _advance_path()
	if waypoint == null:
		_has_follow_wp = false
		return null
	var wp: Vector3 = waypoint
	if not _has_follow_wp or _flat_distance(wp, _follow_wp) > RETURN_EPS:
		_ticked = Hunt.prune_ticked(_ticked, _clock, RETURN_WINDOW, _ticked_since)
		if Hunt.waypoint_return(global_position, wp, _ticked, _clock, RETURN_WINDOW, RETURN_EPS,
				tune_waypoint_reach + RETURN_MARGIN):
			Events.zombie_waypoint_returned.emit(self, wp)
		_follow_wp = wp
		_has_follow_wp = true
	return waypoint


## Došla zombie k cíli? Blízko, nebo ji navigace označila za hotovou (cíl mimo síť).
func _arrived() -> bool:
	if not _has_target:
		return false
	if Brain.level_distance(global_position, _target_pos) <= tune_arrive_distance:
		return true
	return _path_ready and _advance_path() == null


func _apply_color() -> void:
	if _material == null:
		return  # mimo scénu (testy)
	_material.albedo_color = Brain.STATE_COLORS[state]
	if state == Brain.State.CHASE and int(_burst["phase"]) == Brain.Burst.TELEGRAPH:
		_material.albedo_color = BURST_TELEGRAPH_COLOR
	if slow_speed > 0.0:
		_material.albedo_color = _material.albedo_color.darkened(0.35)


## Záznam pokusů: jak dlouho v CHASE nevidí hráče (s).
func lost_time() -> float:
	return _lost_time


## Záznam pokusů: zbývající čas rozhlížení v SEARCH (s); 0 = ještě jde k poslednímu místu nebo jiný stav.
func search_time_left() -> float:
	return _search_time_left if state == Brain.State.SEARCH and _search_looking else 0.0


## Záznam pokusů: kam právě jde (cíl pohybu), nebo null.
func move_target() -> Variant:
	if _has_target:
		return _target_pos
	return null


## Honička a hledání pro F3 (pravidlo 27).
func debug_hunt() -> Dictionary:
	return {
		"tracking": _tracking,
		"track_left": maxf(tune_track_time - _track_elapsed, 0.0) if _tracking else 0.0,
		"has_aim": _has_chase_aim and state == Brain.State.CHASE,
		"aim": _chase_aim,
		"search_sub": String(SearchSub.keys()[_ssub]),
		"search_started": _search_looking,
		"center": _search_center,
		"points": _search_points,
		"point_i": _search_i,
		"listen_left": maxf(_listen_left, 0.0),
		"giveup_left": _giveup_left if is_giving_up() else 0.0,
		"listen_mult": tune_listen_hearing,
		"linger_left": _linger_left,
		"linger_radius": tune_linger_radius,
		"home": _home,
		"velocity": Vector3(velocity.x, 0.0, velocity.z),
		"desired": _desired_velocity,
		"burst_phase": int(_burst["phase"]),
		"burst_t": float(_burst["t"]),
		"overrun": _overrun_acc,
		"last_overrun": _last_overrun,
		"path": _path if _path_ready and state != Brain.State.WANDER else PackedVector3Array(),
		"path_i": _path_i,
		"ticked": Hunt.prune_ticked(_ticked, _clock, RETURN_WINDOW, _ticked_since),
	}


## Časovač pro debug: reakce / ztráta stopy / hledání (jinak 0).
## Pro F3 (periferni_videni, pravidla 24 a 30): nejvyšší měřič zahlédnutí (s), ohlédnutí,
## zbývající zaražení (s) a jak dlouho ještě ukazovat čáru ke zahlédnutému místu (s).
func glimpse_meter() -> float:
	var best := 0.0
	for m: float in _glimpse_meters.values():
		best = maxf(best, m)
	return best


func is_looking_back() -> bool:
	return _look_back


func alert_time_left() -> float:
	return _alert_left


func glimpse_line_time_left() -> float:
	return _glimpse_line_left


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
	_drop_chokes()
	_set_dead_look(false)
	dead = false
	active = false
	_bt["rise"] = 0.0
	visible = false
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("zombie")
	remove_from_group("viewable")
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
	add_to_group("viewable")
	set_physics_process(true)
	_bt["rise_total"] = maxf(rise_time, 0.0)
	_bt["rise"] = _bt["rise_total"]
	_body_state = Body.state_of(_bt)
	if float(_bt["rise"]) > 0.0:
		_apply_rise_pose()
	else:
		_finish_rise()


## Obrana 12.5 (pravidlo 96): drží chyceného hráče až do resetu. Volá arénový scénář po
## `Events.player_grabbed`; bez něj zombie pustí po `GRAB_DURATION_LEGACY` jako v 0.0.3.
func hold_grab() -> void:
	if state == Brain.State.ATTACK:
		_grab_hold = true


## Rvačka (pravidlo 4): póza odpočtu kousnutí `k` (0–1), náklon k hráči až `lean_deg` °, přiblížení
## až `approach` m. Volá `Grapple` každý snímek rvačky.
func grapple_pose(k: float, lean_deg: float, approach: float) -> void:
	_grapple_k = k
	_grapple_lean = lean_deg
	_grapple_approach = approach


## Konec rvačky (pravidla 18 a 20): pustí hráče, odletí o `push` m ve směru `away`, vrávorá `stagger` s
## (STAGGERED automatu `Body`), po odchodu z ATTACK je `daze` s omámená. Volá `Grapple`.
func grapple_end(away: Vector3, push: float, stagger: float, daze: float) -> void:
	in_grapple = false
	_grapple_k = -1.0
	_grab_hold = false
	_attack_time_left = 0.0
	_release_daze = daze
	var dir := Vector3(away.x, 0.0, away.z)
	if dir.length() > 0.001 and push > 0.0:
		_knockback_vel = dir.normalized() * (push / KNOCKBACK_TIME)
		_knockback_left = KNOCKBACK_TIME
	if stagger > 0.0:
		_bt["stagger"] = stagger
		_pose_tilt = STAGGER_TILT
		_lunge_left = 0.0
	elif push > 0.0:
		# Couvnutí bez vrávorání (pravidlo 20): odhoz nese jen zapotácení, krátké stačí na 0,5 m.
		_bt["stagger"] = KNOCKBACK_TIME
	if _visual != null:
		_visual.position.z = 0.0


## Okamžitá honička bez reakční doby, s úvodním sprintem (proměněný soused vidí hráče blízko).
func start_chase(target: Node3D) -> void:
	if not active or target == null:
		return
	_daze_left = 0.0
	_burst = Brain.burst_initial()
	_notice_progress = tune_notice_time
	_enter_state(Brain.State.CHASE, state, target, true, Brain.Reason.SCRIPT)


## Šetření na `pos` bez slyšeného hluku (proměněný soused tuší hráče za zdí, pravidlo 9 z 0.0.3c).
## `alert` = false: bez signálu pozornosti (zombie z F5 nemá zachrčet hned po objevení).
func start_investigate(pos: Vector3, alert: bool = true) -> void:
	if not active:
		return
	_daze_left = 0.0
	_update_investigate_target(pos)
	_enter_state(Brain.State.INVESTIGATE, state, null, alert, Brain.Reason.SCRIPT)


## Vstává? (F3 souseda ukazuje zbývající čas.)
func rise_time_left() -> float:
	return float(_bt["rise"])


## Krok vstávání po proměně (odpočet dělá `Body.body_step`); `rose` = v tomto kroku dovstala.
func _tick_rise(delta: float, rose: bool) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_apply_gravity_and_slide(delta)
	if not rose:
		_apply_rise_pose()
	else:
		_finish_rise()


## Greybox vstání: tělo se zvedá z polohy na zemi (překlopené dopředu) do stoje.
func _apply_rise_pose() -> void:
	var total := float(_bt["rise_total"])
	var lying := float(_bt["rise"]) / total if total > 0.0 else 0.0
	lying = lying * lying  # nejdřív se prudce zvedne, pak se dorovná
	_visual.rotation.x = -PI * 0.5 * lying
	_visual.position.y = 0.35 * lying


func _finish_rise() -> void:
	_bt["rise"] = 0.0
	_visual.rotation = Vector3.ZERO
	_visual.position = Vector3.ZERO
	if not Events.noise_emitted.is_connected(_on_noise):
		Events.noise_emitted.connect(_on_noise)
	risen.emit(self)


## Čistý start mozku po probuzení: WANDER kolem `_home`, žádné staré stopy, hluky ani časovače.
func _reset_brain() -> void:
	var previous := state
	_drop_chokes()
	_grab_hold = false
	in_grapple = false
	_grapple_k = -1.0
	_release_daze = -1.0
	state = Brain.State.WANDER
	sees_target = false
	_apply_color()
	if previous != state:
		last_reason = Brain.Reason.RESET
		Events.zombie_state_changed.emit(self, previous, state, Brain.Reason.RESET)
	last_known = Vector3.ZERO
	has_last_known = false
	last_dir = Vector3.ZERO
	last_noise_radius = 0.0
	last_noise_age = INF
	velocity = Vector3.ZERO
	_has_target = false
	_path_ready = false
	_ticked = PackedVector3Array()
	_ticked_since = -INF
	_has_follow_wp = false
	_pending_noise_valid = false
	_notice_progress = 0.0
	_lost_time = 0.0
	_search_time_left = 0.0
	_search_looking = false
	_sp_pending = false
	_attack_time_left = 0.0
	_reset_hunt()
	# Domov 22: nový život bez přilákání.
	lure_source = Brain.Lure.NONE
	irritation.reset(true)
	bang_reason = BarricadeLogic.Stimulus.NONE
	_lure_clock = -1000.0
	_burst = Brain.burst_initial()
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
	_bt = Body.initial_timers()
	_body_state = Body.State.FREE
	_knockback_vel = Vector3.ZERO
	_knockback_left = 0.0
	_hit_by = null
	_lunge_left = 0.0
	_set_anim_paused(false)
	if _flash_left > 0.0:
		_flash_left = 0.0
		_set_flash(false)
	_pose_tilt = 0.0
	_flinch_t = INF
	_flinch_angle = 0.0
	# Kolo 2B: zdravé nohy, stojí, bez odolnosti proti sražení.
	limp = 1.0
	_last_zone_left = 0.0
	_buckle_t = INF
	_limp_phase = 0.0
	if _visual != null:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO
	# Periferie a signál pozornosti: měřiče, ohlédnutí i zaražení od nuly; řidič bota nastaví znovu.
	_glimpse_meters.clear()
	_glimpse_pending = false
	_glimpse_line_left = 0.0
	_look_back = false
	_look_back_held = -1.0
	_end_alert()
	_since_alert = INF
	debug_hold = false
	debug_deaf = false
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
	add_to_group("viewable")
	set_physics_process(true)
	_bt["rise"] = 0.0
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
	_enter_state(Brain.State.FEEDING, state, null, true, Brain.Reason.SCRIPT)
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
		var next_pos := _scripted_goal
		var waypoint: Variant = _follow_path()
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
	if _climb_window != null:
		# Domov 28: každý zásah lezení oknem přeruší a vrátí zombii ven.
		_abort_window_climb()
	var attacker := hit.attacker
	var rising := float(_bt["rise"]) > 0.0
	var down := is_down()
	# Kolo 2B: sražení (hlava) a podražení (nohy) od hybnosti, ne ležící ani s odolností (54, 59, 60, 100).
	# Pravidlo 114: kop do výpadu (nápřah nebo skok) nepodrazí ani nezapotácí, jen ubere zdraví a rozkulhá.
	var lunge_holds := not down and Melee.kick_holds_lunge(hit.kick, _lunge_left)
	var knocked := not rising and not lunge_holds and Melee.knocks_down(hit.zone, hit.impulse, tune_trip_impulse,
		tune_head_knockdown_impulse, down, float(_bt["down_immunity"]))
	# Rvačka (pravidlo 14): rána zblízka držící zombii nerozhodí, neodhodí ani nesrazí.
	if in_grapple:
		knocked = false
	# Ležící, vstávající a právě sražená zombie se nepotácí ani neodlétá (pravidla 59 a 105).
	var still := rising or down or knocked or in_grapple
	# Pravidlo 101: i lehký zásah rozhodí aspoň na `tune_stagger_floor`, odolnost platí dál.
	var r := Melee.resolve_hit(health, float(_bt["stagger"]), float(_bt["immunity"]), hit.damage,
		Melee.kick_lunge_stagger(lunge_holds, Body.hit_stagger(hit.stagger, tune_stagger_floor, still)),
		0.0 if still or lunge_holds else hit.knockback)
	health = r["health"]
	_hit_by = attacker
	last_hit_zone = hit.zone
	_last_zone_left = LAST_ZONE_SHOW
	hit.was_down = down
	hit.limp_after = limp
	hit.reaction = Melee.hit_reaction(r["killed"], rising or down, r["staggered"], knocked)
	if r["killed"]:
		hit.killed = true
		Events.zombie_hit.emit(self, attacker, hit)
		_die(attacker)
		flash_hit(hit.effect)
		return 0.0
	flash_hit(hit.effect)
	freeze(hit.hitstop)
	# Kulhání platí i u ležící (pravidla 53 a 59).
	limp = Melee.limp_after(limp, hit.limp_step, tune_limp_floor)
	hit.limp_after = limp
	if knocked:
		_knock_down(hit.zone)
		hit.knocked_down = true
	elif hit.zone == Melee.Zone.LEGS and not still and not lunge_holds:
		_buckle_t = 0.0
	var new_stagger := 0.0
	if r["staggered"]:
		new_stagger = r["stagger_left"]
		_bt["stagger"] = new_stagger
		# Odhoz jen se zapotácením (sekce 12, pravidlo 80); zásah při odolnosti jen cukne.
		var dir := Vector3(hit.dir.x, 0.0, hit.dir.z)
		var push: float = r["knockback"]
		if dir.length() > 0.001 and push > 0.0:
			_knockback_vel = dir.normalized() * (push / KNOCKBACK_TIME)
			_knockback_left = KNOCKBACK_TIME
			hit.knockback_applied = push
			_ticked_since = _clock
		_lunge_left = 0.0
		_pose_tilt = STAGGER_TILT
		if _visual != null:
			_visual.position.z = 0.0
	if hit.reaction == &"flinch" or hit.reaction == &"stagger":
		# Cuk (pravidla 74 a 76): větší z cuku a náklonu zapotácení, výpad dál běží (75).
		_flinch_angle = Melee.flinch_angle(hit.effect, {"flinch_min": tune_flinch_min, "flinch_max": tune_flinch_max})
		_flinch_t = 0.0
		_recoil = Body.recoil_dir(hit.dir, facing_yaw)
		if hit.reaction == &"stagger":
			# Pravidlo 101: zapotácená zombie zakolísá (projev podle 96).
			_play_cue(Body.Cue.SWAY)
		_apply_tilt()
	if Hunt.chase_on_hit(state, rising, dead):
		# Zasažená zombie ví o útočníkovi hned, bez reakční doby; zapotácená stojí dál
		# (nález z playtestu, dřív až po zapotácení). Konec zapotácení cíl obnoví.
		_chase_attacker()
	hit.stagger_applied = new_stagger
	Events.zombie_hit.emit(self, attacker, hit)
	return new_stagger


## Spustí tělesný projev `cue` (pravidlo 96) od začátku; NONE nic nemění. Jen obraz (`_apply_tilt`).
func _play_cue(cue: int) -> void:
	if cue == Body.Cue.NONE:
		return
	_cue = cue
	_cue_t = 0.0


## Probíhající projev přechodu (`Body.Cue`, NONE = žádný), pro F3 a testy.
func body_cue() -> int:
	return _cue


## Hit-stop (pravidlo 63): zombie na `duration` s ztuhne (pohyb, mozek, časovače, klip).
func freeze(duration: float) -> void:
	_bt["freeze"] = maxf(float(_bt["freeze"]), duration)
	_set_anim_paused(float(_bt["freeze"]) > 0.0)


func is_frozen() -> bool:
	return float(_bt["freeze"]) > 0.0


## Záblesk zásahu (pravidlo 64, sekce 12.4 pravidlo 93): model i kapsle blikou podle účinku rány
## `effect` (S): slabá rána krátce a šedě, silná `tune_hit_flash_time` s bíle.
func flash_hit(effect: float = 1.0) -> void:
	if tune_hit_flash_time <= 0.0 or _visual == null:
		return
	_flash_left = Feel.flash_time(effect, tune_hit_flash_time)
	_flash_color = Feel.flash_color(effect)
	_set_flash(true)


func is_flashing() -> bool:
	return _flash_left > 0.0


## Bílý `material_overlay` na všechno pod `Visual`; po záblesku se vrátí vzhled živé / mrtvé.
func _set_flash(on: bool) -> void:
	if on and _flash_overlay == null:
		_flash_overlay = StandardMaterial3D.new()
		_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if on:
		_flash_overlay.albedo_color = _flash_color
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
	if _grapple_k >= 0.0:
		# Rvačka (pravidlo 4): hlava se během odpočtu kousnutí blíží k hráči.
		_pose_tilt = -deg_to_rad(_grapple_lean) * _grapple_k
		_apply_tilt()
		_visual.position.z = -_grapple_approach * _grapple_k
		return
	var k := 0.0
	if _lunge_left > 0.0 and tune_grab_windup > 0.0:
		k = clampf(1.0 - _lunge_left / tune_grab_windup, 0.0, 1.0)
	_pose_tilt = -LUNGE_TILT * k
	if int(_burst["phase"]) == Brain.Burst.TELEGRAPH and state == Brain.State.CHASE:
		_pose_tilt = minf(_pose_tilt, -BURST_TELEGRAPH_TILT)
	_apply_tilt()
	_visual.position.z = -LUNGE_REACH_OUT * k


## Náklon `Visual`: větší z náklonu fyziky (`_pose_tilt`: výpad, zapotácení) a cuku (pravidla 74 a 76),
## zapotácení a cuk od rány (`_recoil`, pravidlo 101), a ucuknutí hlavy.
## Vstávání a mrtvá zombie mají vlastní pózu.
func _apply_tilt() -> void:
	if _visual == null or dead or float(_bt["rise"]) > 0.0 or is_down():
		return
	var envelope := Melee.flinch_envelope(_flinch_t, tune_flinch_time)
	# Zapotácení a cuk míří od rány (pravidlo 101), výpad dopředu.
	var tilt := Body.recoil_tilt(_pose_tilt, _flinch_angle * envelope, _recoil)
	# Projev přechodu stavu (pravidlo 96): x = záklon, y = úklon, z = hlava.
	var cue := Body.cue_pose(_cue, _cue_t)
	_visual.rotation.x = tilt.x + cue.x + _alert_lean.x + _lean.x
	if slow_speed > 0.0:
		_visual.rotation.x += SLOW_LEAN  # pomalá se hrbí (rozeznatelná od běžné)
	# Náklon kapsle bez hlavy ke zdroji při zaražení (3F, pravidlo 28), podlomení nohy po zásahu
	# do nohou (pravidlo 61) a kymácení při kulhání (62).
	var buckle := BUCKLE_TILT if _buckle_t < BUCKLE_TIME else 0.0
	var sway := LIMP_SWAY * (1.0 - limp) * sin(_limp_phase) if limp < 1.0 else 0.0
	_visual.rotation.z = tilt.y + cue.y + _alert_lean.y + buckle + sway + _lean.y
	if _char_visual != null:
		# Hlava ucukne od rány do strany (pravidlo 101) a projev ji natočí (96); jen obraz,
		# `head_yaw` (kužel vidění) se nemění.
		_char_visual.set_head_yaw(head_yaw + _recoil.y * HEAD_RECOIL * envelope + cue.z)


## Náklon podle zrychlení z mozku (pravidlo 64). Promítne se v `_apply_tilt`; kolize ani
## `facing_yaw` se nemění. Skok rychlosti (start toulání, zeď) utne strop a vyhlazení.
func _tick_lean(delta: float) -> void:
	if delta <= 0.0:
		return
	var accel := (Vector3(velocity.x, 0.0, velocity.z) - _lean_prev_velocity) / delta
	var goal := BodyLean.target(accel, facing_yaw, tune_chase_accel, deg_to_rad(tune_lean_max))
	_lean = BodyLean.step(_lean, goal, tune_lean_speed, delta)


## Probíhá cuk po zásahu? (F3 ukazuje „CUK“.)
func is_flinching() -> bool:
	return _flinch_t < tune_flinch_time


## Ví zombie o hráči? Bonus zezadu (pravidlo 18) jen když ne.
func is_unaware() -> bool:
	return Melee.is_unaware_state(state, float(_bt["rise"]) > 0.0, _daze_left > 0.0, is_staggered() or is_down())


## Podrážděná (úroveň 2, zivy_svet 13)? Čte i pád o zeď (zivy_svet 1).
func is_irritated() -> bool:
	return irritation.is_irritated()


## Podrážděné INVESTIGATE k `at` (zivy_svet 13 a 18): bez zaražení, jeden projev STARTLE, důvod `reason`
## (IRRITATED nebo PULLED). Ve WANDER a SEARCH přejde do INVESTIGATE, v INVESTIGATE jen otočí cíl.
func enter_irritated(at: Vector3, reason: int) -> void:
	_end_alert()
	_update_investigate_target(at)
	if state != Brain.State.INVESTIGATE:
		_enter_state(Brain.State.INVESTIGATE, state, null, false, reason)
		return
	last_reason = reason
	_play_cue(Body.Cue.STARTLE)


## Leží nebo vstává po sražení či podražení (kolo 2B, pravidlo 58)?
func is_down() -> bool:
	return float(_bt["down_t"]) >= 0.0


## Pro F3 a měření: fáze sražení (`Melee.DownPhase`), zbývající ležení (s) a odolnost po vstání (s).
func down_phase() -> int:
	if not is_down():
		return Melee.DownPhase.NONE
	return Melee.down_phase(float(_bt["down_t"]), tune_fall_time, _lie_time(), tune_get_up_time)


func down_time_left() -> float:
	return maxf(0.0, tune_fall_time + _lie_time() - float(_bt["down_t"])) if is_down() else 0.0


func down_immunity_left() -> float:
	return float(_bt["down_immunity"])


## Zóna posledního sražení pro F3 (BUG-31): `Melee.Zone.LEGS` podražení, `HEAD` sražení.
func down_zone() -> int:
	return _down_zone


## Zóna posledního zásahu pro F3 (`Melee.Zone`), −1 = už se neukazuje (pravidlo 72).
func shown_hit_zone() -> int:
	return last_hit_zone if _last_zone_left > 0.0 else -1


## Sražení nebo podražení (pravidla 54, 58, 100): konec zapotácení, odhozu a výpadu, začne pád.
func _knock_down(zone: int) -> void:
	_bt = Body.knock_down(_bt, -1.0)
	_ticked_since = _clock
	_down_zone = zone
	_knockback_left = 0.0
	_lunge_left = 0.0
	_pose_tilt = 0.0
	_flinch_t = INF
	_buckle_t = INF
	if _visual != null:
		_visual.position.z = 0.0
	Events.zombie_tripped.emit(self, zone)


## Doba ležení aktuálního sražení: po pádu z překážky `tune_climb_fall_time`, jinak `tune_down_time`.
func _lie_time() -> float:
	return Body.lie_time(_bt, _body_inputs())


## Přelezitelná překážka, ke které zombie míří (do `CLIMB_REACH` od líce, pohyb do `CLIMB_ANGLE`),
## spustí přelézání (pravidlo 22). Směr je v CHASE požadovaná rychlost (setrvačnost klouže podél
## plotu), jinak rychlost. Vrací true, když začalo.
func _try_start_climb() -> bool:
	var want := _desired_velocity if state == Brain.State.CHASE else velocity
	if Vector2(want.x, want.z).length_squared() < 0.01 or not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group("vaultable"):
		var v := node as Vaultable
		if v == null or not v.can_vault(global_position, want, CLIMB_REACH, CLIMB_ANGLE):
			continue
		var c := v.crossing(global_position)
		_bt["climbing"] = true
		_ticked_since = _clock
		_climb_from = global_position
		_climb_to = c["landing"]
		_climb_to.y = global_position.y
		_climb_t = 0.0
		_climb_dur = tune_climb_time
		_climb_hop = CLIMB_HOP
		_climb_chasing = state == Brain.State.CHASE
		# Pravidlo 85: los jednou, na začátku, z generátoru zombie; F3 ho ukáže dopředu.
		_climb_will_fall = Vault.climb_fall_roll(_rng, _climb_chasing, tune_climb_fall_chance)
		_lunge_left = 0.0
		velocity = Vector3.ZERO
		return true
	return false


## Krok přelézání: oblouk přes překážku za `tune_climb_time`, pak v CHASE s pravděpodobností
## `tune_climb_fall_chance` pád na `tune_climb_fall_time` (pravidlo 24) a `Events.zombie_climbed`.
func _tick_climb(delta: float) -> void:
	_climb_t += delta
	var k := _climb_t / maxf(_climb_dur, 0.01)
	global_position = Vault.arc(_climb_from, _climb_to, k, _climb_hop)
	velocity = Vector3.ZERO
	if k < 1.0:
		return
	_bt["climbing"] = false
	if _climb_window != null:
		# Domov 28: prolezla oknem, uvolní ho a honí dál zevnitř (cesta se přepočítá).
		var w := _climb_window
		_climb_window = null
		_release_token(w)
		_path_ready = false
		Events.window_climb_ended.emit(self, w, true)
		return
	# Los padl na začátku (`_try_start_climb`); spadne jen ta, která je na konci pořád v CHASE.
	var fell := _climb_will_fall and state == Brain.State.CHASE
	_climb_will_fall = false
	if fell:
		_fall_from_climb()
	Events.zombie_climbed.emit(self, fell)


## Pád po přelezení: stejné ležení jako sražení (zásahy na hlavu, odolnost po vstání), kratší.
func _fall_from_climb() -> void:
	_bt = Body.knock_down(_bt, tune_climb_fall_time)
	_down_zone = Melee.Zone.LEGS
	_knockback_left = 0.0
	_lunge_left = 0.0
	_pose_tilt = 0.0
	if _visual != null:
		_visual.position.z = 0.0


## Přelézá právě překážku (F3, záznam)?
func is_climbing() -> bool:
	return bool(_bt["climbing"])


# --- Živý svět, tělo (0.0.11): vstupy a projevy pro `zombie_live_body.gd` ------------------------

## Seed RNG zombie (bot ho nastaví ze seedu běhu); hody pádu z něj odvozuje `FallLogic.roll`.
func rng_seed() -> int:
	return _rng.seed


## Vodorovná rychlost, kterou chce mozek (m/s): v CHASE požadovaná (setrvačnost), jinak `fallback`.
func wanted_speed(fallback: float) -> float:
	return Vector2(_desired_velocity.x, _desired_velocity.z).length() if state == Brain.State.CHASE else fallback


## Volné tělo: nestojí v hit-stopu, nepotácí se, neleží, nevstává a nepřelézá.
func body_free() -> bool:
	return Body.state_of(_bt) == Body.State.FREE and float(_bt["freeze"]) <= 0.0


## Pád o zeď nebo po zakopnutí (pravidla 6 a 20): sražení jako `_fall_from_climb`, leží `lie` s.
func live_fall(lie: float) -> void:
	_bt = Body.knock_down(_bt, lie)
	_ticked_since = _clock
	_down_zone = Melee.Zone.LEGS
	_knockback_left = 0.0
	_lunge_left = 0.0
	_pose_tilt = 0.0
	if _visual != null:
		_visual.position.z = 0.0


## Zakopnutí o ležící (pravidlo 20): zapotácení na `t` s, bez odhozu a výpadu.
func live_stagger(t: float) -> void:
	_bt["stagger"] = maxf(float(_bt["stagger"]), t)
	_pose_tilt = STAGGER_TILT
	_knockback_left = 0.0
	_lunge_left = 0.0


## Odstrčení (pravidlo 21): jen projev SWAY, boční posun dělá `zombie_live_body.gd`.
func live_sway() -> void:
	_play_cue(Body.Cue.SWAY)


# --- Úzké místo a lezení oknem (Domov 27–29) -----------------------------------

## Token úzkého místa otvoru `node` (z jeho barikády), nebo null.
func _choke_token(node: Node3D) -> ChokeToken:
	var b: Object = node.get("barricade") if is_instance_valid(node) else null
	return b.get("choke") as ChokeToken if b != null else null


func _release_token(node: Node3D) -> void:
	var token := _choke_token(node)
	if token != null:
		token.release(self)


## Pustí všechny tokeny (smrt, deaktivace, reset). Lezení oknem skončí bez přesunu.
func _drop_chokes() -> void:
	_release_token(_choke_node)
	_choke_node = null
	choke_waiting = false
	if _climb_window != null:
		_release_token(_climb_window)
		_climb_window = null
		_bt["climbing"] = false


## Domov 27: brána povolených dveří. Zombie v otvoru nebo těsně před ním s cestou skrz potřebuje token;
## má-li ho, drží ho, dokud otvor neopustí; nemá-li, čeká (vrací true). Viz `ChokeToken.needs` a `gate`.
func _choke_gate() -> bool:
	var keep: Node3D = null
	var wait := false
	if get_tree().has_group("walk_choke"):
		var pts := _choke_points()
		for node in get_tree().get_nodes_in_group("walk_choke"):
			var o := node as Node3D
			if o == null:
				continue
			var info: Dictionary = o.call("choke_info")
			var c: Vector3 = info["pos"]
			var n: Vector3 = info["normal"]
			var hw := float(info["half_width"]) + CHOKE_SIDE
			var dist := absf(Vector2(global_position.x - c.x, global_position.z - c.z).dot(Vector2(n.x, n.z)))
			if dist > CHOKE_APPROACH or _flat_distance(global_position, c) > CHOKE_APPROACH + hw:
				continue
			var zone := ChokeToken.in_zone(global_position, c, n, hw, CHOKE_DEPTH)
			var need := ChokeToken.needs(zone, dist, CHOKE_APPROACH, ChokeToken.crosses(pts, c, n, hw), _grab_hold)
			var token := _choke_token(o)
			var got := need and token != null and token.take(self)
			match ChokeToken.gate(need, got, zone):
				ChokeToken.Gate.HOLD:
					keep = o
				ChokeToken.Gate.WAIT:
					wait = true
	if _choke_node != keep:
		_release_token(_choke_node)
		_choke_node = keep
	choke_waiting = wait
	return wait


## Lomená čára pohybu pro bránu: poloha a nejbližší body cesty (bez cesty cíl).
func _choke_points() -> Array:
	var pts: Array = [global_position]
	if _path_ready and not _path.is_empty():
		for k in range(_path_i, mini(_path_i + 3, _path.size())):
			pts.append(_path[k])
	elif _has_target:
		pts.append(_target_pos)
	return pts


## Domov 29: chycení v úzkém místě. Rvačka vtáhne hráče i zombii o `tune_grab_pull` na stranu hráče (kolize
## zdí platí, nejdřív hráč, ať zombie má kam) a token se uvolní.
func _leave_choke(target: Node3D) -> void:
	if not is_instance_valid(_choke_node):
		_choke_node = null
		return
	var node := _choke_node
	var info: Dictionary = node.call("choke_info")
	var c: Vector3 = info["pos"]
	var n: Vector3 = info["normal"]
	var side := signf((target.global_position - c).dot(n))
	if side == 0.0:
		side = -signf((global_position - c).dot(n))
	var b: Object = node.get("barricade")
	var pull := float((b.call("tune") as Dictionary)["grab_pull"]) if b != null else 0.6
	var shift := n * side * pull
	var body := target as CharacterBody3D
	if body != null:
		body.move_and_collide(shift)
	move_and_collide(shift)
	_release_token(node)
	_choke_node = null


## Jde rozbitým oknem `node` lézt (Domov 28): bez skla a prken a spodní hrana na dosah zombie.
func _can_climb_window(node: Node3D) -> bool:
	if node == null or not node.is_in_group("climbable_window"):
		return false
	var info: Dictionary = node.call("bang_info")
	return DoorLogic.window_reachable(float(info["sill"]), global_position.y)


## Domov 28: konec cesty u rozbitého okna a cíl za ním. Blízko okna leze, drží-li jeho token, jinak čeká za
## lezoucí; dál od okna k němu jde. Vrací true, když okno platí (nebouchá ani nemíří jinam).
func _try_window_climb(end: Vector3, goal: Vector3) -> bool:
	if not get_tree().has_group("climbable_window"):
		return false
	for node in get_tree().get_nodes_in_group("climbable_window"):
		var w := node as Node3D
		if not _can_climb_window(w):
			continue
		var info: Dictionary = w.call("bang_info")
		if DoorLogic.bang_barrier(end, goal, [info], BANG_REACH) != 0:
			continue
		if _flat_distance(global_position, info["pos"]) > WINDOW_CLIMB_START:
			return true
		var token := _choke_token(w)
		if token != null and not token.take(self):
			return true
		_start_window_climb(w, info)
		return true
	return false


func _start_window_climb(w: Node3D, info: Dictionary) -> void:
	var pos: Vector3 = info["pos"]
	var n: Vector3 = info["normal"]
	var side := signf((global_position - pos).dot(n))
	if side == 0.0:
		side = 1.0
	var b: Object = w.get("barricade")
	_bt["climbing"] = true
	_ticked_since = _clock
	_climb_window = w
	_climb_from = global_position
	_climb_to = _window_landing(pos - n * side * WINDOW_LAND)
	_climb_t = 0.0
	_climb_dur = float((b.call("tune") as Dictionary)["window_climb_time"]) if b != null else 1.2
	_climb_hop = maxf(CLIMB_HOP, float(info["sill"]) - global_position.y + 0.25)
	_climb_chasing = state == Brain.State.CHASE
	_climb_will_fall = false
	_lunge_left = 0.0
	velocity = Vector3.ZERO
	facing_yaw = _yaw_to(pos)
	rotation.y = facing_yaw


## Místo přistání za oknem: podlaha pod bodem `p` (paprsek do světa, hráči se nepočítají).
func _window_landing(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 3.0, 1)
	var ex: Array[RID] = [get_rid()]
	for node in Actors.players(get_tree()):
		var co := node as CollisionObject3D
		if co != null:
			ex.append(co.get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(p.x, (hit["position"] as Vector3).y if not hit.is_empty() else global_position.y, p.z)


## Domov 28: zásah lezení přeruší, zombie je zase venku (příští lezení trvá celé `tune_window_climb_time`).
func _abort_window_climb() -> void:
	var w := _climb_window
	_climb_window = null
	_bt["climbing"] = false
	global_position = _climb_from
	velocity = Vector3.ZERO
	_path_ready = false
	_release_token(w)
	Events.window_climb_ended.emit(self, w, false)


## Leze právě oknem (F3, boti)?
func climbing_window() -> Node3D:
	return _climb_window


## Spadne po tomhle přelezení (los dopředu, pravidlo 85; F3)? Na konci platí jen dál v CHASE.
func climb_will_fall() -> bool:
	return bool(_bt["climbing"]) and _climb_will_fall


## Odpočet ukazatele zóny a podlomení (sražení a odolnost po vstání odpočítává `Body.body_step`).
## `got_up` = zombie v tomto kroku dovstala: póza se vrátí do stoje.
func _tick_down(delta: float, got_up: bool) -> void:
	_last_zone_left = maxf(_last_zone_left - delta, 0.0)
	_buckle_t += delta
	if got_up and _visual != null:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO


## Vstupy kroku těla z `tune_*` zombie.
func _body_inputs() -> Dictionary:
	return {"stagger_immunity": tune_stagger_immunity, "fall_time": tune_fall_time, "down_time": tune_down_time,
		"get_up_time": tune_get_up_time, "down_immunity": tune_down_immunity}


## Póza sražené zombie: `Visual` položený dopředu jako u smrti, bez zešednutí (pravidlo 58).
func _apply_down_pose() -> void:
	if _visual == null:
		return
	var lying := Melee.down_pose(float(_bt["down_t"]), tune_fall_time, _lie_time(), tune_get_up_time)
	_visual.rotation = Vector3(-PI * 0.5 * lying, 0.0, 0.0)
	_visual.position = Vector3(0.0, 0.35 * lying, 0.0)


## Kymácení kulhající zombie v rytmu kroku (pravidlo 62): fáze roste s ušlou vzdáleností.
func _tick_limp_sway(delta: float) -> void:
	if limp >= 1.0:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_limp_phase = fposmod(_limp_phase + delta * PI * speed / LIMP_STEP_LENGTH, TAU)


func is_staggered() -> bool:
	return float(_bt["stagger"]) > 0.0


## Pro F3: zbývající zapotácení a odolnost (s).
func stagger_time_left() -> float:
	return float(_bt["stagger"])


func immunity_time_left() -> float:
	return float(_bt["immunity"])


## Konec zapotácení (odpočet dělá `Body.body_step`): konec odhozu a náklonu zapotácení.
func _on_stagger_ended() -> void:
	_knockback_left = 0.0
	_pose_tilt = 0.0
	_apply_tilt()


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
	_enter_state(Brain.State.CHASE, state, _hit_by, true, Brain.Reason.HIT)


## Smrt (pravidlo 22): lehne si, zešedne, bez kolize, smyslů a skupiny `zombie`. Leží do resetu.
func _die(attacker: Node3D) -> void:
	_drop_chokes()
	dead = true
	health = 0.0
	_bt["stagger"] = 0.0
	_bt["immunity"] = 0.0
	_knockback_left = 0.0
	_lunge_left = 0.0
	_bt["rise"] = 0.0
	_pose_tilt = 0.0
	_flinch_t = INF
	_bt["down_t"] = -1.0
	_body_state = Body.state_of(_bt)
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("zombie")
	remove_from_group("viewable")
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
