class_name CharacterVisual
extends Node3D
## Vizuál postavy (milník 0.0.3a): pod uzlem `Visual` zkusí načíst .glb model s kostrou,
## najde AnimationPlayer a každý frame vybírá klip podle skutečné vodorovné rychlosti
## nositele (CharacterBody3D, nejbližší předek). Když soubor modelu neexistuje nebo
## nemá AnimationPlayer, zůstává zástupná kapsle (`Body`, `Nose`) a komponenta nic nedělá.
## Potomci určují jen výběr klipu (`_pick_clip`) a referenční rychlost (`_ref_speed`).

const Loco := preload("res://scripts/anim/locomotion_anim.gd")
const HeadTurn := preload("res://scripts/anim/head_turn_modifier.gd")

## Zástupné uzly, které se po vložení modelu skryjí (ne smažou).
const PLACEHOLDER_NODES: PackedStringArray = ["Body", "Nose"]

## Cesta k modelu (.glb). Nemusí existovat.
@export var model_path: String = ""
@export_range(0.05, 0.5, 0.01) var tune_anim_idle_threshold: float = 0.2
@export_range(0.3, 1.0, 0.05) var tune_anim_min_scale: float = 0.5
@export_range(1.0, 2.0, 0.05) var tune_anim_max_scale: float = 1.6
@export_range(0.0, 0.4, 0.01) var tune_anim_blend: float = 0.15
@export_range(0.8, 1.2, 0.01) var tune_model_scale: float = 1.0

var _model: Node3D
var _anim: AnimationPlayer
var _carrier: CharacterBody3D
var _current_clip: String = ""
var _head_turn: HeadTurn
## Hit-stop (obrana kolo 2, pravidlo 63): dokud je true, klip stojí (`speed_scale` 0).
var anim_paused: bool = false


func _ready() -> void:
	add_to_group("tunable")
	_carrier = _find_carrier()
	set_process(false)
	if _carrier == null or model_path.is_empty() or not ResourceLoader.exists(model_path):
		return
	var scene := load(model_path) as PackedScene
	if scene == null:
		return
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return
	var players := instance.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		instance.free()
		return
	_model = instance
	_anim = players[0] as AnimationPlayer
	add_child(_model)
	_make_clips_loop()
	_hide_placeholders()
	_add_head_turn()
	_on_model_loaded()
	set_process(true)


func _process(_delta: float) -> void:
	_model.scale = Vector3.ONE * tune_model_scale
	if anim_paused:
		_anim.speed_scale = 0.0
		return
	var speed := Vector2(_carrier.velocity.x, _carrier.velocity.z).length()
	var clip := _pick_clip(speed)
	if not _anim.has_animation(clip):
		return
	if clip != _current_clip:
		_current_clip = clip
		_anim.play(clip, tune_anim_blend)
	_anim.speed_scale = Loco.play_scale(speed, _ref_speed(clip), tune_anim_min_scale, _max_scale(clip))


## Má komponenta načtený model (jinak je vidět kapsle)?
func has_model() -> bool:
	return _model != null


## Má model kost `head`, kterou jde natočit (jinak se otáčí jen tělo)?
func has_head() -> bool:
	return _head_turn != null


## Natočení hlavy vůči tělu kolem svislé osy (rad). Bez modelu nebo kosti nic nedělá.
func set_head_yaw(yaw: float) -> void:
	if _head_turn != null:
		_head_turn.yaw = yaw


## Vloží modifikátor hlavy pod Skeleton3D modelu, když má kost `head`.
func _add_head_turn() -> void:
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	if skeleton.find_bone("head") < 0:
		return
	_head_turn = HeadTurn.new()
	_head_turn.name = "HeadTurn"
	skeleton.add_child(_head_turn)


## Model je načtený (`_model`, `_anim` platí). Potomci si tu přečtou, co model nabízí.
func _on_model_loaded() -> void:
	pass


## Metadata z glTF extras modelu (Godot je načte jako meta `extras`), sloučená přes všechny uzly
## modelu. Build sem zapisuje `zdz_speed_<klip>`, `zdz_len_<klip>` a další údaje o klipech.
func _model_extras() -> Dictionary:
	var result := {}
	if _model == null:
		return result
	var nodes: Array[Node] = [_model]
	nodes.append_array(_model.find_children("*", "", true, false))
	for node in nodes:
		if node.has_meta("extras") and node.get_meta("extras") is Dictionary:
			result.merge(node.get_meta("extras") as Dictionary)
	return result


## Jméno klipu pro danou vodorovnou rychlost. Přepisují potomci.
func _pick_clip(_speed: float) -> String:
	return "idle"


## Strop tempa přehrávání klipu. Přepisují potomci (zombie: vlastní strop Tripo klipů).
func _max_scale(_clip: String) -> float:
	return tune_anim_max_scale


## Referenční rychlost klipu (0 = tempo 1). Přepisují potomci.
func _ref_speed(_clip: String) -> float:
	return 0.0


func _find_carrier() -> CharacterBody3D:
	var node: Node = get_parent()
	while node != null:
		if node is CharacterBody3D:
			return node as CharacterBody3D
		node = node.get_parent()
	return null


## Smyčky: glb nemusí nést loop mode, tak ho nastavíme v kódu.
func _make_clips_loop() -> void:
	for clip_name in _anim.get_animation_list():
		var clip := _anim.get_animation(clip_name)
		if clip != null:
			clip.loop_mode = Animation.LOOP_LINEAR


func _hide_placeholders() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for placeholder in PLACEHOLDER_NODES:
		var node := parent.get_node_or_null(placeholder) as Node3D
		if node != null:
			node.visible = false
