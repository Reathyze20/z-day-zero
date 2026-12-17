extends SceneTree
## Smoke tlačení nábytku (0.0.7 Domov, pravidlo 16; spouští ho tools/smoke_test.py, není unit test):
## skříň 60 kg se tlačí kinematicky (`Pushable.push_by`) proti zdi rovně, šikmo a jedním velkým krokem
## a proti stojící zombii. Nikdy neprojde zdí, po zdi se jen svézt smí, zombii nepostrčí.
## Konec „[push] OK“, jinak „[push] FAIL …“ a kód 1.
##   godot --headless --fixed-fps 60 --path game -s res://tests/push_smoke.gd

const PUSHABLE := "res://scenes/building/pushable.tscn"
const WALL_Z: float = -2.0
const WALL_T: float = 0.1

var _world: Node3D
var _cab: Node3D
var _zombie: CharacterBody3D
var _frame: int = 0
var _phase: int = 0
var _fails: PackedStringArray = []
var _max_cross: float = -INF


func _initialize() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	_box(Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), 1)
	# Tenká zeď (10 cm) podél x v z = WALL_Z, ve vrstvě světa a zdí jako stěny interiérů.
	_box(Vector3(0.0, 1.5, WALL_Z), Vector3(20.0, 3.0, WALL_T), 1 | 2)
	_cab = (load(PUSHABLE) as PackedScene).instantiate() as Node3D
	_world.add_child(_cab)
	_cab.position = Vector3(0.0, 0.0, 0.0)
	_zombie = CharacterBody3D.new()
	_zombie.collision_layer = 4
	_zombie.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	_zombie.add_child(cs)
	_world.add_child(_zombie)
	_zombie.position = Vector3(4.0, 0.0, 0.5)


func _box(pos: Vector3, size: Vector3, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	_world.add_child(body)
	body.position = pos


## Jak daleko za líc zdi (k −z) sahá zadní hrana skříně; > 0 = prošla zdí.
func _cross() -> float:
	var half: Vector2 = _cab.call("half_extents")
	return (WALL_Z + WALL_T * 0.5) - (_cab.global_position.z - half.y)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	match _phase:
		0:
			# Rovně do zdi rychlostí 3 m/s (nad nejvyšší rychlostí tlačení).
			_cab.call("push_by", Vector3(0.0, 0.0, -0.05))
			_max_cross = maxf(_max_cross, _cross())
			if _frame > 120:
				_check(_max_cross <= 0.01, "rovně: neprošla zdí (přesah %.3f m)" % _max_cross)
				_check(_max_cross >= -0.05, "rovně: dojela ke zdi (mezera %.3f m)" % -_max_cross)
				_phase = 1
				_frame = 3
		1:
			# Šikmo: po zdi se sveze do strany, zdí neprojde.
			var x0 := _cab.global_position.x
			for i in 40:
				_cab.call("push_by", Vector3(0.03, 0.0, -0.03))
				_max_cross = maxf(_max_cross, _cross())
			_check(_max_cross <= 0.01, "šikmo: neprošla zdí (přesah %.3f m)" % _max_cross)
			_check(_cab.global_position.x - x0 > 0.5, "šikmo: svezla se po zdi (%.2f m)" % (
				_cab.global_position.x - x0))
			# Jeden velký krok 1 m přes tenkou zeď (tunelování).
			_cab.call("push_by", Vector3(0.0, 0.0, -1.0))
			_max_cross = maxf(_max_cross, _cross())
			_check(_max_cross <= 0.01, "velký krok: neprošla zdí (přesah %.3f m)" % _max_cross)
			# Ke stojící zombii: zastaví se, zombie zůstane na místě.
			_cab.global_position = Vector3(0.0, 0.0, 0.5)
			_phase = 2
			_frame = 3
		2:
			var zp := _zombie.global_position
			_cab.call("push_by", Vector3(0.05, 0.0, 0.0))
			if _frame > 120:
				var half: Vector2 = _cab.call("half_extents")
				var gap := (_zombie.global_position.x - 0.3) - (_cab.global_position.x + half.x)
				_check(gap >= -0.01, "zombie: skříň ji nepřekryla (mezera %.3f m)" % gap)
				_check(_zombie.global_position.distance_to(Vector3(4.0, 0.0, 0.5)) < 0.001,
					"zombie: nepostrčená (%s)" % zp)
				_check(_cab.global_position.x > 2.0, "zombie: skříň k ní dojela (x %.2f)" % _cab.global_position.x)
				_finish()
				return true
	return false


func _check(ok: bool, what: String) -> void:
	print("[push] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails.append(what)


func _finish() -> void:
	if _fails.is_empty():
		print("[push] OK")
		quit(0)
	else:
		print("[push] FAIL %d" % _fails.size())
		quit(1)
