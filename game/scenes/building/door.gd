class_name Door
extends Node3D
## Dveře (Tělo a útěk 32–40, Interiéry 15–23). Greybox křídlo na pantu. Otvor leží v lokální ose X
## (střed v počátku, na podlaze), normála otvoru je lokální +Z. Stav drží uzel, pravidla a časy
## jsou v `door_logic.gd`, ladění na sdíleném uzlu `Door` (`door_rules.gd`).
##
## Hráč (přes `Melee`) volá `press`, každý snímek `set_held` a při pohybu nebo útoku `interrupt`.
## Zombie dveře nikdy neotevírá (pravidlo 25), jen do nich bouchá (`bang`).

const DoorLogic := preload("res://scripts/building/door_logic.gd")
const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const OpeningBarricade := preload("res://scenes/building/opening_barricade.gd")

## Vrstvy zavřeného křídla (Interiéry 7.3.7): svět + zdi pro zrak; vstupní dveře i akustická zeď.
const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const ACOUSTIC_LAYER: int = 8
const LEAF_COLOR: Color = Color(0.42, 0.30, 0.20)
const PRIED_COLOR: Color = Color(0.55, 0.40, 0.28)
const BROKEN_COLOR: Color = Color(0.25, 0.18, 0.12)
## Doznívání otřesu po úderu zombie (s) a jeho výchylka (rad).
const SHAKE_TIME: float = 0.25
const SHAKE_ANGLE: float = 0.06
## Čitelnost (Domov 33): ve stupni „povoluje“ stojí zavřené křídlo pootevřené o tolik stupňů od bouchajících
## a ve škvíře u zámku je vidět světlo. Barvy křídla podle stupně (greybox).
const GIVING_AJAR_DEG: float = 10.0
const CRACKS_TINT: Color = Color(0.7, 0.5, 0.25)
const GIVING_TINT: Color = Color(0.75, 0.22, 0.12)
const GAP_COLOR: Color = Color(1.0, 0.9, 0.6)

@export var width: float = 1.0
@export var height: float = 2.1
@export var thickness: float = 0.08
## Vstupní dveře (navíc akustická vrstva, Interiéry 7.3.7).
@export var is_entry: bool = false
@export var building_id: String = ""
@export var door_id: String = ""
## Počáteční stav (`DoorLogic.State`); po `_ready` mění jen akce a `restore`.
@export var state: int = DoorLogic.State.CLOSED

var pried: bool = false
var pry_progress: float = 0.0
## Navigační uzly otvoru (pás sítě, odkaz), zapnuté jen u otevřených dveří (pravidlo 36).
var nav_nodes: Array[Node] = []
## Barikáda otvoru (0.0.7 Domov): výdrž, prkna, blokující nábytek, povolení.
var barricade: OpeningBarricade

var _hinge: Node3D
var _leaf: StaticBody3D
var _leaf_mat: StandardMaterial3D
var _act: Dictionary = {}
var _actor: Node3D = null
var _held: bool = false
var _angle: float = 0.0
var _swing_sign: float = 1.0
var _shake_left: float = 0.0
var _rattle_left: float = 0.0
## Stupeň čitelnosti barikády (`BarricadeLogic.Stage`) a strana, od které se bouchalo (+1 = zombie na +Z).
var _stage: int = BarricadeLogic.Stage.HOLDS
var _give_sign: float = 1.0
var _gap: MeshInstance3D


func _ready() -> void:
	add_to_group("door")
	add_to_group("bang_barrier")
	_build()
	barricade = OpeningBarricade.new()
	barricade.name = "Barricade"
	barricade.opening_id = door_id
	add_child(barricade)
	_angle = _open_angle() if _is_open_leaf() else 0.0
	_apply_state()


