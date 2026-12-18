class_name OpeningBarricade
extends Node3D
## Barikáda jednoho otvoru (0.0.7 Domov, docs/design/domov.md 3.1–3.3): výdrž jako součet dílů (základ
## dveří nebo skla od vlastníka, přibitá prkna, nábytek, který otvor blokuje), nasčítané poškození od úderů,
## povolení. Dítě `Door` nebo `WindowPane` s jednotkovou transformací (lokální X podél otvoru, +Z normála).
## Vlastník poskytuje `barricade_base_hp(t)`, `barricade_frame()` {width, bottom, top}, `barricade_broken()`
## a `barricade_refresh()` (kolize a navigace podle `blocks()`). Stav jde do `BuildingDiff` přes `Events`.

const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const BarricadeValue := preload("res://scripts/building/barricade_value.gd")
const ChokeToken := preload("res://scripts/building/choke_token.gd")
const Synth := preload("res://scripts/audio/synth.gd")
const Item := preload("res://scripts/items/item_data.gd")

const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
const BOARD_COLOR: Color = Color(0.62, 0.46, 0.28)
const FALLEN_COLOR: Color = Color(0.35, 0.27, 0.2)
## Jak často se přepočítá, které věci otvor blokují (s).
const FURNITURE_REFRESH: float = 0.25
## Rozměry prkna (výška, tloušťka) a přesah přes otvor (m).
const BOARD_H: float = 0.18
const BOARD_T: float = 0.04
const BOARD_OVERHANG: float = 0.2
## Čitelnost (pravidlo 33): barva prken podle stupně (drží, praská, povoluje), natočení prken nakřivo ve stupni
## „povoluje“ (rad) a cuknutí prken při úderu od stupně „praská“ (s, m). Greybox.
const STAGE_BOARD_COLORS: Array = [Color(0.62, 0.46, 0.28), Color(0.74, 0.5, 0.22), Color(0.78, 0.3, 0.16)]
const GIVING_BOARD_TILT: float = 0.38
const TWITCH_TIME: float = 0.18
const TWITCH_AMOUNT: float = 0.025
## Zvuk úderu (pravidlo 34): slyšet přes celý byt (velký `unit_size`), praskání = dvojnásobný šum.
const BANG_RATE: int = 22050
const BANG_UNIT_SIZE: float = 12.0
const BANG_MAX_DISTANCE: float = 35.0
const BANG_VOLUME_DB: float = -4.0
const BANG_ENERGY: float = 0.7
const CRACK_NOISE_SCALE: float = 2.0
## Výška popisku F3 nad horní hranou otvoru (m).
const DEBUG_HEIGHT: float = 0.4

## Zvuky úderů sdílené všemi otvory: klíč „materiál_šum“.
static var _bang_streams: Dictionary = {}

var opening_id: String = ""
## Úzké místo (pravidla 27–29): v otvoru smí být jen jedna zombie (povolené dveře, lezení rozbitým oknem).
var choke: ChokeToken = ChokeToken.new()
## Nasčítané poškození od úderů (výdrž = součet dílů − poškození).
var damage: float = 0.0
var boards: int = 0
## Celé sklo okna (u dveří se nepoužívá, drží ho vlastník).
var glass: bool = true

