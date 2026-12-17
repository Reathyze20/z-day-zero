extends Node
## Značky pro `spread_perf.gd`: první (`first`) a poslední uzel fyzikálního kroku stromu; rozdíl je čas všech
## skriptů `_physics_process` (úsek `tree_physics`). Zbytek `TIME_PHYSICS_PROCESS` je fyzikální server a navigace.
const Probe := preload("res://scripts/debug/perf_probe.gd")
static var _start: int = 0
var first: bool = true


func _physics_process(_delta: float) -> void:
	if first:
		_start = Probe.now()
	else:
		Probe.add(&"tree_physics", _start)
