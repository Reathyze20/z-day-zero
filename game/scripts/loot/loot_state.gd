extends RefCounted
## Stav kontejnerů (0.0.6, pravidlo „Háčky“): id → {state, items}. Žije v paměti, 0.0.5a/b ho zařadí do
## rozdílového stavu budovy. Statický, ať přežije smazání interiéru (uzlu).

enum State { CLOSED, SEARCHED }

static var _states: Dictionary = {}


static func reset() -> void:
	_states.clear()


static func state_of(container_id: String) -> int:
	return int((_states.get(container_id, {}) as Dictionary).get("state", State.CLOSED))


## Zapíše stav a vysypané předměty (id záznamů). Vrací true, když se stav změnil.
static func set_state(container_id: String, state: int, items: Array = []) -> bool:
	var changed := state_of(container_id) != state
	_states[container_id] = {"state": state, "items": items.duplicate()}
	return changed


static func items_of(container_id: String) -> Array:
	return ((_states.get(container_id, {}) as Dictionary).get("items", []) as Array).duplicate()


static func searched_count() -> int:
	var n := 0
	for id: String in _states:
		if int(_states[id]["state"]) == State.SEARCHED:
			n += 1
	return n