func _build() -> void:
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(-width * 0.5, 0.0, 0.0)
	add_child(_hinge)
	_leaf = StaticBody3D.new()
	_leaf.name = "Leaf"
	_leaf.position = Vector3(width * 0.5, height * 0.5, 0.0)
	var size := Vector3(width - 0.04, height - 0.02, thickness)
	var mesh := BoxMesh.new()
	mesh.size = size
	_leaf_mat = StandardMaterial3D.new()
	_leaf_mat.albedo_color = LEAF_COLOR
	_leaf_mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _leaf_mat
	_leaf.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	_leaf.add_child(shape)
	_hinge.add_child(_leaf)
	# Světlá škvíra u zámku (Domov 33), vidět jen ve stupni „povoluje“ u zavřených dveří.
	_gap = MeshInstance3D.new()
	_gap.name = "Gap"
	var gap_mesh := BoxMesh.new()
	gap_mesh.size = Vector3(0.03, height - 0.12, thickness * 0.6)
	_gap.mesh = gap_mesh
	var gap_mat := StandardMaterial3D.new()
	gap_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gap_mat.albedo_color = GAP_COLOR
	_gap.material_override = gap_mat
	_gap.position = Vector3(width * 0.5 - 0.03, height * 0.5, 0.0)
	_gap.visible = false
	add_child(_gap)


## Ladění ze sdíleného uzlu `Door`, jinak výchozí hodnoty specifikace.
func tune() -> Dictionary:
	var rules := get_tree().get_first_node_in_group("door_rules") if is_inside_tree() else null
	if rules != null and rules.has_method("tune"):
		return rules.call("tune")
	return DoorLogic.default_tune()


## Zavřené nebo zamčené křídlo (otevřené a povolené BROKEN ne).
func is_closed() -> bool:
	return state == DoorLogic.State.CLOSED or state == DoorLogic.State.LOCKED


func is_locked() -> bool:
	return state == DoorLogic.State.LOCKED


## Zavřené dveře ve stupni „povoluje“ (Domov 33): pootevřené, zaseklé, nejdou otevřít ani zamknout.
func is_jammed() -> bool:
	return is_closed() and _stage == BarricadeLogic.Stage.GIVING


## Konce otvoru na podlaze ve světě (pro blokování zabouchnutí, pravidlo 35).
func opening_ends() -> Array[Vector3]:
	return [to_global(Vector3(-width * 0.5, 0.0, 0.0)), to_global(Vector3(width * 0.5, 0.0, 0.0))]


## Vodorovná normála otvoru ve světě.
func normal() -> Vector3:
	var n := global_transform.basis.z
	n.y = 0.0
	return n.normalized()


## Popis pro bouchání (`DoorLogic.bang_barrier`): střed otvoru, normála, spodní hrana (podlaha).
func bang_info() -> Dictionary:
	return {"pos": global_position, "normal": normal(), "sill": global_position.y, "node": self, "window": false}


## Brání dveře teď v průchodu (bouchání má smysl)? Zavřené křídlo, prkna nebo nábytek (pravidlo 2).
func blocks() -> bool:
	return barricade.blocks() if barricade != null else is_closed()


## Úzké místo (Domov 27): povolené dveře, kterými jde projít. Zombie v nich drží token barikády.
func is_choke() -> bool:
	return state == DoorLogic.State.BROKEN and not blocks()


## Popis úzkého místa pro zombie: střed otvoru na podlaze, normála, půlka šířky.
func choke_info() -> Dictionary:
	return {"pos": global_position, "normal": normal(), "half_width": width * 0.5}


## Zatlučené dveře nejdou otevřít z žádné strany (pravidlo 11).
func is_boarded() -> bool:
	return barricade != null and barricade.boards > 0


## Základ výdrže pro barikádu (pravidlo 2).
func barricade_base_hp(t: Dictionary) -> float:
	return BarricadeLogic.door_base_hp(state, pried, t)


## Rozměry otvoru v lokálních souřadnicích (pro prkna a jejich kolizi).
func barricade_frame() -> Dictionary:
	return {"width": width, "bottom": 0.1, "top": height - 0.1, "board_z": thickness * 0.5 + 0.06}


## Otvor povolil (pravidlo 5): dveře jsou BROKEN, průchozí, už nejdou zavřít.
func barricade_broken() -> void:
	_act = {}
	_set_state(DoorLogic.State.BROKEN, null)


## Barikáda se změnila (prkna, nábytek): kolize a navigace podle `blocks()`.
func barricade_refresh() -> void:
	if _leaf != null:
		_apply_state()


## Stupeň čitelnosti se změnil (Domov 33): barva křídla, pootevření a škvíra.
func barricade_stage(stage: int) -> void:
	_stage = stage
	if _leaf != null:
		_apply_state()


