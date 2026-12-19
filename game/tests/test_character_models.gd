extends "res://tests/test_case.gd"
## Kontrola modelů postav (milník 0.0.3a). Dokud .glb neexistují (zástupné kapsle),
## testy nic nehlídají a procházejí; po doručení modelů ověří načtení, klipy a kostru.

const PLAYER_MODEL := "res://assets/models/postava_hrac.glb"
const ZOMBIE_MODEL := "res://assets/models/zombie_zakladni.glb"
## Stavbař zombie z Tripa (ADR 0002, změna 2026-12-18): vlastní klidové pozice kostí, stejná jména.
const STAVBAR_MODEL := "res://assets/models/stavbar_zombie.glb"
const PLAYER_CLIPS: PackedStringArray = ["idle", "sneak", "walk", "run"]
const ZOMBIE_CLIPS: PackedStringArray = ["idle", "shamble", "run"]
const Types := preload("res://scripts/zombie/zombie_types.gd")


func _load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	assert_true(scene != null, "%s se nepodařilo načíst" % path)
	return scene.instantiate() as Node3D if scene != null else null


func _animation_player(model: Node3D) -> AnimationPlayer:
	var found := model.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _check_clips(path: String, clips: PackedStringArray) -> void:
	var model := _load_model(path)
	if model == null:
		return
	var anim := _animation_player(model)
	assert_true(anim != null, "%s: chybí AnimationPlayer" % path)
	if anim != null:
		for clip in clips:
			assert_true(anim.has_animation(clip), "%s: chybí klip %s" % [path, clip])
	model.free()


func _bone_names(model: Node3D) -> PackedStringArray:
	var result := PackedStringArray()
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return result
	var skeleton := found[0] as Skeleton3D
	for i in skeleton.get_bone_count():
		result.append(skeleton.get_bone_name(i))
	result.sort()
	return result


func test_player_model_has_expected_clips() -> void:
	_check_clips(PLAYER_MODEL, PLAYER_CLIPS)


func test_zombie_model_has_expected_clips() -> void:
	_check_clips(ZOMBIE_MODEL, ZOMBIE_CLIPS)


func test_stavbar_model_has_expected_clips() -> void:
	_check_clips(STAVBAR_MODEL, ZOMBIE_CLIPS)


func test_stavbar_shares_skeleton_bone_names() -> void:
	var stavbar := _load_model(STAVBAR_MODEL)
	var zombie := _load_model(ZOMBIE_MODEL)
	if stavbar != null and zombie != null:
		assert_eq(_bone_names(stavbar), _bone_names(zombie), "kostry stavbaře a zombie se liší")
	if stavbar != null:
		stavbar.free()
	if zombie != null:
		zombie.free()


## ZombieVisual se stavbařem: model se načte a hlava jde natočit (kost `head`).
func test_zombie_visual_with_stavbar_finds_head() -> void:
	if not ResourceLoader.exists(STAVBAR_MODEL):
		return
	var carrier := CharacterBody3D.new()
	var visual := ZombieVisual.new()
	visual.model_path = STAVBAR_MODEL
	carrier.add_child(visual)
	visual._ready()
	assert_true(visual.has_model(), "stavbař se načetl")
	assert_true(visual.has_head(), "stavbař má kost head")
	visual.set_head_yaw(0.6)
	carrier.free()


## Procházení 0.0.3b, pravidlo 18: zombie s modelem umí natočit hlavu (kost `head`).
func test_zombie_visual_finds_head_bone_when_model_exists() -> void:
	if not ResourceLoader.exists(ZOMBIE_MODEL):
		return
	var carrier := CharacterBody3D.new()
	var visual := ZombieVisual.new()
	carrier.add_child(visual)
	visual._ready()  # runner běží mimo strom scény, _ready voláme ručně
	assert_true(visual.has_model(), "model se načetl")
	assert_true(visual.has_head(), "kost head je k natočení")
	visual.set_head_yaw(0.6)
	carrier.free()


