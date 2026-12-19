extends RefCounted
## Záznam pilotu ve městě (0.0.12 pilot_ve_meste.md, pravidlo 28) pro `RunRecorder`: vstupy do budov
## (`building_visit`: id, domov, první návštěva) a honičky, které skončily ztrátou stopy, když byl hráč
## v budově (`chase_end_inside`). Počty pro souhrn běhu se z událostí sečtou. Stav se drží v slovníku,
## logika je ve statických funkcích s testem (`test_run_recorder_city.gd`).

const Brain := preload("res://scripts/zombie/zombie_brain.gd")


## Prázdný stav: `inside` = id hráče → id budovy, ve které je; `seen` = id navštívených budov.
static func new_state() -> Dictionary:
	return {"inside": {}, "seen": {}}


## Změna místnosti hráče `pid` (`Events.player_room_changed`, patro < 0 = venku). Vrátí událost vstupu
## {id, home, first}, nebo {} (odchod ven, jiná místnost téže budovy).
static func visit_event(state: Dictionary, pid: int, building_id: String, floor_index: int, home_id: String) -> Dictionary:
	var inside: Dictionary = state["inside"]
	if floor_index < 0 or building_id == "":
		inside.erase(pid)
		return {}
	if String(inside.get(pid, "")) == building_id:
		return {}
	inside[pid] = building_id
	var seen: Dictionary = state["seen"]
	var first := not seen.has(building_id)
	seen[building_id] = true
	return {"id": building_id, "home": building_id == home_id, "first": first}


## Zombie opustila honičku (`Events.zombie_state_changed`): ztratila stopu a nějaký hráč je v budově?
## Vrátí {id budovy}, nebo {}.
static func chase_end_event(state: Dictionary, old_state: int, reason: int) -> Dictionary:
	if old_state != Brain.State.CHASE or reason != Brain.Reason.LOST:
		return {}
	var inside: Dictionary = state["inside"]
	if inside.is_empty():
		return {}
	return {"id": String(inside.values()[0])}


## Id budovy domova z uzlu `safe_home` (meta `building_id`, ve městě), jinak "".
static func home_building_id(rec: Node) -> String:
	var home := rec.get_tree().get_first_node_in_group("safe_home")
	return String(home.get_meta("building_id", "")) if home != null else ""


## Napojí `callback` na `sig` a odpojí ho, až `rec` opustí strom (jako `run_recorder_live_world.gd`, BUG-45;
## vlastní kopie, ať se oba pomocníci nenačítají navzájem).
static func _link(rec: Node, sig: Signal, callback: Callable) -> void:
	sig.connect(callback)
	var unlink := func() -> void:
		if sig.is_connected(callback):
			sig.disconnect(callback)
	rec.tree_exiting.connect(unlink, CONNECT_ONE_SHOT)


## Napojí události pilotu ve městě na zápis do záznamu `rec`.
static func connect_events(rec: RunRecorder) -> void:
	var state := new_state()
	_link(rec, Events.attempt_started, func(_index: int, _quick: bool) -> void:
		state.merge(new_state(), true))
	_link(rec, Events.player_room_changed,
		func(player: Node3D, building_id: String, floor_index: int, _room_id: String) -> void:
			var e := visit_event(state, player.get_instance_id(), building_id, floor_index, home_building_id(rec))
			if not e.is_empty():
				rec.write_event("building_visit", e))
	_link(rec, Events.zombie_state_changed,
		func(zombie: Node3D, old_state: int, new_state_: int, reason: int) -> void:
			var e := chase_end_event(state, old_state, reason)
			if not e.is_empty():
				e["zid"] = rec.zombie_id(zombie)
				e["to"] = Brain.State.keys()[new_state_]
				rec.write_event("chase_end_inside", e))
