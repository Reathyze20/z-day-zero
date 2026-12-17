class_name PlayerGrapple
extends Node
## Rvačka při chycení (0.0.3e+, docs/design/rvacka_pri_chyceni.md). Dítě hráče `Grapple`, vzniká
## v `Player._ready` (co-op: každý hráč má svou). Nese všechna laditelná čísla rvačky, i náklon
## a vyproštění zombie (jeden řádek F1 a jeden prefix presetu `Grapple.*`, log 2026-12-17).
## Čistá logika je `scripts/player/grapple_logic.gd`; tady je napojení: stisky z `Melee`
## (LMB rána, RMB vytrhávání), výdrž hráče, hluk, rány zombii, konec rvačky, zranění a smrt,
## greybox kruh na zemi a nápis.

const Logic := preload("res://scripts/player/grapple_logic.gd")
const NB := preload("res://scripts/neighbour/neighbour_brain.gd")
const Buf := preload("res://scripts/player/input_buffer.gd")
const StaminaRing := preload("res://scenes/player/stamina_ring.gd")
const PickupItem := preload("res://scenes/items/pickup_item.gd")

## Pravidla 3 a 4: odpočet kousnutí, náklon a přiblížení zombie během něj.
@export_range(1.0, 2.0, 0.05) var tune_bite_time: float = 1.4
@export_range(10.0, 45.0, 1.0) var tune_bite_lean: float = 30.0
@export_range(0.0, 0.5, 0.01) var tune_bite_approach: float = 0.3
## Pravidla 7 až 10: vytržení (RMB) z plného sevření odpočatý / vyběhaný, s; cena za 100 % sevření.
@export_range(0.4, 1.0, 0.05) var tune_breakout_time: float = 0.6
@export_range(1.2, 2.5, 0.05) var tune_breakout_tired_time: float = 1.6
@export_range(20.0, 60.0, 1.0) var tune_breakout_stamina: float = 35.0
## Pravidla 11 až 14: rána zblízka (LMB): interval, ubrané sevření (% + % × ostrost), výdrž, poškození.
@export_range(0.2, 0.5, 0.01) var tune_grab_hit_interval: float = 0.3
@export_range(20.0, 50.0, 1.0) var tune_grab_hit_base: float = 35.0
@export_range(0.0, 60.0, 1.0) var tune_grab_hit_sharp: float = 35.0
@export_range(0.0, 15.0, 0.5) var tune_grab_hit_stamina: float = 5.0
@export_range(0.0, 1.0, 0.05) var tune_grab_hit_damage_scale: float = 1.0
## Pravidlo 16: hluk rvačky (m) a jeho interval (s).
@export_range(8.0, 18.0, 0.5) var tune_grab_noise: float = 12.0
@export_range(0.3, 1.0, 0.05) var tune_grab_noise_interval: float = 0.5
## Pravidlo 18: vyproštění – odhoz zombie (m), její vrávorání (s), vzpamatování hráče (s).
@export_range(0.8, 2.5, 0.05) var tune_breakfree_knockback: float = 1.5
@export_range(0.6, 2.0, 0.05) var tune_breakfree_stagger: float = 1.2
@export_range(0.0, 0.6, 0.05) var tune_breakfree_recover: float = 0.3
## Pravidla 20 a 21: omámení zombie po ráně (s), zraněný hráč (rychlost ×, hluk kroků a přeskoku ×).
@export_range(0.5, 3.0, 0.1) var tune_post_wound_daze: float = 1.5
@export_range(0.8, 1.0, 0.01) var tune_wounded_speed_mult: float = 0.9
@export_range(1.0, 1.6, 0.05) var tune_wounded_noise_mult: float = 1.3

## Pravidlo 20: o kolik zombie po ráně couvne, m.
const WOUND_BACKOFF: float = 0.5
## Pravidlo 22: o kolik se zraněný při kroku na jednu stranu sníží, m, a délka dvojkroku, m.
const LIMP_DROP: float = 0.03
const LIMP_STRIDE: float = 1.4
## Pravidlo 25: jak dlouho visí nápis výsledku, s.
const RESULT_TEXT_TIME: float = 1.0
## Pravidlo 22: barva `krev` z art/palette/palette.json (hra paletu za běhu nečte).
const WOUND_COLOR := Color("#6e1a17")
## Kruh rvačky na zemi (pravidlo 5): vnější prstenec = odpočet (vně oblouku výdrže 0,62 m),
## vnitřní = sevření.
const BITE_RING_RADIUS: float = 0.85
const GRIP_RING_RADIUS: float = 0.42
const RING_WIDTH: float = 0.09
const RING_HEIGHT: float = 0.02
const BITE_COLOR := Color(0.95, 0.2, 0.15, 0.85)
const GRIP_COLOR := Color(1.0, 0.8, 0.3, 0.85)