## Může `actor` s natočením `facing_yaw` dveře ovládat (pravidlo 32)?
func can_use(actor: Node3D, facing_yaw: float) -> bool:
	var t := tune()
	return DoorLogic.can_use(actor.global_position, facing_yaw, global_position, float(t["reach"]),
		float(t["angle"]))


## Běží akce hráče `actor` (otevírání, zavírání, páčení)?
func is_acting(actor: Node3D) -> bool:
	return _actor == actor and not _act.is_empty() and not bool(_act["done"])


func is_prying() -> bool:
	return not _act.is_empty() and int(_act["action"]) == DoorLogic.Action.PRYING and not bool(_act["done"])


## Stisk E (pravidla 33, 34, 18, 19). Vrací false, když dveře zrovna obsluhuje jiný hráč.
func press(actor: Node3D) -> bool:
	if not _act.is_empty() and not bool(_act["done"]):
		return false
	if is_boarded() or is_jammed():
		return false
	var action := DoorLogic.press_action(state as DoorLogic.State)
	if action == DoorLogic.Action.NONE:
		return false
	_actor = actor
	_held = true
	_act = DoorLogic.start(action, pry_progress)
	if action == DoorLogic.Action.OPENING:
		_swing_sign = _away_sign(actor)
	elif action == DoorLogic.Action.PRYING:
		# Pravidla 18, 19: lomcování klikou hned při stisku, páčení začíná zároveň.
		_rattle_left = 0.12
		_noise(float(tune()["pry_rattle_noise"]), actor)
		Events.door_pry_changed.emit(actor, self, true, pry_progress)
	return true


## E držené hráčem `actor` v tomto snímku.
func set_held(actor: Node3D, held: bool) -> void:
	if actor == _actor:
		_held = held


## Pohyb nebo útok přeruší páčení (pravidlo 20); otevírání a zavírání doběhne.
func interrupt(actor: Node3D) -> void:
	if actor != _actor or not is_prying():
		return
	_act["done"] = true
	Events.door_pry_changed.emit(actor, self, false, pry_progress)


## Úder zombie (pravidla 37 a 26, Domov 23): otřes křídla a poškození barikády. Hluk úderu vysílá zombie
## sama (zdroj zombie). Vrací true, když dveře povolily.
func bang(zombie: Node3D) -> bool:
	_shake_left = SHAKE_TIME
	if zombie != null:
		_give_sign = 1.0 if (zombie.global_position - global_position).dot(normal()) >= 0.0 else -1.0
	return barricade.hit(zombie) if barricade != null else false


## Nastaví stav bez akce (obnova z `BuildingDiff`, skript). `actor` null.
func restore(new_state: int, new_pried: bool, progress: float) -> void:
	state = new_state
	pried = new_pried
	pry_progress = progress
	_act = {}
	_angle = _open_angle() if _is_open_leaf() else 0.0
	if is_inside_tree():
		_apply_state()


func _physics_process(delta: float) -> void:
	_shake_left = maxf(_shake_left - delta, 0.0)
	_rattle_left = maxf(_rattle_left - delta, 0.0)
	if not _act.is_empty() and not bool(_act["done"]):
		_step_action(delta)
	_animate(delta)


func _step_action(delta: float) -> void:
	var t := tune()
	var was_prying := is_prying()
	_act = DoorLogic.step(_act, delta, _held, t)
	if int(_act["action"]) == DoorLogic.Action.PRYING:
		pry_progress = float(_act["progress"])
		for i in int(_act["ticks"]):
			_noise(float(t["pry_noise"]), _actor)
	match int(_act["result"]):
		DoorLogic.Result.OPENED:
			_set_state(DoorLogic.State.OPEN, _actor)
		DoorLogic.Result.SLAMMED, DoorLogic.Result.QUIET_CLOSED:
			_noise(float(_act["noise"]), self)
			var ends := opening_ends()
			if DoorLogic.slam_blocked(ends[0], ends[1], _zombie_positions(), float(t["block_radius"])):
				# Pravidlo 35: zombie ve dveřích, zůstanou otevřené, hluk zazní stejně.
				_shake_left = SHAKE_TIME
			else:
				_set_state(DoorLogic.State.CLOSED, _actor)
		DoorLogic.Result.PRIED:
			pried = true
			pry_progress = 0.0
			_noise(float(_act["noise"]), _actor)
			_swing_sign = _away_sign(_actor) if _actor != null else 1.0
			_set_state(DoorLogic.State.OPEN, _actor)
		_:
			if was_prying and bool(_act["done"]):
				# Pravidlo 20: puštění E páčení přerušilo, postup zůstává.
				Events.door_pry_changed.emit(_actor, self, false, pry_progress)