var _owner_node: Node3D
## Vlastník otvoru je buď `Door`, nebo `WindowPane` (společné rozhraní `barricade_*`, jen jedno z nich je vyplněné).
var _door: Door
var _pane: WindowPane
## [{node, value}] věcí, které otvor teď blokují (nejvýš `block_items_max` se počítá).
var _furniture: Array = []
var _refresh_left: float = 0.0
var _boards_body: StaticBody3D
var _boards_shape: CollisionShape3D
var _board_meshes: Array[MeshInstance3D] = []
## Výdrž v okamžiku, kdy začalo poslední bouchání (stupně čitelnosti, pravidlo 33).
var hp_at_bang_start: float = 0.0
var _last_hit_clock: float = -100.0
## id zombií, které u otvoru bouchají (sloty, pravidlo 25).
var _bangers: Array = []
## Rozdělaný úkon u otvoru (pravidla 7, 8, 11): kdo, co (`BarricadeLogic.Work`), jak dlouho, drží E,
## a co se zavolá po dokončení (`done.call()`). Jeden úkon na otvor (co-op: druhý hráč dostane „nejde“).
var _worker: Node3D = null
var _work: int = BarricadeLogic.Work.NONE
var _work_t: float = 0.0
var _work_held: bool = false
var _work_done: Callable
## Poslední stupeň čitelnosti, který dostal vlastník (`barricade_stage`), a cuknutí prken.
var _stage: int = BarricadeLogic.Stage.HOLDS
var _twitch_left: float = 0.0
var _bang_player: AudioStreamPlayer3D


func _ready() -> void:
	_owner_node = get_parent() as Node3D
	_door = _owner_node as Door
	_pane = _owner_node as WindowPane
	add_to_group("opening_barricade")
	_build_boards_body()
	_refresh_furniture()
	_apply_boards()
	if OS.is_debug_build():
		var dbg := OpeningDebug.new()
		dbg.name = "Debug"
		add_child(dbg)


func tune() -> Dictionary:
	return BarricadeRules.current(get_tree() if is_inside_tree() else null)


## Součet dílů (pravidlo 2).
func parts() -> float:
	var t := tune()
	return BarricadeLogic.parts_hp(base_hp(t), boards, furniture_values(), t)


## Zbývající výdrž.
func hp() -> float:
	return maxf(parts() - damage, 0.0)


func base_hp(t: Dictionary) -> float:
	return _host_base_hp(t)


## Brání otvor v průchodu (zavřené křídlo, sklo, prkna nebo nábytek)?
func blocks() -> bool:
	return parts() > 0.0


func furniture_values() -> Array:
	var out: Array = []
	for f: Dictionary in _furniture:
		out.append(float(f["value"]))
	return out


## Věci, které otvor teď blokují (F3, povolení).
func blocking_items() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for f: Dictionary in _furniture:
		if is_instance_valid(f["node"]):
			out.append(f["node"])
	return out


## Úder zombie `zombie` (pravidla 5 a 23). Vrací true, když otvor povolil.
func hit(zombie: Node3D) -> bool:
	var t := tune()
	var p := parts()
	var now := float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)
	if now - _last_hit_clock > 3.0:
		hp_at_bang_start = maxf(p - damage, 0.0)
	_last_hit_clock = now
	var mult := 1.0
	var banger := zombie as Zombie
	if banger != null:
		mult = BarricadeLogic.bang_multiplier(banger.bang_seed, float(t["bang_spread"]))
	var r := BarricadeLogic.apply_hit(damage, mult, p, t)
	var material := bang_material()
	damage = float(r["damage"])
	if bool(r["broken"]):
		_play_bang(material, true)
		_break(t)
		return true
	_emit_changed()
	var cracking := _stage != BarricadeLogic.Stage.HOLDS
	_play_bang(material, cracking)
	if cracking:
		_twitch()
	return false


## Stupeň čitelnosti teď (pravidlo 33).
func stage() -> int:
	return BarricadeLogic.stage(hp(), hp_at_bang_start)


## Materiál zvuku úderu (pravidlo 34): díl s největší výdrží. Základ dveří je dřevo, okna sklo.
func bang_material() -> int:
	var t := tune()
	var window := _owner_node != null and _owner_node.is_in_group("window")
	var parts: Array = [[Item.MaterialKind.GLASS if window else Item.MaterialKind.WOOD, base_hp(t)]]
	if boards > 0:
		parts.append([Item.MaterialKind.WOOD, float(boards) * float(t["board_hp"])])
	for f: Dictionary in _furniture:
		parts.append([int(f["material"]), float(f["value"])])
	return BarricadeLogic.bang_material(parts)


