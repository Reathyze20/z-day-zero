extends Node3D
## Barikáda jednoho otvoru (0.0.7 Domov, docs/design/domov.md 3.1–3.3): výdrž jako součet dílů (základ
## dveří nebo skla od vlastníka, přibitá prkna, nábytek, který otvor blokuje), nasčítané poškození od úderů,
## povolení. Dítě `Door` nebo `WindowPane` s jednotkovou transformací (lokální X podél otvoru, +Z normála).
## Vlastník poskytuje `barricade_base_hp(t)`, `barricade_frame()` {width, bottom, top}, `barricade_broken()`
## a `barricade_refresh()` (kolize a navigace podle `blocks()`). Stav jde do `BuildingDiff` přes `Events`.

const BarricadeLogic := preload("res://scripts/building/barricade_logic.gd")
const BarricadeValue := preload("res://scripts/building/barricade_value.gd")
const Tuning := preload("res://scenes/building/barricade_tuning.gd")
const ChokeToken := preload("res://scripts/building/choke_token.gd")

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

var opening_id: String = ""
## Úzké místo (pravidla 27–29): v otvoru smí být jen jedna zombie (povolené dveře, lezení rozbitým oknem).
var choke: ChokeToken = ChokeToken.new()
## Nasčítané poškození od úderů (výdrž = součet dílů − poškození).
var damage: float = 0.0
var boards: int = 0
## Celé sklo okna (u dveří se nepoužívá, drží ho vlastník).
var glass: bool = true

var _owner_node: Node3D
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


func _ready() -> void:
	_owner_node = get_parent() as Node3D
	add_to_group("opening_barricade")
	_build_boards_body()
	_refresh_furniture()
	_apply_boards()


func tune() -> Dictionary:
	return Tuning.current(get_tree() if is_inside_tree() else null)


## Součet dílů (pravidlo 2).
func parts() -> float:
	var t := tune()
	return BarricadeLogic.parts_hp(base_hp(t), boards, furniture_values(), t)


## Zbývající výdrž.
func hp() -> float:
	return maxf(parts() - damage, 0.0)


func base_hp(t: Dictionary) -> float:
	return float(_owner_node.call("barricade_base_hp", t)) if _owner_node != null else 0.0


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
	if zombie != null and zombie.get("bang_seed") != null:
		mult = BarricadeLogic.bang_multiplier(int(zombie.get("bang_seed")), float(t["bang_spread"]))
	var r := BarricadeLogic.apply_hit(damage, mult, p, t)
	damage = float(r["damage"])
	if bool(r["broken"]):
		_break(t)
		return true
	_emit_changed()
	return false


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
		if is_instance_valid(z) and z.is_inside_tree() and bool(z.get("active")) and not bool(z.get("dead")) \
				and z.has_method("bang_target") and z.call("bang_target") == _owner_node:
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
	var frame: Dictionary = _owner_node.call("barricade_frame")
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
			var data: ItemData = n3.get("data")
			if data == null:
				continue
			if group == "item" and (n3.get("holder") != null or bool(n3.get("broken"))):
				continue
			var v := BarricadeValue.of(data, float(t["hp_per_kg"]), float(t["min_block_mass"]))
			if v <= 0.0:
				continue
			var half := Vector2(data.size.x, data.size.z) * 0.5
			if BarricadeLogic.blocks_opening(c, tan, width, p, half, n3.global_rotation.y,
					float(t["block_cover"]), float(t["block_depth"])):
				_furniture.append({"node": n3, "value": v})
	if _furniture.size() != had or was != blocks():
		if _owner_node.has_method("barricade_refresh"):
			_owner_node.call("barricade_refresh")


## Povolení (pravidlo 5): vlastník přejde do BROKEN / rozbitého skla, prkna odpadnou, nábytek se odsune
## po normále od otvoru a stranou, hluk bariéry. Poškození se vynuluje (nové díly začínají naplno).
func _break(t: Dictionary) -> void:
	var fallen := boards
	boards = 0
	damage = 0.0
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
		if node.has_method("shove"):
			node.call("shove", offset)
		else:
			node.global_position += offset
	_furniture.clear()
	if _owner_node != null:
		_owner_node.call("barricade_broken")
	_apply_boards()
	_drop_fallen(fallen)
	Events.noise_emitted.emit(global_position + Vector3(0.0, 1.0, 0.0), float(t["break_noise"]), _owner_node)
	Events.opening_broken.emit(_owner_node)
	_emit_changed()


func _emit_changed() -> void:
	Events.barricade_changed.emit(_owner_node, opening_id, damage, boards, glass)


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
	var frame: Dictionary = _owner_node.call("barricade_frame")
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
	for i in _board_meshes.size():
		var mi := _board_meshes[i]
		mi.visible = i < boards
		var k := (float(i) + 1.0) / (float(maxi(int(tune()["boards_max"]), boards)) + 1.0)
		mi.position = Vector3(0.0, lerpf(bottom, top, k), z)
		mi.rotation = Vector3(0.0, 0.0, 0.12 * (1.0 if i % 2 == 0 else -1.0))
	if _owner_node.has_method("barricade_refresh"):
		_owner_node.call("barricade_refresh")


## Odpadlá prkna (pravidlo 5): nepoužitelné kvádry na zemi uvnitř (jen vzhled, greybox).
func _drop_fallen(count: int) -> void:
	var parent := get_parent().get_parent() as Node3D
	if parent == null or count <= 0:
		return
	var frame: Dictionary = _owner_node.call("barricade_frame")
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
