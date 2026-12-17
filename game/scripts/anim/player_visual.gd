class_name PlayerVisual
extends CharacterVisual
## Vizuál hráče: klip podle režimu pohybu (`current_mode`) a skutečné rychlosti.

const Stamina := preload("res://scripts/player/stamina.gd")

## Pod touto skutečnou rychlostí (m/s) hrají běžecké režimy klip chůze (pravidlo 73).
@export_range(2.0, 3.5, 0.05) var tune_run_clip_min: float = 3.0


func _init() -> void:
	model_path = "res://assets/models/postava_hrac.glb"


func _pick_clip(speed: float) -> String:
	var player := _carrier as Player
	var mode := player.current_mode if player != null else Stamina.Mode.WALK
	return Loco.clip_for_player(speed, mode, tune_anim_idle_threshold, tune_run_clip_min)


func _ref_speed(clip: String) -> float:
	return Loco.ref_speed_player(clip)


## Chůze a plížení pozpátku (pravidlo 63).
func _backwards() -> bool:
	var player := _carrier as Player
	return player != null and player.backpedaling
