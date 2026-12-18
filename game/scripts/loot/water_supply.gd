extends RefCounted
## Zdroj pitné vody (pravidlo 29 z 0.0.6, od 0.0.9b stav zóny). Jediný zdroj pravdy „teče kohoutek?“.
## Čte `UtilityState` (patro vyschne dřív než přízemí). Scéna bez šíření (aréna) nemá model, tam rozhoduje
## jeden příznak `forced`: true = teče vždy, false = neteče.

const Util := preload("res://scripts/spread/utility_state.gd")


## Teče voda v patře `floor_index` zóny `zone_id` v čase `run_time` (s od začátku běhu)? `ctx` = `{model, graph, params}`
## ze `UtilityDirector`; bez něj (nebo bez zóny) platí `forced`.
static func is_on(zone_id: StringName, floor_index: int, run_time: float, ctx: Dictionary = {},
		forced: bool = true) -> bool:
	if ctx.is_empty() or not (ctx["model"]["state"] as Dictionary).has(zone_id):
		return forced
	return Util.water_on(ctx["model"], ctx["graph"], zone_id, floor_index, ctx["params"], run_time)
