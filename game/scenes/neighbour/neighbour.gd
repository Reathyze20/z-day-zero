class_name Neighbour
extends StaticBody3D
## Soused (milník 0.0.3c Proměna a útěk, docs/design/promena_a_utek.md). Neutrální světle
## modrá kapsle na `t_soused`. Když ho hráč vidí z `tune_trigger_radius` (nebo po pojistce),
## přiběhne kousač (uzel `Biter`, instance zombie ve skriptovaném režimu), kousne ho a žere.
## Soused se za ~15 s promění: šok a pád, krmení, křeče, ztuhnutí. V okamžiku proměny zmizí,
## na jeho místě se aktivuje zombie z arény (uzel `Zombie`) a nevyrušený kousač odejde.
## Rozhodování je v NeighbourBrain (čisté funkce), tady je jen scéna: paprsek, kousač, vzhled.
## Hráče bere jen přes skupinu `player` (co-op).

const Brain := preload("res://scripts/neighbour/neighbour_brain.gd")
const ZombieScript := preload("res://scenes/zombie/zombie.gd")

## Fyzikální vrstva zdí (bit 2), stejná jako u zombie: „bez zdi“ = paprsek ji netrefí.
const WALL_MASK: int = 2
## Výška očí pro paprsek mezi hráčem a sousedem (sloupy a auta jsou vyšší).
const SENSE_HEIGHT: float = 1.0
## Rezerva od okraje obrazu pro „soused je v záběru“ (podíl šířky i výšky viewportu, BUG-7).
## 0,08 je při výchozí kameře zhruba 1 m na zemi, takže je vidět celá kapsle.
const VIEW_MARGIN: float = 0.08
## Bod souseda, který musí být v záběru (střed kapsle, m nad zemí).
const VIEW_POINT_HEIGHT: float = 0.9
## Kousač kousne, když je od souseda nejvýš takhle daleko (m).
const BITE_REACH: float = 1.0
## Odcházející kousač zmizí, když je od místa příchodu nejvýš takhle daleko (m).
const LEAVE_REACH: float = 0.5
## Jak rychle se zdravý soused otáčí k hráči (rad/s, schválně pomalu).
const FACE_TURN_SPEED: float = 2.0
## Délka záblesku při kousnutí a při proměně (s).
const FLASH_TIME: float = 0.15
## Prohnutí kapsle při šoku (rad, dozadu) a jaký podíl šoku trvá, než začne padat.
const BITE_LEAN: float = 0.3
const STIFFEN_SHARE: float = 0.3
## Trhnutí ležícího souseda v rytmu krmení (m nahoru, když se kousač sklání).
const FEED_TWITCH: float = 0.04
## Pulzování barvy ve ztuhnutí (Hz).
const PULSE_RATE: float = 1.5
## Poloměr kapsle: o tolik se ležící kapsle zvedne, aby nebyla v zemi.
const LYING_LIFT: float = 0.35
const FLASH_BITE := Color(0.95, 0.08, 0.06)
const FLASH_TURN := Color(1.0, 1.0, 1.0)

## Zombie, která se v okamžiku proměny aktivuje na místě souseda.
@export var zombie_path: NodePath
## Kousač: druhá instance zombie (uzel `Biter`), na startu neaktivní.
@export var biter_path: NodePath
## Kde se objeví a kam zmizí kousač (`biter_spawn` v docs/levels/zombie_arena.json).
@export var biter_spawn: Vector3 = Vector3(-14.0, 0.0, -14.0)

## Kousač po proměně souseda neodchází, stane se běžnou zombie (první proměna ve městě, pravidlo 35).
@export var biter_stays: bool = false
## false = soused se sám nespouští (rozhoduje vnější uzel přes `trigger_condition_met` a `trigger_now`).
@export var auto_trigger: bool = true
## Volitelně: odkud kousač přiběhne (jinak `biter_spawn`); volá se při spuštění, vrací bod ve světě.
var biter_spawn_picker: Callable = Callable()