## Zraněný hráč (pravidlo 20), do `reset`.
var wounded: bool = false
## Mrtvý hráč (pravidla 17 a 23), do `reset`.
var dead: bool = false
## Zombie, se kterou rvačka běží (null = žádná).
var zombie: Node3D = null
## Výsledek poslední rvačky (`NeighbourBrain.Outcome`, RUNNING = zatím žádná) a kolik rvaček proběhlo
## od resetu. Čte bot (`tests/bot_runner.gd`, krok `grapple`).
var last_outcome: int = NB.Outcome.RUNNING
var finished_count: int = 0

var _player: Player
var _state: Dictionary = {}
var _recover_left: float = 0.0
## Záznam běžící rvačky (pravidlo 28), doplní se na konci.
var _info: Dictionary = {}
var _limp_phase: float = 0.0
var _result_text: String = ""
var _result_left: float = 0.0
var _hud: Label
var _ring: Node3D
var _bite_mesh: ImmediateMesh
var _grip_mesh: ImmediateMesh
var _wound_box: MeshInstance3D


func _ready() -> void:
	add_to_group("tunable")
	_player = get_parent() as Player
	# Po `Melee` (−10, předá stisky), před hráčem a zombiemi (0).
	process_physics_priority = -5
	_build_hud()
	_build_ring()
	_build_wound_box()


## Parametry čisté logiky z `tune_*`.
func params() -> Dictionary:
	return Logic.params(tune_bite_time, tune_breakout_time, tune_breakout_tired_time, tune_breakout_stamina,
		tune_grab_hit_interval, tune_grab_hit_base, tune_grab_hit_sharp, tune_grab_hit_stamina,
		tune_grab_noise_interval)


func is_active() -> bool:
	return zombie != null


## Vzpamatování po vyproštění (pravidlo 18): jen chůze, bez sprintu, úderu a přeskoku.
func is_recovering() -> bool:
	return _recover_left > 0.0


## Násobič rychlostí pohybu (pravidlo 21).
func speed_mult() -> float:
	return tune_wounded_speed_mult if wounded else 1.0


## Násobič hluku kroků a přeskoku (pravidlo 21).
func noise_mult() -> float:
	return tune_wounded_noise_mult if wounded else 1.0


## Sevření 0–1 běžící rvačky (1 bez rvačky). Čte F3 a bot.
func grip() -> float:
	return float(_state["grip"]) if is_active() else 1.0


## Zbývající odpočet kousnutí (s, 0 bez rvačky).
func bite_left() -> float:
	return float(_state["bite_left"]) if is_active() else 0.0


## Zombie `by` hráče chytila (pravidlo 1). Během běžící rvačky je to druhá zombie = smrt (17).
func begin(by: Node3D) -> void:
	if dead:
		return
	if is_active():
		_finish(NB.Outcome.DEAD, by)
		return
	zombie = by
	_state = Logic.start(params())
	_recover_left = 0.0
	_info = {"item": _item_id(), "stamina": float(_player.stamina_state["value"]),
		"near_start": _nearest_other_zombie(), "wounded_before": wounded}
	Events.grapple_started.emit(_player, by)


## RMB v rvačce (pravidlo 7). Volá `Melee`.
func press_breakout() -> void:
	if is_active():
		_state = Logic.press_breakout(_state, float(_player.stamina_state["value"]), params())


## LMB v rvačce (pravidla 11 a 13). S prázdnýma rukama gesto „nejde“. Volá `Melee`.
func press_hit() -> void:
	if not is_active():
		return
	if not _armed():
		if Logic.can_hit(_state, true):
			Events.press_resolved.emit(_player, Buf.Action.ATTACK, Buf.Outcome.DROPPED)
			Events.action_denied.emit(_player, Buf.Action.ATTACK)
		return
	_state = Logic.press_hit(_state, params())