## Zombie, které u otvoru bouchají (F3, důvod bouchání).
func bangers() -> Array[Node3D]:
	_prune_bangers()
	var out: Array[Node3D] = []
	for id: int in _bangers:
		out.append(instance_from_id(id) as Node3D)
	return out


## Řádek F3 (pravidlo 35).
func debug_text() -> String:
	var h := choke.holder() as Node
	var reason := ""
	for z in bangers():
		reason = String(BarricadeLogic.Stimulus.keys()[(z as Zombie).bang_reason])
		break
	return BarricadeLogic.debug_text(hp(), stage(), slots_used(), slots(), String(h.name) if h != null else "", reason)


## Kam patří popisek F3: nad horní hranu otvoru.
func debug_anchor() -> Vector3:
	var top := 2.0
	if _owner_node != null:
		top = float(_host_frame()["top"])
	return to_global(Vector3(0.0, top + DEBUG_HEIGHT, 0.0))


## Počet slotů otvoru: dveře `bang_slots_door`, okno `bang_slots_window` (pravidlo 25).
func slots() -> int:
	var t := tune()
	var window := _owner_node != null and _owner_node.is_in_group("window")
	return int(t["bang_slots_window"]) if window else int(t["bang_slots_door"])


## Zabere slot pro zombii `zombie` (vrací true, když ho má). Zombie, které už neexistují nebo bouchají
## jinde, se ze seznamu vyřadí.
func claim(zombie: Node3D) -> bool:
	_prune_bangers()
	return BarricadeLogic.slot_claim(_bangers, zombie.get_instance_id(), slots())


func release(zombie: Node3D) -> void:
	BarricadeLogic.slot_release(_bangers, zombie.get_instance_id())


## Kolik zombií u otvoru teď bouchá (F3).
func slots_used() -> int:
	_prune_bangers()
	return _bangers.size()


func _prune_bangers() -> void:
	var keep: Array = []
	for id: int in _bangers:
		var z := instance_from_id(id) as Node3D
		var zom := z as Zombie
		if is_instance_valid(zom) and zom.is_inside_tree() and zom.active and not zom.dead \
				and zom.bang_target() == _owner_node:
			keep.append(id)
	_bangers = keep


## Přibije prkno (pravidlo 9). Vrací false, když už je plno.
func add_board() -> bool:
	if boards >= int(tune()["boards_max"]):
		return false
	boards += 1
	_apply_boards()
	_emit_changed()
	return true


## Odbije prkno (pravidlo 11). Vrací false, když žádné není.
func remove_board() -> bool:
	if boards <= 0:
		return false
	boards -= 1
	_apply_boards()
	_emit_changed()
	return true


## Obnova z `BuildingDiff` (bez signálu).
func restore(p_damage: float, p_boards: int, p_glass: bool) -> void:
	damage = p_damage
	boards = p_boards
	glass = p_glass
	if is_inside_tree():
		_apply_boards()
		_update_stage()


## Přepočet blokujícího nábytku hned (po tlačení, v testu).
func refresh_now() -> void:
	_refresh_furniture()


## Začne zatloukat (BOARD) nebo odbíjet (UNBOARD) prkno. `done` se zavolá po dokončení (spotřeba nebo
## vrácení prkna řeší hráč). Vrací false, když u otvoru už pracuje někdo jiný.
func start_work(actor: Node3D, kind: int, done: Callable) -> bool:
	if _worker != null and is_instance_valid(_worker) and _worker != actor:
		return false
	_worker = actor
	_work = kind
	_work_t = 0.0
	_work_held = true
	_work_done = done
	return true


## E držené (každý krok od hráče). Puštění úkon ukončí bez výsledku (pravidlo 7).
func set_work_held(actor: Node3D, held: bool) -> void:
	if actor == _worker:
		_work_held = held


