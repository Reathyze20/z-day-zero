extends Node3D
## Pevný agregát v domově (0.0.9b P1, docs/design/proud_a_voda.md 21–29). Greybox kvádr ve skupinách `generator`
## a `interactable`. Stav a pravidla jsou v `GeneratorLogic`, tenhle uzel je jen drží: `E` s kanystrem v ruce
## tankuje (držet, stát), jinak spouští nebo vypíná. Vrací jen světlo (`powers_at`), voda se nevrací.
## Hluk jde z pozice agregátu jako hluk hráče (zdroj = obsluhující hráč), takže strhává frontu a nikdy nespustí CHASE.

const Gen := preload("res://scripts/spread/generator_logic.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")
const USE_RANGE: float = 1.8
const STILL_SPEED: float = 0.3
## Interakce `INTERACT` v `InputBuffer.Action` (gesto „nejde“).
const ACTION_INTERACT: int = 3
const COLOR_BODY := Color(0.28, 0.33, 0.27)
const COLOR_RUN := Color(0.85, 0.62, 0.18)

## Obdélník domova (x, z), který agregát napájí.
var power_rect: Rect2 = Rect2()
var state: Dictionary = Gen.new_state()

var _operator: Node3D = null
var _refueler: Node3D = null
var _refuel_t: float = 0.0
var _body: MeshInstance3D
var _mat: StandardMaterial3D
var _label: Label3D
var _rest_x: float = 0.0


func _enter_tree() -> void:
	add_to_group("generator")
	add_to_group("interactable")


func _ready() -> void:
	_body = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.7, 0.6)
	_body.mesh = bm
	_body.position = Vector3(0.0, 0.35, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = COLOR_BODY
	_body.material_override = _mat
	add_child(_body)
	_rest_x = _body.position.x
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 36
	_label.outline_size = 8
	_label.pixel_size = 0.005
	_label.position = Vector3(0.0, 1.3, 0.0)
	_label.visible = false
	add_child(_label)


func _params() -> Dictionary:
	var d := get_tree().get_first_node_in_group("utility_director") if is_inside_tree() else null
	return d.call("gen_params") if d != null else Gen.default_params()


## Napájí běžící agregát bod (x, z)? Jen když jede a bod leží v domově.
func powers_at(pos: Vector3) -> bool:
	if not Gen.powers(state):
		return false
	return power_rect.grow(0.5).has_point(Vector2(pos.x, pos.z)) if power_rect.has_area() else true


func is_running() -> bool:
	return Gen.powers(state)


## Hráč v dosahu E (patří mu E, melee nesbírá).
func claims(player: Node3D) -> bool:
	return Vector2(player.global_position.x - global_position.x,
		player.global_position.z - global_position.z).length() <= USE_RANGE


func _noise_source() -> Node:
	if _operator != null and is_instance_valid(_operator):
		return _operator
	return get_tree().get_first_node_in_group("player")


func _emit_noise(radius: float) -> void:
	if radius > 0.0:
		Events.noise_emitted.emit(global_position, radius, _noise_source())


func _hand_has_fuel(player: Node3D) -> bool:
	var melee := (player as Player).melee
	var item: PickupItem = melee.hand_item() if melee != null else null
	if item == null or item.data == null:
		return false
	return item.data.tags.has("fuel")


func _physics_process(delta: float) -> void:
	var p := _params()
	var r := Gen.step(state, delta, p)
	state = r["state"]
	for ev: String in r["events"]:
		if ev == Gen.EV_PULSE:
			_emit_noise(float(p["tune_gen_noise"]))
	var near: Node3D = null
	for n in get_tree().get_nodes_in_group("player"):
		var pl := n as Node3D
		if pl != null and claims(pl):
			near = pl
			break
	_step_refuel(near, p, delta)
	_step_input(near, p)
	_step_visual(near, p)


func _step_input(near: Node3D, p: Dictionary) -> void:
	if near == null or _refueler != null or not Input.is_action_just_pressed("interact"):
		return
	_operator = near
	if _hand_has_fuel(near) and Gen.can_refuel(state, p):
		_refueler = near
		_refuel_t = 0.0
		return
	var r := Gen.press(state, p)
	state = r["state"]
	if bool(r["deny"]):
		near.call("deny", ACTION_INTERACT)
	elif String(r["event"]) == Gen.EV_STARTED:
		_emit_noise(float(p["tune_gen_start_noise"]))


## Tankování: E držené a hráč stojí (pohyb nebo puštění ruší). Po dokončení se kanystr spotřebuje.
func _step_refuel(near: Node3D, p: Dictionary, delta: float) -> void:
	if _refueler == null:
		return
	var pl := _refueler
	var still := is_instance_valid(pl) and pl == near and Vector2(pl.get("velocity").x, pl.get("velocity").z).length() <= STILL_SPEED
	if not still or not Input.is_action_pressed("interact") or not _hand_has_fuel(pl):
		_refueler = null
		return
	_refuel_t += delta
	if _refuel_t >= float(p["tune_gen_refuel_time"]):
		(pl as Player).melee.consume_hand()
		state = Gen.refuel(state, p)
		_emit_noise(float(p["tune_refuel_noise"]))
		_refueler = null


func _step_visual(near: Node3D, p: Dictionary) -> void:
	var mode := int(state["mode"])
	_mat.albedo_color = COLOR_RUN if mode == Gen.Mode.RUNNING else COLOR_BODY
	var shake := mode == Gen.Mode.STARTING or mode == Gen.Mode.RUNNING
	_body.position.x = _rest_x + (sin(Time.get_ticks_msec() * 0.06) * (0.03 if mode == Gen.Mode.STARTING else 0.01) if shake else 0.0)
	_label.visible = near != null
	if near == null:
		return
	if _refueler != null:
		_label.text = "tankuji %d %%" % roundi(_refuel_t / maxf(float(p["tune_gen_refuel_time"]), 0.01) * 100.0)
	elif mode == Gen.Mode.EMPTY and not _hand_has_fuel(near):
		_label.text = "bez paliva"
	elif _hand_has_fuel(near) and Gen.can_refuel(state, p):
		_label.text = "E (držet): natankovat"
	else:
		_label.text = "E: %s (%s)" % ["vypnout" if mode >= Gen.Mode.STARTING else "zapnout", Gen.MODE_NAMES[mode]]
