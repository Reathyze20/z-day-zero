extends RefCounted
## Výběr animačního klipu a tempa přehrávání podle skutečné vodorovné rychlosti postavy.
## Čistá logika bez scény (viz docs/design/postavy.md, pravidla 13 a 14).

const Stamina := preload("res://scripts/player/stamina.gd")

## Referenční rychlosti klipů (m/s): při této rychlosti se klip přehrává tempem 1.
## Musí odpovídat výchozím rychlostem v player.gd a zombie.gd (hlídá test).
const REF_PLAYER_SNEAK: float = 1.6
const REF_PLAYER_WALK: float = 3.5
const REF_PLAYER_RUN: float = 6.5
const REF_ZOMBIE_SHAMBLE: float = 2.2
const REF_ZOMBIE_RUN: float = 6.0

## Převzaté klipy z Tripa (retarget na `zdz_rig`) končí na `_tripo`, rychlost mají v metadatech glb.
const TRIPO_SUFFIX := "_tripo"
const SPEED_EXTRAS_PREFIX := "zdz_speed_"
const CLIP_TRIPO_WALK := "walk_tripo"
const CLIP_TRIPO_RUN := "run_tripo"
## Zdroj pohybových klipů zombie (`tune_anim_source`): procedurální z generátoru, nebo Tripo.
const SOURCE_PROCEDURAL: int = 0
const SOURCE_TRIPO: int = 1


## Klip hráče: pod prahem `idle`, jinak podle režimu pohybu.
static func clip_for_player(speed: float, mode: Stamina.Mode, idle_threshold: float) -> String:
	if speed < idle_threshold:
		return "idle"
	match mode:
		Stamina.Mode.SNEAK:
			return "sneak"
		Stamina.Mode.SPRINT:
			return "run"
		Stamina.Mode.WALK:
			return "walk"
	# Režim IDLE, ale postava ještě dojíždí: nejbližší je chůze.
	return "walk"


## Klip zombie jen podle rychlosti: `idle` / `shamble` / `run`.
static func clip_for_zombie(speed: float, idle_threshold: float, run_threshold: float) -> String:
	if speed < idle_threshold:
		return "idle"
	if speed < run_threshold:
		return "shamble"
	return "run"


## Klip zombie podle zdroje animací. Zdroj Tripo: pod `tripo_run_threshold` chůze `walk_tripo`,
## pod `tripo_max_speed` klus `run_tripo`, výš procedurální (Tripo nemá sprint). Klip, který není
## v `tripo_speeds` (model ho nemá), se tiše nahradí procedurálním, stejně jako zdroj 0.
static func clip_for_zombie_source(speed: float, source: int, tripo_speeds: Dictionary, idle_threshold: float,
		run_threshold: float, tripo_run_threshold: float, tripo_max_speed: float) -> String:
	var procedural := clip_for_zombie(speed, idle_threshold, run_threshold)
	if source != SOURCE_TRIPO or speed < idle_threshold or speed >= tripo_max_speed:
		return procedural
	var clip := CLIP_TRIPO_WALK if speed < tripo_run_threshold else CLIP_TRIPO_RUN
	return clip if tripo_speeds.has(clip) else procedural


## Referenční rychlost klipu hráče (0 pro `idle`).
static func ref_speed_player(clip: String) -> float:
	match clip:
		"sneak":
			return REF_PLAYER_SNEAK
		"walk":
			return REF_PLAYER_WALK
		"run":
			return REF_PLAYER_RUN
	return 0.0


## Referenční rychlost klipu zombie (0 pro `idle`).
static func ref_speed_zombie(clip: String) -> float:
	match clip:
		"shamble":
			return REF_ZOMBIE_SHAMBLE
		"run":
			return REF_ZOMBIE_RUN
	return 0.0


## Rychlosti klipů `*_tripo` (m/s) z metadat modelu: build je zapíše do extras glb jako
## `zdz_speed_<klip>` a Godot je načte do metadata `extras`. Jediné místo, odkud se rychlost
## Tripo klipu bere (žádná konstanta v kódu). Bere jen klipy, které model má, s rychlostí > 0.
static func tripo_speeds(extras: Dictionary, clips: PackedStringArray) -> Dictionary:
	var result := {}
	for clip in clips:
		if not clip.ends_with(TRIPO_SUFFIX):
			continue
		var value: Variant = extras.get(SPEED_EXTRAS_PREFIX + clip, 0.0)
		if (value is float or value is int) and float(value) > 0.0:
			result[clip] = float(value)
	return result


## Referenční rychlost klipu zombie včetně Tripo klipů: `*_tripo` z metadat modelu
## (`tripo_speeds`), ostatní podle `ref_speed_zombie`.
static func ref_speed_zombie_clip(clip: String, tripo_speeds: Dictionary) -> float:
	if tripo_speeds.has(clip):
		return float(tripo_speeds[clip])
	return ref_speed_zombie(clip)


## Strop tempa klipu zombie: Tripo klip, který model má, smí `tripo_max_scale` (krátký klus
## z Tripa pokrývá i honičku pomalých typů), ostatní klipy `max_scale`.
static func max_scale_for_zombie_clip(clip: String, tripo_speeds: Dictionary, max_scale: float,
		tripo_max_scale: float) -> float:
	return tripo_max_scale if tripo_speeds.has(clip) else max_scale


## Tempo přehrávání = rychlost / referenční rychlost, ořezané. Při ref_speed <= 0 vrací 1.
static func play_scale(speed: float, ref_speed: float, min_scale: float, max_scale: float) -> float:
	if ref_speed <= 0.0:
		return 1.0
	return clampf(speed / ref_speed, min_scale, max_scale)
