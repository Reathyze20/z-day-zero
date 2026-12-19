extends RefCounted
## Záznam událostí Živého světa (0.0.11, zivy_svet.md F a G) pro `RunRecorder`: sluch po průchodech,
## podráždění, strhnutí, pády, zakopnutí a odstrčení. Vyjmuto ze záznamníku, ať nepřeroste limit
## souboru (docs/architektura.md §2). Další události Živého světa (alarm, pes) patří sem.

const RunRecord := preload("res://scripts/debug/run_record.gd")
## Pilot ve městě (0.0.12, pravidlo 28) se napojí odsud, ať `run_recorder.gd` nepřeroste limit (§2).
const CityRecord := preload("res://scenes/debug/run_recorder_city.gd")


## Napojí `callback` na `sig` a odpojí ho, až `rec` opustí strom (BUG-45). Lambda ze statické funkce
## nemá vlastníka, takže by po F4 zůstala viset na autoloadu `Events` a volala uvolněný záznamník.
static func link(rec: Node, sig: Signal, callback: Callable) -> void:
	sig.connect(callback)
	var unlink := func() -> void:
		if sig.is_connected(callback):
			sig.disconnect(callback)
	rec.tree_exiting.connect(unlink, CONNECT_ONE_SHOT)


## Napojí události Živého světa na zápis do záznamu `rec`.
static func connect_events(rec: RunRecorder) -> void:
	# Sluch po průchodech (zivy_svet 37, 39): hluk průchodem a opakované hledání nedosažitelného cíle.
	link(rec, Events.noise_via_passage, func(z: Node3D, pid: String, graph_len: float, air: float) -> void:
		rec.write_event("noise_via_passage", {"zid": rec.zombie_id(z), "id": pid, "len": RunRecord.r2(graph_len),
			"air": RunRecord.r2(air)}))
	link(rec, Events.zombie_unreachable_repeated, func(z: Node3D, at: Vector3) -> void:
		rec.write_event("unreach_repeat", {"zid": rec.zombie_id(z), "x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)}))
	# Podráždění a strhnutí (zivy_svet F): vzestup úrovně se zdrojem, kdo koho strhl a z jaké dálky.
	link(rec, Events.zombie_irritated, func(zombie: Node3D, level: int, source_kind: StringName) -> void:
		rec.write_event("irritated", {"zid": rec.zombie_id(zombie), "level": level, "src": String(source_kind)}))
	link(rec, Events.zombie_pulled, func(zombie: Node3D, by: Node3D, distance: float) -> void:
		rec.write_event("pulled", {"zid": rec.zombie_id(zombie), "by": rec.zombie_id(by), "dist": RunRecord.r2(distance)}))
	# Živý svět, tělo (0.0.11, pravidlo 33): pád o zeď / zakopnutím, zakopnutí o ležící, odstrčení.
	link(rec, Events.zombie_fell, func(zombie: Node3D, cause: StringName, info: Dictionary) -> void:
		rec.write_event("zombie_fell", {"zid": rec.zombie_id(zombie), "cause": String(cause),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z),
			"speed": RunRecord.r2(float(info.get("speed", 0.0))), "turn": RunRecord.r2(float(info.get("turn", 0.0))),
			"crowd": int(info.get("crowd", 0)), "in_view": bool(info.get("in_view", false))}))
	link(rec, Events.zombie_body_tripped, func(zombie: Node3D, over: Node3D, fell: bool) -> void:
		rec.write_event("zombie_tripped", {"zid": rec.zombie_id(zombie), "over": rec.zombie_id(over), "fell": fell,
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))
	link(rec, Events.alarm_started, func(at: Vector3) -> void:
		rec.write_event("alarm_started", {"x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)}))
	link(rec, Events.dog_barked, func(at: Vector3, series: int) -> void:
		rec.write_event("dog_barked", {"x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z), "series": series}))
	link(rec, Events.zombie_shoved, func(zombie: Node3D, by: Node3D) -> void:
		rec.write_event("zombie_shoved", {"zid": rec.zombie_id(zombie), "by": rec.zombie_id(by),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))
	CityRecord.connect_events(rec)
