extends SceneTree
## Smoke přelezitelného plotu na hřišti (Tělo a útěk, pravidla 22–31; není unit test, runner ho
## nespouští). Zapne F3, postaví zombie před nízký plot a hráče za něj, zombie ho honí přes plot
## (má přelézt a se šancí 1 spadnout), pak hráč plot přeskočí. Konec „[fence] OK“, jinak „[fence] FAIL …“ a kód 1.
##   godot --headless --fixed-fps 60 --path game -s res://tests/fence_smoke.gd

const FENCE := Vector3(3.0, 0.0, 1.5)

var _scene: Node
var _player: Node3D
var _zombie: Node3D
var _t: float = 0.0
var _phase: int = 0
var _climbs: int = 0
var _falls: int = 0
var _vaults: int = 0
var _failed: PackedStringArray = []


func _initialize() -> void:
	# Hřiště (do 0.0.11 hlavní scéna; od 0.0.12 je hlavní scénou pilot ve městě).
	_scene = (load("res://scenes/level/playground.tscn") as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_smoke")
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	var events := root.get_node("Events")
	events.connect("zombie_climbed", func(_z: Node3D, fell: bool) -> void:
		_climbs += 1
		_falls += int(fell))
	events.connect("player_vaulted", func(_p: Node3D, _tired: bool) -> void: _vaults += 1)


func _physics_process(delta: float) -> bool:
	_t += delta
	if _phase == 0:
		var zombies: Array = _scene.get_node("Playground").get("zombies")
		# Navigační mapa se po startu synchronizuje pár snímků; dřív by cesta vyšla prázdná.
		if zombies.is_empty() or _t < 0.5:
			return false
		var ev := InputEventAction.new()
		ev.action = "debug_overlay"
		ev.pressed = true
		Input.parse_input_event(ev)
		for i in zombies.size():
			var z := zombies[i] as Node3D
			if i == 0:
				_zombie = z
			else:
				z.set("active", false)
				z.global_position = Vector3(-12.0 + i, 0.1, 12.0)
		_player.call("reset_to", FENCE + Vector3(0.5, 0.1, 3.0))
		_zombie.global_position = FENCE + Vector3(0.3, 0.1, -3.0)
		# Pád po přelezení jistě (pravidlo 24), ať smoke projde i větev ležení.
		_zombie.set("tune_climb_fall_chance", 1.0)
		_zombie.call("start_chase", _player)
		_phase = 1
		_t = 0.0
	elif _phase == 1:
		if _t > 0.0 and int(_t / delta) % 15 == 0:
			print("[fence] %.2f s zombie %s stav %d leze %s výpad %d" % [_t, _zombie.global_position.snappedf(0.01),
				int(_zombie.get("state")), _zombie.call("is_climbing"), int(_zombie.call("burst_phase"))])
		if _climbs > 0 or _t > 6.0:
			_check(_climbs > 0, "zombie plot nepřelezla (z = %.2f)" % _zombie.global_position.z)
			_check(_zombie.global_position.z > FENCE.z, "zombie je za plotem")
			_check(_falls == 1 and bool(_zombie.call("is_down")), "zombie po přelezení v CHASE nespadla")
			_check(absf(float(_zombie.call("down_time_left")) - 0.25 - 1.0) < 0.1,
				"ležení po pádu %.2f s" % float(_zombie.call("down_time_left")))
			_zombie.set("active", false)
			_zombie.global_position = Vector3(12.0, 0.1, -12.0)
			_player.call("reset_to", FENCE + Vector3(-0.5, 0.1, -0.8))
			_player.call("_start_vault", _scene.get_tree().get_first_node_in_group("vaultable"))
			_phase = 2
			_t = 0.0
	elif _phase == 2:
		if _t > 1.0:
			_check(_vaults == 1, "přeskok nezačal")
			_check(_player.global_position.z > FENCE.z + 0.3, "hráč není za plotem (z = %.2f)" % _player.global_position.z)
			print("[fence] hráč po přeskoku %s" % _player.global_position.snappedf(0.01))
			if _failed.is_empty():
				print("[fence] OK (přelezení %d, pády %d, přeskoky %d)" % [_climbs, _falls, _vaults])
				quit(0)
			else:
				printerr("[fence] FAIL " + "; ".join(_failed))
				quit(1)
			return true
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed.append(what)
