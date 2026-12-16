class_name ZombieVisual
extends CharacterVisual
## Vizuál zombie: klip jen podle rychlosti (idle / shamble / run). Stavy SEARCH a ATTACK
## nemají vlastní klip, zombie v nich stojí, takže se přehrává `idle`.

@export_range(2.3, 4.4, 0.05) var tune_zombie_run_threshold: float = 3.0


func _init() -> void:
	model_path = "res://assets/models/zombie_zakladni.glb"
	# Procházení 0.0.3b: tempo 0,7-1,3 m/s je pod polovinou ref. rychlosti shamble (2,2),
	# s ořezem 0,5 by se proměnlivé tempo na klipu ztratilo.
	tune_anim_min_scale = 0.3


func _pick_clip(speed: float) -> String:
	return Loco.clip_for_zombie(speed, tune_anim_idle_threshold, tune_zombie_run_threshold)


func _ref_speed(clip: String) -> float:
	return Loco.ref_speed_zombie(clip)
