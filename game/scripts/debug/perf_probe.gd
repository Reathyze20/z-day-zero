extends RefCounted
## Měření po úsecích (BUG-37): součet mikrosekund a počet volání podle jména úseku. Ve hře vypnuté
## (`on` = false, úsek stojí jen kontrolu příznaku); zapíná ho měření výkonu `tests/spread_perf.gd`.

static var on: bool = false
static var _sum: Dictionary = {}
static var _count: Dictionary = {}
static var _max: Dictionary = {}


## Čas pro začátek úseku (0 při vypnutém měření).
static func now() -> int:
	return Time.get_ticks_usec() if on else 0


## Připíše úsek `section` od `since_us` do teď.
static func add(section: StringName, since_us: int) -> void:
	if not on:
		return
	var us := Time.get_ticks_usec() - since_us
	_sum[section] = int(_sum.get(section, 0)) + us
	_count[section] = int(_count.get(section, 0)) + 1
	_max[section] = maxi(int(_max.get(section, 0)), us)


static func reset() -> void:
	_sum.clear()
	_count.clear()
	_max.clear()


## {úsek: {"us": součet µs, "n": počet volání, "max": nejdelší volání µs}}.
static func totals() -> Dictionary:
	var out := {}
	for k: StringName in _sum.keys():
		out[k] = {"us": int(_sum[k]), "n": int(_count[k]), "max": int(_max[k])}
	return out