func interrupt_work(actor: Node3D) -> void:
	if actor == _worker:
		_worker = null
		_work = BarricadeLogic.Work.NONE


func is_working(actor: Node3D) -> bool:
	return _worker != null and _worker == actor


## Postup úkonu 0–1 (ukazatel, F3, boti).
func work_progress() -> float:
	var time := _work_time(tune())
	return clampf(_work_t / time, 0.0, 1.0) if _worker != null and time > 0.0 else 0.0


func _work_time(t: Dictionary) -> float:
	return float(t["board_time"]) if _work == BarricadeLogic.Work.BOARD else float(t["unboard_time"])


func _step_work(delta: float) -> void:
	if _worker == null:
		return
	if not is_instance_valid(_worker) or not _work_held:
		_worker = null
		_work = BarricadeLogic.Work.NONE
		return
	var t := tune()
	var time := _work_time(t)
	# Pravidla 8 a 11: každý úder kladiva je hluk hráče (zatloukání i odbíjení).
	var hits := BarricadeLogic.hammer_hits(_work_t, _work_t + delta, time, int(t["board_hits"]))
	for i in hits:
		Events.noise_emitted.emit(global_position, float(t["board_noise"]), _worker)
		Events.barricade_hammered.emit(_owner_node, _worker)
	_work_t += delta
	if _work_t < time:
		return
	var kind := _work
	var done := _work_done
	_worker = null
	_work = BarricadeLogic.Work.NONE
	var ok := add_board() if kind == BarricadeLogic.Work.BOARD else remove_board()
	if ok and done.is_valid():
		done.call()


func _physics_process(delta: float) -> void:
	_step_work(delta)
	if _twitch_left > 0.0:
		_twitch_left = maxf(_twitch_left - delta, 0.0)
		_place_boards()
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = FURNITURE_REFRESH
	_refresh_furniture()


## Které věci otvor blokují (pravidla 17, 18): tlačitelný nábytek (`pushable`) a předměty na zemi (`item`).
func _refresh_furniture() -> void:
	if not is_inside_tree() or _owner_node == null:
		return
	var t := tune()
	var was := blocks() if not _furniture.is_empty() else false
	var had := _furniture.size()
	_furniture.clear()
	var frame: Dictionary = _host_frame()
	var width := float(frame["width"])
	var c3 := global_position
	var c := Vector2(c3.x, c3.z)
	var tx := global_transform.basis.x
	var tan := Vector2(tx.x, tx.z).normalized()
	var reach := width * 0.5 + float(t["block_depth"]) + 2.0
	for group in ["pushable", "item"]:
		for node in get_tree().get_nodes_in_group(group):
			var n3 := node as Node3D
			if n3 == null or not n3.visible:
				continue
			var p := Vector2(n3.global_position.x, n3.global_position.z)
			if p.distance_to(c) > reach:
				continue
			var data: ItemData = null
			if group == "item":
				var pickup := n3 as PickupItem
				if pickup == null or pickup.holder != null or pickup.broken:
					continue
				data = pickup.data
			else:
				var pushable := n3 as Pushable
				data = pushable.data if pushable != null else null
			if data == null:
				continue
			var v := BarricadeValue.of(data, float(t["hp_per_kg"]), float(t["min_block_mass"]))
			if v <= 0.0:
				continue
			var half := Vector2(data.size.x, data.size.z) * 0.5
			if BarricadeLogic.blocks_opening(c, tan, width, p, half, n3.global_rotation.y,
					float(t["block_cover"]), float(t["block_depth"])):
				_furniture.append({"node": n3, "value": v, "material": int(data.material)})
	if _furniture.size() != had or was != blocks():
		_host_refresh()
		_update_stage()


