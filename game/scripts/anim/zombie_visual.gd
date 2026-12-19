class_name ZombieVisual
extends CharacterVisual
## Vizuál zombie: klip jen podle rychlosti (idle / shamble / run). Stavy SEARCH a ATTACK
## nemají vlastní klip, zombie v nich stojí, takže se přehrává `idle`.
## Zdroj pohybových klipů (`tune_anim_source`): 0 = procedurální z generátoru, 1 = Tripo
## (retarget na `zdz_rig`, chůze `walk_tripo`, klus `run_tripo`). Model bez Tripo klipů
## (zombie_zakladni) hraje i při zdroji 1 tiše procedurální klipy.

@export_range(2.3, 4.4, 0.05) var tune_zombie_run_threshold: float = 3.0
## 0 = procedurální klipy, 1 = Tripo klipy (jen u modelu, který je má). Přepínač pro porovnání v F1.
@export_range(0, 1, 1) var tune_anim_source: int = Loco.SOURCE_TRIPO
## Od této rychlosti (m/s) hraje místo Tripo chůze (0,85 m/s) Tripo klus (1,6 m/s).
## Procházení 0,7-1,3 m/s tak zůstává chůzí.
@export_range(1.0, 2.5, 0.05) var tune_tripo_run_threshold: float = 1.5
## Strop Tripo klipů (m/s): od této rychlosti procedurální klipy (Tripo nemá sprint). 3,5 = honička
## stavbaře (3,0) ještě hraje Tripo klus, jeho výpad (4,0) procedurální `run`. Má zůstat pod
## rychlostí `run_tripo` × `tune_tripo_max_scale` (1,6 × 2,2 = 3,5), jinak nohy kloužou.
@export_range(1.6, 4.4, 0.05) var tune_tripo_max_speed: float = 3.5
## Strop tempa Tripo klipů (procedurální mají `tune_anim_max_scale`): klus `run_tripo` (1,6 m/s)
## v honičce stavbaře 3,0 m/s hraje tempem ~1,9.
@export_range(1.0, 3.0, 0.05) var tune_tripo_max_scale: float = 2.2

## Rychlosti Tripo klipů, které model má (z metadat glb), klip → m/s.
var _tripo_speeds: Dictionary = {}


func _init() -> void:
	model_path = "res://assets/models/zombie_zakladni.glb"
	# Procházení 0.0.3b: tempo 0,7-1,3 m/s je pod polovinou ref. rychlosti shamble (2,2),
	# s ořezem 0,5 by se proměnlivé tempo na klipu ztratilo.
	tune_anim_min_scale = 0.3


func _on_model_loaded() -> void:
	_tripo_speeds = Loco.tripo_speeds(_model_extras(), _anim.get_animation_list())


func _pick_clip(speed: float) -> String:
	return Loco.clip_for_zombie_source(speed, tune_anim_source, _tripo_speeds, tune_anim_idle_threshold,
			tune_zombie_run_threshold, tune_tripo_run_threshold, tune_tripo_max_speed)


func _max_scale(clip: String) -> float:
	return Loco.max_scale_for_zombie_clip(clip, _tripo_speeds, tune_anim_max_scale, tune_tripo_max_scale)


func _ref_speed(clip: String) -> float:
	return Loco.ref_speed_zombie_clip(clip, _tripo_speeds)
