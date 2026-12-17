class_name SpreadSim
extends RefCounted
## Společný tik šíření: model zón + fronta (0.0.9a). Používá ho SpreadDirector ve hře i simulace
## mimo hru (`game/tools/sim_spread.gd`), takže pravidla se nerozjedou.

const Model := preload("res://scripts/spread/spread_model.gd")
const Front := preload("res://scripts/spread/front_logic.gd")


## Jeden tik. Vrátí události `{type: state | front_started | front_entered | front_done, ...}`.
## Fronta vznikne, když padne zdroj (pravidlo 28), a v pilotu je jen jedna (pravidlo 29).
static func tick(model: Dictionary, graph: Dictionary, dt: float, params: Dictionary) -> Array:
	var events: Array = []
	for e: Dictionary in Model.step(model, graph, dt, params):
		events.append({"type": "state", "zone": e["zone"], "state": e["state"]})
		if e["zone"] == model["source"] and e["state"] == Model.ZoneState.FALLEN and model["front"].is_empty():
			model["front"] = Front.new_front(graph, model["source"], params)
	if not model["front"].is_empty():
		for e: Dictionary in Front.step(model["front"], model, graph, dt, params):
			if e["type"] == "entered":
				events.append({"type": "front_entered", "zone": e["to"]})
				events.append({"type": "state", "zone": e["to"], "state": Model.ZoneState.FALLEN})
			else:
				events.append({"type": "front_" + String(e["type"]), "from": e["from"], "to": e["to"]})
	return events


## Celý běh headless: vrací `{events: [{t, …}], model}` po `minutes` minutách.
static func run(graph: Dictionary, seed_value: int, start_zone: StringName, params: Dictionary,
		minutes: float, source: StringName = &"", home_zone: StringName = &"") -> Dictionary:
	var model := Model.new_model(graph, seed_value, start_zone, params, source, home_zone)
	var dt: float = float(params["tune_spread_tick_s"])
	var log: Array = []
	var steps: int = int(minutes * 60.0 / dt)
	for i in steps:
		for e: Dictionary in tick(model, graph, dt, params):
			e["t"] = model["t"]
			log.append(e)
	return {"events": log, "model": model}
