extends RefCounted
## Záznam událostí Živého světa (0.0.11, zivy_svet.md F a G) pro `RunRecorder`: sluch po průchodech,
## podráždění, strhnutí, pády, zakopnutí a odstrčení. Vyjmuto ze záznamníku, ať nepřeroste limit
## souboru (docs/architektura.md §2). Další události Živého světa (alarm, pes) patří sem.

const RunRecord := preload("res://scripts/debug/run_record.gd")


## Napojí události Živého světa na zápis do záznamu `rec`.
static func connect_events(rec: RunRecorder) -> void:
	# Sluch po průchodech (zivy_svet 37, 39): hluk průchodem a opakované hledání nedosažitelného cíle.
	Events.noise_via_passage.connect(func(z: Node3D, pid: String, graph_len: float, air: float) -> void:
		rec.write_event("noise_via_passage", {"zid": rec.zombie_id(z), "id": pid, "len": RunRecord.r2(graph_len),
			"air": RunRecord.r2(air)}))
	Events.zombie_unreachable_repeated.connect(func(z: Node3D, at: Vector3) -> void:
		rec.write_event("unreach_repeat", {"zid": rec.zombie_id(z), "x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)}))
	# Podráždění a strhnutí (zivy_svet F): vzestup úrovně se zdrojem, kdo koho strhl a z jaké dálky.
	Events.zombie_irritated.connect(func(zombie: Node3D, level: int, source_kind: StringName) -> void:
		rec.write_event("irritated", {"zid": rec.zombie_id(zombie), "level": level, "src": String(source_kind)}))
	Events.zombie_pulled.connect(func(zombie: Node3D, by: Node3D, distance: float) -> void:
		rec.write_event("pulled", {"zid": rec.zombie_id(zombie), "by": rec.zombie_id(by), "dist": RunRecord.r2(distance)}))
	# Živý svět, tělo (0.0.11, pravidlo 33): pád o zeď / zakopnutím, zakopnutí o ležící, odstrčení.
	Events.zombie_fell.connect(func(zombie: Node3D, cause: StringName, info: Dictionary) -> void:
		rec.write_event("zombie_fell", {"zid": rec.zombie_id(zombie), "cause": String(cause),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z),
			"speed": RunRecord.r2(float(info.get("speed", 0.0))), "turn": RunRecord.r2(float(info.get("turn", 0.0))),
			"crowd": int(info.get("crowd", 0)), "in_view": bool(info.get("in_view", false))}))
	Events.zombie_body_tripped.connect(func(zombie: Node3D, over: Node3D, fell: bool) -> void:
		rec.write_event("zombie_tripped", {"zid": rec.zombie_id(zombie), "over": rec.zombie_id(over), "fell": fell,
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))
	Events.alarm_started.connect(func(at: Vector3) -> void:
		rec.write_event("alarm_started", {"x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z)}))
	Events.dog_barked.connect(func(at: Vector3, series: int) -> void:
		rec.write_event("dog_barked", {"x": RunRecord.r2(at.x), "z": RunRecord.r2(at.z), "series": series}))
	Events.zombie_shoved.connect(func(zombie: Node3D, by: Node3D) -> void:
		rec.write_event("zombie_shoved", {"zid": rec.zombie_id(zombie), "by": rec.zombie_id(by),
			"x": RunRecord.r2(zombie.global_position.x), "z": RunRecord.r2(zombie.global_position.z)}))
