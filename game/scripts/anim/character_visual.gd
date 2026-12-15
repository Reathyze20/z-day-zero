class_name CharacterVisual
extends Node3D
## Vizuál postavy (milník 0.0.3a): pod uzlem `Visual` zkusí načíst .glb model s kostrou,
## najde AnimationPlayer a každý frame vybírá klip podle skutečné vodorovné rychlosti
## nositele (CharacterBody3D, nejbližší předek). Když soubor modelu neexistuje nebo
## nemá AnimationPlayer, zůstává zástupná kapsle (`Body`, `Nose`) a komponenta nic nedělá.
## Potomci určují jen výběr klipu (`_pick_clip`) a referenční rychlost (`_ref_speed`).

const Loco := preload("res://scripts/anim/locomotion_anim.gd")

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
	set_process(true)


func _process(_delta: float) -> void:
	_model.scale = Vector3.ONE * tune_model_scale
	var speed := Vector2(_carrier.velocity.x, _carrier.velocity.z).length()
	var clip := _pick_clip(speed)
	if not _anim.has_animation(clip):
		return
	if clip != _current_clip:
		_current_clip = clip
		_anim.play(clip, tune_anim_blend)
	_anim.speed_scale = Loco.play_scale(speed, _ref_speed(clip), tune_anim_min_scale, tune_anim_max_scale)


## Má komponenta načtený model (jinak je vidět kapsle)?
func has_model() -> bool:
	return _model != null


## Jméno klipu pro danou vodorovnou rychlost. Přepisují potomci.
func _pick_clip(_speed: float) -> String:
	return "idle"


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