@export_range(8.0, 25.0, 0.5) var tune_trigger_radius: float = 15.0
@export_range(20.0, 180.0, 1.0) var tune_start_delay: float = 60.0
@export_range(2.0, 8.0, 0.1) var tune_biter_speed: float = 6.0
@export_range(1.0, 3.0, 0.1) var tune_shock_time: float = Brain.SHOCK_TIME_DEFAULT
@export_range(3.0, 12.0, 0.5) var tune_feed_time: float = Brain.FEED_TIME_DEFAULT
@export_range(1.0, 8.0, 0.1) var tune_convulsion_time: float = Brain.CONVULSION_TIME_DEFAULT
@export_range(2.0, 6.0, 0.1) var tune_collapse_time: float = Brain.COLLAPSE_TIME_DEFAULT
@export_range(0.3, 3.0, 0.1) var tune_rise_time: float = Brain.RISE_TIME_DEFAULT
@export_range(4.0, 16.0, 0.5) var tune_convulsion_rate: float = 10.0
@export_range(0.05, 0.6, 0.01) var tune_convulsion_amplitude: float = 0.25
@export_range(0.0, 15.0, 0.5) var tune_face_player_radius: float = 8.0
@export_range(0.0, 20.0, 0.5) var tune_turn_aware_radius: float = 12.0
@export_range(15.0, 120.0, 1.0) var tune_unnoticed_timeout: float = 45.0
@export_range(8.0, 30.0, 0.5) var tune_watch_radius: float = 18.0
## Jen statistika: hráč blíž než tolik během krmení bez vyrušení = „proplížil se“.
@export_range(2.0, 8.0, 0.5) var tune_sneak_past_distance: float = 5.0
## Rychlý reset do boje (Shift+F4): jak daleko od startu hráče stojí proměněná zombie (m).
@export_range(3.0, 15.0, 0.5) var tune_quick_reset_distance: float = 7.0

var state: Brain.State = Brain.State.HEALTHY
## Zbytek aktuální fáze proměny (s).
var state_time_left: float = 0.0
## Kolik s uplynulo od proměny (zombie vstává a pak honí / bloudí).
var since_turned: float = 0.0
## Od startu pokusu (s), pro pojistku `tune_start_delay`.
var elapsed: float = 0.0
var zombie: ZombieScript
var biter: ZombieScript

var _home: Vector3
var _biter_leaving: bool = false
var _triggered: bool = false
var _bite_pending: bool = false
var _bite_biter: Node3D
var _flash_left: float = 0.0
var _flash_color: Color = FLASH_BITE
var _phase_time: float = 0.0
var _material: StandardMaterial3D

@onready var _visual: Node3D = $Visual
@onready var _body: MeshInstance3D = $Visual/Body
@onready var _shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("neighbour")
	add_to_group("viewable")
	add_to_group("tunable")
	_home = global_position
	_material = StandardMaterial3D.new()
	_body.material_override = _material
	zombie = get_node_or_null(zombie_path) as ZombieScript
	if zombie != null:
		zombie.risen.connect(_on_zombie_risen)
	biter = get_node_or_null(biter_path) as ZombieScript
	if biter != null:
		biter.scripted_arrived.connect(_on_biter_arrived)
	_reset_self()