func _set_state(new_state: int, actor: Node3D) -> void:
	state = new_state
	_apply_state()
	Events.door_state_changed.emit(building_id, door_id, state, actor)


## Kolize a navigace podle stavu (pravidlo 36): zavřené křídlo je zeď, otevřené nic neblokuje.
func _apply_state() -> void:
	if _leaf == null:
		return
	var closed := is_closed()
	_leaf.collision_layer = (WORLD_LAYER | WALL_LAYER | (ACOUSTIC_LAYER if is_entry else 0)) if closed else 0
	var base := BROKEN_COLOR if state == DoorLogic.State.BROKEN else (PRIED_COLOR if pried else LEAF_COLOR)
	if closed and _stage == BarricadeLogic.Stage.CRACKS:
		base = base.lerp(CRACKS_TINT, 0.5)
	elif closed and _stage == BarricadeLogic.Stage.GIVING:
		base = base.lerp(GIVING_TINT, 0.6)
	_leaf_mat.albedo_color = base
	if _gap != null:
		_gap.visible = is_jammed()
	var passable := not blocks()
	for n in nav_nodes:
		if is_instance_valid(n) and bool(n.get("enabled")) != passable:
			n.set("enabled", passable)
	# Skupina jen u úzkých míst: zombie tak neprochází všechny dveře ulice každý snímek.
	if is_choke():
		add_to_group("walk_choke")
	elif is_in_group("walk_choke"):
		remove_from_group("walk_choke")


## Křídlo stojí otevřené (OPEN, povolené BROKEN visí v pantu).
func _is_open_leaf() -> bool:
	return state == DoorLogic.State.OPEN or state == DoorLogic.State.BROKEN


## Tělo dveří: úhel křídla podle akce, výchylka páčení (pravidlo 22), otřes po úderu a cuknutí kliky.
func _animate(delta: float) -> void:
	var t := tune()
	var target := _open_angle() if _is_open_leaf() else 0.0
	if is_jammed():
		# Kladný úhel natočí křídlo k −Z: od zombií na +Z (dovnitř).
		target = deg_to_rad(GIVING_AJAR_DEG) * _give_sign
	var speed := PI * 0.5 / maxf(float(t["open_time"]), 0.05)
	if not _act.is_empty() and not bool(_act["done"]):
		match int(_act["action"]):
			DoorLogic.Action.OPENING:
				target = _open_angle()
			DoorLogic.Action.SLAMMING:
				target = 0.0
				speed = PI * 0.5 / maxf(float(t["slam_time"]), 0.05)
			DoorLogic.Action.QUIET:
				target = 0.0
				speed = PI * 0.5 / maxf(float(t["quiet_time"]), 0.05)
	_angle = move_toward(_angle, target, speed * delta)
	var tilt := 0.0
	if state == DoorLogic.State.LOCKED:
		tilt = deg_to_rad(DoorLogic.pry_tilt_deg(pry_progress, float(t["pry_time"])))
	if _shake_left > 0.0:
		tilt += sin(_shake_left * 60.0) * SHAKE_ANGLE * (_shake_left / SHAKE_TIME)
	if _rattle_left > 0.0:
		tilt += sin(_rattle_left * 90.0) * 0.03
	_hinge.rotation.y = _angle + tilt * _swing_sign


func _open_angle() -> float:
	return PI * 0.5 * _swing_sign


## Křídlo se otevírá od hráče (strana normály, na které hráč není).
func _away_sign(actor: Node3D) -> float:
	if actor == null:
		return 1.0
	var side := (actor.global_position - global_position).dot(normal())
	# Kladný úhel kolem Y otočí křídlo (+X) k −Z, tedy od hráče na straně +Z.
	return 1.0 if side >= 0.0 else -1.0


func _zombie_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node in get_tree().get_nodes_in_group("zombie"):
		var z := node as Node3D
		if z != null:
			out.append(z.global_position)
	return out


func _noise(radius: float, source: Node) -> void:
	if radius > 0.0:
		Events.noise_emitted.emit(global_position + Vector3(0.0, 1.0, 0.0), radius, source)