## Povolení (pravidlo 5): vlastník přejde do BROKEN / rozbitého skla, prkna odpadnou, nábytek se odsune
## po normále od otvoru a stranou, hluk bariéry. Poškození se vynuluje (nové díly začínají naplno).
func _break(t: Dictionary) -> void:
	var fallen := boards
	boards = 0
	damage = 0.0
	# Nové díly po povolení začínají „drží“, dokud se do nich znovu nezačne bouchat.
	hp_at_bang_start = 0.0
	glass = false
	var shove := float(t["break_shove"])
	var n := global_transform.basis.z
	n.y = 0.0
	n = n.normalized()
	var tx := global_transform.basis.x
	tx.y = 0.0
	tx = tx.normalized()
	for node in blocking_items():
		var rel := node.global_position - global_position
		var side_n := signf(rel.dot(n)) if absf(rel.dot(n)) > 0.01 else -1.0
		var side_t := signf(rel.dot(tx)) if absf(rel.dot(tx)) > 0.01 else 1.0
		var offset := (n * side_n + tx * side_t) * shove
		var pushable := node as Pushable
		if pushable != null:
			pushable.shove(offset)
		else:
			node.global_position += offset
	_furniture.clear()
	_host_broken()
	_apply_boards()
	_drop_fallen(fallen)
	Events.noise_emitted.emit(global_position + Vector3(0.0, 1.0, 0.0), float(t["break_noise"]), _owner_node)
	Events.opening_broken.emit(_owner_node)
	_emit_changed()


func _emit_changed() -> void:
	_update_stage()
	Events.barricade_changed.emit(_owner_node, opening_id, damage, boards, glass)


## Stupeň čitelnosti (pravidlo 33): prkna podle stupně, vlastník dostane `barricade_stage` při změně.
func _update_stage() -> void:
	var s := stage()
	if s == _stage:
		return
	_stage = s
	_place_boards()
	_host_stage(s)


## Cuknutí prken a blokujícího nábytku při úderu (pravidlo 33, stupeň „praská“ a horší).
func _twitch() -> void:
	_twitch_left = TWITCH_TIME
	_place_boards()
	for node in blocking_items():
		var pushable := node as Pushable
		if pushable != null:
			pushable.twitch()


## Zástupný zvuk úderu ze syntézy (pravidlo 34): dřevo nebo kov, praskání se šumem navíc.
func _play_bang(material: int, cracking: bool) -> void:
	if not is_inside_tree():
		return
	if _bang_player == null:
		_bang_player = AudioStreamPlayer3D.new()
		_bang_player.name = "BangSound"
		_bang_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_bang_player.unit_size = BANG_UNIT_SIZE
		_bang_player.max_distance = BANG_MAX_DISTANCE
		_bang_player.volume_db = BANG_VOLUME_DB
		add_child(_bang_player)
		_bang_player.position = Vector3(0.0, 1.0, 0.0)
	var noise := CRACK_NOISE_SCALE if cracking else 1.0
	var key := "%d_%s" % [material, noise]
	if not _bang_streams.has(key):
		_bang_streams[key] = Synth.to_wav(Synth.hit_samples(material, BANG_ENERGY, 0.0, BANG_RATE, noise), BANG_RATE)
	_bang_player.stream = _bang_streams[key]
	_bang_player.play()


## Kolize prken: jeden kvádr přes celý otvor ve vrstvě světa a zdí (zatlučené okno blokuje zrak, pravidlo 10).
func _build_boards_body() -> void:
	_boards_body = StaticBody3D.new()
	_boards_body.name = "Boards"
	# Prkna blokují zrak (vrstva zdí), hluk ale propouští jako celé okno (pravidlo 10).
	_boards_body.add_to_group("sound_transparent")
	_boards_body.collision_layer = 0
	_boards_body.collision_mask = 0
	_boards_shape = CollisionShape3D.new()
	_boards_shape.shape = BoxShape3D.new()
	_boards_body.add_child(_boards_shape)
	add_child(_boards_body)