func test_models_share_skeleton_bone_names() -> void:
	var player := _load_model(PLAYER_MODEL)
	var zombie := _load_model(ZOMBIE_MODEL)
	if player != null and zombie != null:
		var player_bones := _bone_names(player)
		assert_true(not player_bones.is_empty(), "hráč nemá kostru")
		assert_eq(_bone_names(zombie), player_bones, "kostry hráče a zombie se liší")
	if player != null:
		player.free()
	if zombie != null:
		zombie.free()


## Tripo klipy stavbaře (retarget): výchozí zdroj je Tripo, chůze jde na `walk_tripo`
## s rychlostí z metadat glb; zdroj 0 vrátí procedurální klipy.
func test_zombie_visual_with_stavbar_uses_tripo_clips() -> void:
	if not ResourceLoader.exists(STAVBAR_MODEL):
		return
	var carrier := CharacterBody3D.new()
	var visual := ZombieVisual.new()
	visual.model_path = STAVBAR_MODEL
	carrier.add_child(visual)
	visual._ready()
	assert_eq(visual.tune_anim_source, 1, "výchozí zdroj je Tripo")
	assert_eq(visual._pick_clip(1.0), "walk_tripo")
	assert_eq(visual._pick_clip(2.2), "run_tripo")
	assert_eq(visual._pick_clip(4.5), "run")
	assert_almost_eq(visual._ref_speed("walk_tripo"), 0.85, 0.05)
	assert_almost_eq(visual._ref_speed("run_tripo"), 1.6, 0.05)
	visual.tune_anim_source = 0
	assert_eq(visual._pick_clip(1.0), "shamble")
	assert_eq(visual._pick_clip(2.2), "shamble")
	carrier.free()


## Model bez Tripo klipů (zombie_zakladni) se zdrojem Tripo tiše hraje procedurální klipy.
func test_zombie_visual_without_tripo_clips_stays_procedural() -> void:
	if not ResourceLoader.exists(ZOMBIE_MODEL):
		return
	var carrier := CharacterBody3D.new()
	var visual := ZombieVisual.new()
	carrier.add_child(visual)
	visual._ready()
	assert_eq(visual.tune_anim_source, 1)
	assert_eq(visual._pick_clip(1.0), "shamble")
	assert_eq(visual._pick_clip(4.5), "run")
	carrier.free()


## Stavbař (rozhodnutí 2026-12-19): honička 3,0 m/s hraje Tripo klus `run_tripo` tempem ~1,9
## bez ořezu (nohy neklouzou), výpad 4,0 m/s procedurální `run`. Strop Tripa nepřekročí rychlost,
## kterou `run_tripo` při svém stropu tempa ještě pokryje.
func test_stavbar_chase_and_burst_clips() -> void:
	if not ResourceLoader.exists(STAVBAR_MODEL):
		return
	var carrier := CharacterBody3D.new()
	var visual := ZombieVisual.new()
	visual.model_path = STAVBAR_MODEL
	carrier.add_child(visual)
	visual._ready()
	var stavbar: Dictionary = Types.profile(&"stavbar")
	var chase := float(stavbar["chase_speed"])
	var burst := float(stavbar["burst_speed"])
	assert_eq(visual._pick_clip(chase), "run_tripo", "honička stavbaře")
	var ref := visual._ref_speed("run_tripo")
	assert_true(chase / ref <= visual._max_scale("run_tripo"), "tempo honičky %.2f bez ořezu" % (chase / ref))
	assert_true(visual.tune_tripo_max_speed <= ref * visual._max_scale("run_tripo") + 0.0001,
		"strop Tripa %.2f m/s je v dosahu tempa" % visual.tune_tripo_max_speed)
	assert_eq(visual._pick_clip(burst), "run", "výpad stavbaře procedurálně")
	assert_almost_eq(visual._max_scale("run"), visual.tune_anim_max_scale, 0.0001)
	carrier.free()