func _physics_process(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	_phase_time += delta
	match state:
		Brain.State.HEALTHY:
			elapsed += delta
			_face_player(delta)
			if auto_trigger and not _triggered and _should_trigger(tune_start_delay):
				_spawn_biter()
		Brain.State.BITTEN, Brain.State.DOWN, Brain.State.CONVULSING, Brain.State.COLLAPSED:
			state_time_left -= delta
		Brain.State.TURNED:
			since_turned += delta
	var result := Brain.next_state(state, {"bitten": _bite_pending, "state_time_left": state_time_left})
	_bite_pending = false
	if result["changed"]:
		_enter_state(result["state"])
	_update_visual()


## Reset pokusu (F4): soused zdravý na svém místě, kousač i zombie spí.
func reset() -> void:
	if biter != null:
		biter.deactivate()
	_biter_leaving = false
	if zombie != null:
		zombie.deactivate()
	_reset_self()


## Scénář F6: kousač vyběhne hned, bez čekání na hráče v dohledu.
func trigger_now() -> void:
	if state == Brain.State.HEALTHY and not _triggered:
		_spawn_biter()


## Scénář F6: soused skočí rovnou do fáze `target` (bez kousače) a z ní zbývá `time_left` s.
## Projde všemi fázemi po cestě, takže `Events` a měření pokusu dostanou stejné události.
func skip_to(target: Brain.State, time_left: float) -> void:
	if state != Brain.State.HEALTHY:
		return
	_triggered = true
	for s in Brain.path_to(target):
		_enter_state(s)
	if target != Brain.State.TURNED:
		state_time_left = time_left
	_update_visual()


## Rychlý reset do boje (Shift+F4, jen debug build): jako `reset`, ale soused je rovnou
## proměněný. Kapsle zmizí, zombie stojí `tune_quick_reset_distance` m od `player_pos` směrem
## k domu souseda, čelem k hráči, s plným zdravím, bez vstávání, a hned ho honí (CHASE se
## sprintem jako po proměně blízko hráče). `neighbour_turned` se nevysílá: pokus nemá kousnutí
## ani proměnu, kterou by šlo měřit. Hráči už musí stát na startu (volá se po `reset_to`).
func quick_reset(player_pos: Vector3) -> void:
	reset()
	if zombie == null:
		return
	var at := Brain.quick_spawn_point(player_pos, _home, tune_quick_reset_distance)
	var to := player_pos - at
	# Ve stavu HEALTHY: `risen` z okamžitého vstání `_on_zombie_risen` ignoruje.
	zombie.activate(at, atan2(-to.x, -to.z), 0.0)
	var old := state
	state = Brain.State.TURNED
	since_turned = 0.0
	_flash_left = 0.0
	_visual.visible = false
	_shape.set_deferred("disabled", true)
	Events.neighbour_state_changed.emit(self, old, state)
	zombie.start_chase(nearest_player())


## Nejbližší hráč ze skupiny `player` (co-op), nebo null.
func nearest_player() -> Node3D:
	return Actors.nearest_player(get_tree(), _home)


func flat_distance_to(target: Node3D) -> float:
	return Vector2(target.global_position.x - _home.x, target.global_position.z - _home.z).length()


## Je mezi sousedem a cílem zeď? Jeden paprsek ve výšce očí ve vrstvě zdí (jako zombie).
func view_blocked(target: Node3D) -> bool:
	var from := _home + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var to := target.global_position + Vector3(0.0, SENSE_HEIGHT, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, WALL_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Je soused v záběru aktivní kamery s rezervou `VIEW_MARGIN` od okraje (pravidlo 6, BUG-7)?
## Bez kamery false: kousnutí pak spustí jen pojistka. Co-op na jedné obrazovce sdílí kameru.
func in_camera_view() -> bool:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera == null:
		return false
	var point := _home + Vector3(0.0, VIEW_POINT_HEIGHT, 0.0)
	return Brain.in_view(camera.unproject_position(point), camera.is_position_behind(point),
		viewport.get_visible_rect().size, VIEW_MARGIN)


## Zbytek aktuální fáze proměny (s, F3); před kousnutím a po proměně 0.
func phase_time_left() -> float:
	match state:
		Brain.State.BITTEN, Brain.State.DOWN, Brain.State.CONVULSING, Brain.State.COLLAPSED:
			return maxf(state_time_left, 0.0)
	return 0.0


## Odpočet pro F3: uplynulo od kousnutí, celková doba a zbývá do proměny (s).
func countdown() -> Dictionary:
	return {
		"since_bite": Brain.time_since_bite(state, state_time_left, tune_shock_time,
			tune_feed_time, tune_convulsion_time, tune_collapse_time, since_turned),
		"total": Brain.total_time(tune_shock_time, tune_feed_time, tune_convulsion_time,
			tune_collapse_time, tune_rise_time),
		"to_turn": Brain.time_to_turn(state, state_time_left, tune_feed_time, tune_convulsion_time,
			tune_collapse_time),
	}


# --- Spouštěč a kousač ------------------------------------------------------

## Spouštěč 0.0.3c bez časové pojistky (hráč v `tune_trigger_radius` bez zdi a soused v záběru).
func trigger_condition_met() -> bool:
	return _should_trigger(INF)


func _should_trigger(delay: float) -> bool:
	var players := Actors.players(get_tree())
	if players.is_empty():
		return Brain.should_trigger_bite(INF, true, false, elapsed, tune_trigger_radius, delay)
	var in_view := in_camera_view()
	for node in players:
		var p := node as Node3D
		if p == null:
			continue
		var d := flat_distance_to(p)
		# Paprsek jen pro hráče v poloměru a se sousedem v záběru (jinak by nic nezměnil).
		var wall := d > tune_trigger_radius or not in_view or view_blocked(p)
		if Brain.should_trigger_bite(d, wall, in_view, elapsed, tune_trigger_radius, delay):
			return true
	return false


## Pravidlo 4: kousač se objeví na `biter_spawn` a skriptovaně běží k sousedovi.
func _spawn_biter() -> void:
	_triggered = true
	if biter == null:
		return
	if biter_spawn_picker.is_valid():
		biter_spawn = biter_spawn_picker.call()
	# Skriptovaný kousač nemá kolizi ani gravitaci (BUG-14): běží ve výšce podlahy u souseda.
	var at := Vector3(biter_spawn.x, _home.y, biter_spawn.z)
	var to := _home - at
	biter.appear_scripted(at, atan2(-to.x, -to.z))
	_biter_leaving = false
	biter.run_scripted(_home, tune_biter_speed, BITE_REACH)


## Kousač doběhl: k sousedovi = kousnutí a krmení (pravidlo 5), na místo příchodu = zmizí (14).
func _on_biter_arrived(b: Node3D) -> void:
	if _biter_leaving:
		_biter_leaving = false
		biter.deactivate()
		Events.biter_left.emit(b)
	elif state == Brain.State.HEALTHY:
		_bite_pending = true
		_bite_biter = b
		biter.start_feeding(_home)


# --- Stavy ---------------------------------------------------------------------

func _enter_state(next: Brain.State) -> void:
	var old := state
	state = next
	_phase_time = 0.0
	# Fáze na sebe navazují i s přesahem posledního snímku, aby součet seděl přesně.
	match next:
		Brain.State.BITTEN:
			state_time_left = tune_shock_time
			_flash(FLASH_BITE)
			# Padá dozadu, pryč od kousače (natočí se k němu).
			if _bite_biter != null:
				var to := _bite_biter.global_position - _home
				if Vector2(to.x, to.z).length() > 0.01:
					_visual.rotation.y = atan2(-to.x, -to.z) - rotation.y
		Brain.State.DOWN:
			state_time_left += tune_feed_time
		Brain.State.CONVULSING:
			state_time_left += tune_convulsion_time
		Brain.State.COLLAPSED:
			state_time_left += tune_collapse_time
		Brain.State.TURNED:
			state_time_left = 0.0
			since_turned = 0.0
			_flash(FLASH_TURN)
			_shape.set_deferred("disabled", true)
			if zombie != null:
				# Soused leží na zádech hlavou od kousače, zombie vstává z polohy na břiše: otočit o PI,
				# ať hlava zůstane na stejném místě.
				var yaw := rotation.y + _visual.rotation.y + PI
				zombie.activate(_home + Vector3(0.0, 0.1, 0.0), yaw, tune_rise_time)
			# Nevyrušený kousač odejde tam, kde se objevil, a zmizí (pravidlo 14).
			if biter != null and biter.is_feeding() and biter_stays:
				biter.start_investigate(_home, false)
			elif biter != null and biter.is_feeding():
				_biter_leaving = true
				biter.run_scripted(Vector3(biter_spawn.x, _home.y, biter_spawn.z), tune_biter_speed,
					LEAVE_REACH)
	Events.neighbour_state_changed.emit(self, old, next)
	if next == Brain.State.BITTEN:
		Events.neighbour_bitten.emit(self, _bite_biter)
		if _bite_biter != null:
			Events.biter_feeding_started.emit(_bite_biter, self)
	elif next == Brain.State.TURNED:
		Events.neighbour_turned.emit(self, zombie)


## Zombie dovstávala (pravidlo 9): hráč do `tune_turn_aware_radius` bez zdi = CHASE se sprintem,
## za zdí = INVESTIGATE na jeho pozici, jinak zůstává ve WANDER.
func _on_zombie_risen(_z: Node3D) -> void:
	if state != Brain.State.TURNED:
		return
	var target := nearest_player()
	if target == null:
		return
	var dist := flat_distance_to(target)
	var wall := dist <= tune_turn_aware_radius and view_blocked(target)
	match Brain.rise_reaction(dist, wall, tune_turn_aware_radius):
		Brain.RiseReaction.CHASE:
			zombie.start_chase(target)
		Brain.RiseReaction.INVESTIGATE:
			zombie.start_investigate(target.global_position)


func _reset_self() -> void:
	var old := state
	state = Brain.State.HEALTHY
	state_time_left = 0.0
	since_turned = 0.0
	elapsed = 0.0
	_phase_time = 0.0
	_triggered = false
	_bite_pending = false
	_bite_biter = null
	_flash_left = 0.0
	global_position = _home
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	_visual.scale = Vector3.ONE
	_shape.set_deferred("disabled", false)
	_update_visual()
	if old != state:
		Events.neighbour_state_changed.emit(self, old, state)


# --- Vzhled (greybox: kapsle, barva, třesení, podřep, překlopení, záblesky) ------

func _flash(color: Color) -> void:
	_flash_color = color
	_flash_left = FLASH_TIME


func _face_player(delta: float) -> void:
	var p := nearest_player()
	if p == null or flat_distance_to(p) > tune_face_player_radius:
		return
	var to := p.global_position - _home
	var wanted := atan2(-to.x, -to.z) - rotation.y
	var diff := angle_difference(_visual.rotation.y, wanted)
	var step := FACE_TURN_SPEED * delta
	_visual.rotation.y += clampf(diff, -step, step)


func _update_visual() -> void:
	var colors := Brain.STATE_COLORS
	var color: Color = colors[state]
	var offset := Vector2.ZERO
	var lift := LYING_LIFT
	var fall := PI * 0.5
	match state:
		Brain.State.HEALTHY:
			fall = 0.0
			lift = 0.0
		Brain.State.BITTEN:
			# Šok a pád: ztuhne a prohne se, pak spadne vodorovně na záda („nebožtík“).
			var k := clampf(_phase_time / maxf(tune_shock_time, 0.01), 0.0, 1.0)
			if k < STIFFEN_SHARE:
				fall = BITE_LEAN
			else:
				var f := (k - STIFFEN_SHARE) / (1.0 - STIFFEN_SHARE)
				fall = lerpf(BITE_LEAN, PI * 0.5, f * f)
			lift = LYING_LIFT * sin(fall)
		Brain.State.DOWN:
			# Krmení: leží skoro nehybně, jen trhne, když se kousač skloní.
			var since := countdown()["since_bite"] as float
			var bob := Brain.feed_bob(since, Brain.FEED_BOB_AMPLITUDE, Brain.FEED_BOB_RATE)
			var dip := clampf(-bob / Brain.FEED_BOB_AMPLITUDE, 0.0, 1.0)
			lift += FEED_TWITCH * dip * dip * dip
		Brain.State.CONVULSING:
			# Křeče: leží a prudce se třese, barva přechází do zelenošedé.
			offset = Brain.convulsion_offset(_phase_time, tune_convulsion_amplitude, tune_convulsion_rate)
			var k := clampf(_phase_time / maxf(tune_convulsion_time, 0.01), 0.0, 1.0)
			color = (colors[Brain.State.DOWN] as Color).lerp(colors[Brain.State.CONVULSING], k)
		Brain.State.COLLAPSED:
			# Ztuhnutí: třesení zmizí, barva tmavě pulzuje.
			var pulse := 0.5 + 0.5 * sin(TAU * PULSE_RATE * _phase_time)
			color = (colors[Brain.State.CONVULSING] as Color).lerp(colors[Brain.State.COLLAPSED], pulse)
		Brain.State.TURNED:
			if _flash_left <= 0.0:
				_visual.visible = false
	_visual.rotation.x = fall
	_visual.scale = Vector3.ONE
	_visual.position = Vector3(offset.x, lift, offset.y)
	if _flash_left > 0.0:
		color = _flash_color
	_material.albedo_color = color