func _apply_boards() -> void:
	if _owner_node == null or _boards_body == null:
		return
	var frame: Dictionary = _host_frame()
	var width := float(frame["width"])
	var bottom := float(frame["bottom"])
	var top := float(frame["top"])
	var z := float(frame.get("board_z", 0.08))
	(_boards_shape.shape as BoxShape3D).size = Vector3(width, top - bottom, 0.1)
	_boards_shape.position = Vector3(0.0, (bottom + top) * 0.5, z)
	_boards_body.collision_layer = (WORLD_LAYER | WALL_LAYER) if boards > 0 else 0
	while _board_meshes.size() < boards:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width + BOARD_OVERHANG, BOARD_H, BOARD_T)
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = BOARD_COLOR
		mat.roughness = 1.0
		mi.material_override = mat
		add_child(mi)
		_board_meshes.append(mi)
	_place_boards()
	_host_refresh()


## Poloha, natočení a barva prken podle stupně (pravidlo 33) a cuknutí po úderu.
func _place_boards() -> void:
	if _owner_node == null or _board_meshes.is_empty():
		return
	var frame: Dictionary = _host_frame()
	var bottom := float(frame["bottom"])
	var top := float(frame["top"])
	var z := float(frame.get("board_z", 0.08))
	var giving := _stage == BarricadeLogic.Stage.GIVING
	var color: Color = STAGE_BOARD_COLORS[clampi(_stage, 0, STAGE_BOARD_COLORS.size() - 1)]
	var jolt := 0.0
	if _twitch_left > 0.0:
		jolt = sin(_twitch_left * 70.0) * TWITCH_AMOUNT * (_twitch_left / TWITCH_TIME)
	for i in _board_meshes.size():
		var mi := _board_meshes[i]
		mi.visible = i < boards
		var side := 1.0 if i % 2 == 0 else -1.0
		var k := (float(i) + 1.0) / (float(maxi(int(tune()["boards_max"]), boards)) + 1.0)
		mi.position = Vector3(jolt * side, lerpf(bottom, top, k) + jolt, z)
		mi.rotation = Vector3(0.0, 0.0, (GIVING_BOARD_TILT if giving else 0.12) * side)
		(mi.material_override as StandardMaterial3D).albedo_color = color


## Odpadlá prkna (pravidlo 5): nepoužitelné kvádry na zemi uvnitř (jen vzhled, greybox).
func _drop_fallen(count: int) -> void:
	var parent := _owner_node.get_parent() as Node3D if _owner_node != null else null
	if parent == null or count <= 0:
		return
	var frame: Dictionary = _host_frame()
	var width := float(frame["width"])
	for i in count:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width + BOARD_OVERHANG, BOARD_T, BOARD_H)
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = FALLEN_COLOR
		mi.material_override = mat
		parent.add_child(mi)
		mi.global_position = global_position - global_transform.basis.z * (0.5 + 0.25 * float(i))
		mi.global_position.y = parent.global_position.y + 0.03 + BOARD_T * float(i)
		mi.global_rotation = Vector3(0.0, global_rotation.y + 0.3 * float(i), 0.0)


## Rozhraní vlastníka otvoru (`Door` nebo `WindowPane`): základ výdrže, rozměry, povolení, obnova, stupeň.
func _host_base_hp(t: Dictionary) -> float:
	if _door != null:
		return _door.barricade_base_hp(t)
	return _pane.barricade_base_hp(t) if _pane != null else 0.0


func _host_frame() -> Dictionary:
	if _door != null:
		return _door.barricade_frame()
	return _pane.barricade_frame()


func _host_broken() -> void:
	if _door != null:
		_door.barricade_broken()
	elif _pane != null:
		_pane.barricade_broken()


func _host_refresh() -> void:
	if _door != null:
		_door.barricade_refresh()
	elif _pane != null:
		_pane.barricade_refresh()


## Stupeň čitelnosti umí přijmout jen dveře (okno ho nepotřebuje).
func _host_stage(stage: int) -> void:
	if _door != null:
		_door.barricade_stage(stage)