func _physics_process(delta: float) -> void:
	_recover_left = maxf(_recover_left - delta, 0.0)
	_result_left = maxf(_result_left - delta, 0.0)
	if is_active():
		_step(delta)
	_update_limp(delta)
	_update_hud()
	_update_ring()


func _step(delta: float) -> void:
	if not is_instance_valid(zombie) or bool(zombie.get("dead")):
		# Rána zblízka zombii zabila (pravidlo 14), nebo zmizela: vyproštění.
		_finish(NB.Outcome.ESCAPED_GRAB, null)
		return
	if not _armed():
		# Předmět se rozbil: naplánované rány propadnou.
		_state["hit_left"] = -1.0
		_state["hit_queued"] = false
	var p := params()
	_state = Logic.step(_state, delta, Input.is_action_pressed("attack") and _armed(), _sharpness(), p)
	if bool(_state["noise"]):
		Events.noise_emitted.emit(_player.global_position, tune_grab_noise, _player)
	if int(_state["landed"]) > 0 and _player.melee != null:
		var hit: HitInfo = _player.melee.call("grapple_hit", zombie, tune_grab_hit_damage_scale)
		_info["hits"] = int(_info.get("hits", 0)) + 1
		if hit != null and hit.killed:
			_state["result"] = Logic.Result.FREED
	_player.stamina_state = Logic.drain_stamina(_player.stamina_state, float(_state["spent"]), _player.tune_regen_delay)
	match int(_state["result"]):
		Logic.Result.FREED:
			_finish(NB.Outcome.ESCAPED_GRAB, null)
		Logic.Result.BITTEN:
			_finish(NB.Outcome.DEAD if wounded else NB.Outcome.WOUNDED, null)
		_:
			zombie.call("grapple_pose", clampf(1.0 - float(_state["bite_left"]) / maxf(tune_bite_time, 0.01), 0.0, 1.0),
				tune_bite_lean, tune_bite_approach)


## Konec rvačky (pravidla 18 až 23). `killer` = druhá zombie u smrti podle pravidla 17.
func _finish(outcome: int, killer: Node3D) -> void:
	var z := zombie
	_info["outcome"] = NB.Outcome.keys()[outcome]
	_info["method"] = Logic.method_name(_state) if not _state.is_empty() else "none"
	_info["reaction"] = float(_state.get("first_press", -1.0))
	_info["duration"] = float(_state.get("elapsed", 0.0))
	_info["grip"] = float(_state.get("grip", 1.0))
	_info["second_zombie"] = killer != null
	_info["near_end"] = _nearest_other_zombie()
	_info["hits"] = int(_info.get("hits", 0))
	zombie = null
	var alive := is_instance_valid(z) and not bool(z.get("dead"))
	var away := Vector3.ZERO
	if is_instance_valid(z):
		away = z.global_position - _player.global_position
		away.y = 0.0
	match outcome:
		NB.Outcome.ESCAPED_GRAB:
			_recover_left = tune_breakfree_recover
			if alive:
				z.call("grapple_end", away, tune_breakfree_knockback, tune_breakfree_stagger, 0.0)
			_show_result("VYPROSTIL SES")
		NB.Outcome.WOUNDED:
			wounded = true
			_wound_box.visible = true
			if alive:
				z.call("grapple_end", away, WOUND_BACKOFF, 0.0, tune_post_wound_daze)
			_show_result("ZRANĚN")
		NB.Outcome.DEAD:
			_die()
			# Zombie zůstanou nad mrtvým (držení), F4 je resetuje.
	_state = {}
	last_outcome = outcome
	finished_count += 1
	_player.set_stamina_mark(-1.0)
	Events.grapple_ended.emit(_player, z if is_instance_valid(z) else killer, outcome, _info.duplicate())


func _die() -> void:
	dead = true
	_player.die()
	_result_text = "MRTEV – F4 znovu"
	_result_left = INF


## Reset pokusu (F4, `Player.reset_to`): zdravý, živý, bez rvačky.
func reset() -> void:
	zombie = null
	last_outcome = NB.Outcome.RUNNING
	finished_count = 0
	_state = {}
	wounded = false
	dead = false
	_recover_left = 0.0
	_result_left = 0.0
	_limp_phase = 0.0
	if _wound_box != null:
		_wound_box.visible = false


func _show_result(text: String) -> void:
	_result_text = text
	_result_left = RESULT_TEXT_TIME


