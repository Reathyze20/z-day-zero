class_name PlayerVisual
extends CharacterVisual
## Vizuál hráče: klip podle režimu pohybu (`current_mode`) a skutečné rychlosti.

const Stamina := preload("res://scripts/player/stamina.gd")


func _init() -> void:
	model_path = "res://assets/models/postava_hrac.glb"


func _pick_clip(speed: float) -> String:
	var player := _carrier as Player
	var mode := player.current_mode if player != null else Stamina.Mode.WALK
	return Loco.clip_for_player(speed, mode, tune_anim_idle_threshold)


func _ref_speed(clip: String) -> float:
	return Loco.ref_speed_player(clip)


## Chůze a plížení pozpátku (pravidlo 63).
func _backwards() -> bool:
	var player := _carrier as Player
	return player != null and player.backpedaling
