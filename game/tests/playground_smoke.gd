extends SceneTree
## Smoke běh hřiště (není to unit test, runner ho nespouští: nezačíná `test_`).
##   godot --headless --fixed-fps 60 --path game -s res://tests/playground_smoke.gd
## Pustí hřiště, hráč stojí. Ověří: zombie je `tune_zombie_count`, stojí aspoň
## `tune_spawn_min_distance` od hráče, prvních `CALM_TIME` s jsou všechny ve WANDER (hráče hned nevidí)
## a během 8 s se každá aspoň kus pohnula. Pak už smí hráče najít (bloudí po celé aréně).
## Pak F4 (`restart(false)`) a Shift+F4 (`restart(true)`): nové a stejné rozestavení.
## Záznam pokusů jde do `user://runs_smoke`. Konec: „[smoke] OK“, jinak „[smoke] FAIL …“ a kód 1.

const DURATION := 8.0
## Za 8 s bloudění se každá zombie posune aspoň o tolik (pauza u startu je do 4,5 s,
## proto se měří nejdelší posun během běhu, ne jen konec), m.
const MIN_MOVE := 0.3
const WANDER := 0
## Jak dlouho od startu musí být všechny zombie ve WANDER, s.
const CALM_TIME := 3.0
const STATE_NAMES: PackedStringArray = ["WANDER", "INVESTIGATE", "CHASE", "SEARCH", "ATTACK"]

var _scene: Node
var _player: Node3D
var _playground: Node
var _t: float = 0.0
var _start: Array[Vector3] = []
var _moved: Array[float] = []
var _failed: PackedStringArray = []
var _done: bool = false


func _initialize() -> void:
	# Hřiště (do 0.0.11 hlavní scéna; od 0.0.12 je hlavní scénou pilot ve městě).
	_scene = (load("res://scenes/level/playground.tscn") as PackedScene).instantiate()
	_scene.get_node("RunRecorder").set("output_dir", "user://runs_smoke")
	root.add_child(_scene)
	current_scene = _scene
	_player = _scene.get_node("Player") as Node3D
	_playground = _scene.get_node("Playground")


## Scéna je připravená (`_ready`) až v prvním kroku, ne v `_initialize`.
func _check_start(zombies: Array) -> void:
	_check(zombies.size() == int(_playground.get("tune_zombie_count")), "počet zombií %d" % zombies.size())
	for z: Node3D in zombies:
		_start.append(z.global_position)
		_moved.append(0.0)
		var d := _flat(z.global_position, _player.global_position)
		_check(d >= float(_playground.get("tune_spawn_min_distance")), "%s jen %.1f m od hráče" % [z.name, d])
		print("[smoke] start %s %s, %.1f m od hráče" % [z.name, z.global_position, d])


func _physics_process(delta: float) -> bool:
	if _done:
		return true
	var zombies: Array = _playground.get("zombies")
	if _start.is_empty():
		_check_start(zombies)
		if zombies.is_empty():
			printerr("[smoke] FAIL žádné zombie")
			quit(1)
			_done = true
			return true
	_t += delta
	for i in zombies.size():
		var zi := zombies[i] as Node3D
		_moved[i] = maxf(_moved[i], _flat(zi.global_position, _start[i]))
		if _t <= CALM_TIME and int(zi.get("state")) != WANDER:
			_check(false, "%s v %.1f s ve stavu %s" % [zi.name, _t, STATE_NAMES[int(zi.get("state"))]])
	if _t < DURATION:
		return false
	for i in zombies.size():
		var z := zombies[i] as Node3D
		_check(_moved[i] >= MIN_MOVE, "%s se nehýbe (%.2f m)" % [z.name, _moved[i]])
		print("[smoke] po %.0f s %s stav %s, posun %.1f m, podstav %s" % [DURATION, z.name,
			STATE_NAMES[int(z.get("state"))], _moved[i], z.call("wander_sub_name")])
	var seed_a: int = _playground.get("layout_seed")
	var pos_a := (zombies[0] as Node3D).global_position
	_playground.call("restart", false)
	var seed_b: int = _playground.get("layout_seed")
	_check(seed_b != seed_a, "F4 dá nové rozestavení")
	var pos_b := (zombies[0] as Node3D).global_position
	_playground.call("restart", true)
	_check(int(_playground.get("layout_seed")) == seed_b, "Shift+F4 drží rozestavení")
	_check((zombies[0] as Node3D).global_position.is_equal_approx(pos_b), "Shift+F4 = stejné místo")
	print("[smoke] F4: %s -> %s, Shift+F4: %s" % [pos_a, pos_b, (zombies[0] as Node3D).global_position])
	_done = true
	if _failed.is_empty():
		print("[smoke] OK")
		quit(0)
	else:
		for f in _failed:
			printerr("[smoke] FAIL %s" % f)
		quit(1)
	return true


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed.append(message)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