func _armed() -> bool:
	return _player.melee != null and _player.melee.get("held") != null


func _sharpness() -> float:
	if not _armed():
		return 0.0
	var item: PickupItem = _player.melee.get("held")
	return item.data.sharpness if item.data != null else 0.0


func _item_id() -> String:
	if not _armed():
		return ""
	var item: PickupItem = _player.melee.get("held")
	return String(item.data.id) if item.data != null else "?"


## Vzdálenost nejbližší jiné aktivní živé zombie od hráče (m, −1 = žádná), pravidlo 28.
func _nearest_other_zombie() -> float:
	var best := INF
	for node in get_tree().get_nodes_in_group("zombie"):
		var z := node as Node3D
		if z == null or z == zombie or bool(z.get("dead")) or z.get("active") == false:
			continue
		var d := Vector2(z.global_position.x - _player.global_position.x,
			z.global_position.z - _player.global_position.z).length()
		best = minf(best, d)
	return -1.0 if is_inf(best) else best


# --- Greybox (pravidla 4, 5, 22, 25) -------------------------------------------

## Kulhání zraněného (pravidlo 22): při kroku na jednu stranu kapsle klesne o `LIMP_DROP`.
func _update_limp(delta: float) -> void:
	if not wounded or dead:
		return
	var visual := _player.visual_root()
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	if speed < 0.2 or _player.is_vaulting():
		visual.position.y = 0.0
		return
	_limp_phase = fmod(_limp_phase + TAU * speed * delta / LIMP_STRIDE, TAU)
	visual.position.y = -LIMP_DROP * maxf(0.0, sin(_limp_phase))


func _update_hud() -> void:
	var text := ""
	if is_active():
		if _armed():
			text = "RVAČKA – RMB vytrhnout se / LMB %s" % ("bodnout" if _sharpness() >= 0.5 else "udeřit")
		else:
			text = "RVAČKA – RMB vytrhnout se"
	elif _result_left > 0.0:
		text = _result_text
	_hud.text = text
	_hud.visible = text != ""


func _update_ring() -> void:
	_ring.visible = is_active()
	if not _ring.visible:
		return
	_ring.global_position = _player.global_position + Vector3(0.0, RING_HEIGHT, 0.0)
	var start := float(_player.camera_yaw)
	var bite := clampf(1.0 - float(_state["bite_left"]) / maxf(tune_bite_time, 0.01), 0.0, 1.0)
	_bite_mesh.clear_surfaces()
	if bite > 0.002:
		StaminaRing.add_band(_bite_mesh, start, -bite * TAU, BITE_RING_RADIUS, RING_WIDTH)
	_grip_mesh.clear_surfaces()
	var g := float(_state["grip"])
	if g > 0.002:
		StaminaRing.add_band(_grip_mesh, start, -g * TAU, GRIP_RING_RADIUS, RING_WIDTH)
	# Značka ceny vytržení zbývajícího sevření na oblouku výdrže (pravidlo 6).
	_player.set_stamina_mark(tune_breakout_stamina * g)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GrappleHud"
	add_child(layer)
	_hud = Label.new()
	_hud.name = "GrappleLabel"
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud.add_theme_font_size_override("font_size", 36)
	_hud.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 8)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.offset_top = 260.0
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.visible = false
	layer.add_child(_hud)


func _build_ring() -> void:
	_ring = Node3D.new()
	_ring.name = "GrappleRing"
	_ring.top_level = true
	add_child(_ring)
	_bite_mesh = ImmediateMesh.new()
	_ring.add_child(StaminaRing.make_instance("Bite", _bite_mesh, StaminaRing.make_material(BITE_COLOR)))
	_grip_mesh = ImmediateMesh.new()
	_ring.add_child(StaminaRing.make_instance("Grip", _grip_mesh, StaminaRing.make_material(GRIP_COLOR)))
	_ring.visible = false


## Pravidlo 22: tmavě červený kvádr přes pravé rameno a paži (greybox).
func _build_wound_box() -> void:
	_wound_box = MeshInstance3D.new()
	_wound_box.name = "Wound"
	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.55, 0.24)
	_wound_box.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = WOUND_COLOR
	_wound_box.material_override = material
	_wound_box.position = Vector3(0.33, 1.2, 0.0)
	_wound_box.visible = false
	_player.visual_root().add_child.call_deferred(_wound_box)
