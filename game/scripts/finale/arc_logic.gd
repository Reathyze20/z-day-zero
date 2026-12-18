class_name ArcLogic
extends RefCounted
## Oblouk běhu na ose (0.0.10, start_a_finale.md kap. 3G): čas milníků z událostí předpovědi šíření
## a očekávané OPEN / DEPARTED evakuace. Čistá logika, používá ji měření `game/tools/sim_arc.gd`
## a test oblouku; pravidla (šíření, evakuace) se tu nekopírují, jen se skládají.

const Fl := preload("res://scripts/finale/finale_logic.gd")
const Model := preload("res://scripts/spread/spread_model.gd")


## Časy milníků v s osy (-1 = nenastalo): start nervozita / chaos / pád, pád zóny výdejny, pád zdroje,
## vstup fronty do zóny domova, pád domova, vše padlé (`total` zón), `front_done`.
static func milestones(events: Array, start: StringName, home: StringName, dispensary: StringName,
		source: StringName, total: int) -> Dictionary:
	var m: Dictionary = {"start_nervous": -1.0, "start_chaos": -1.0, "start_fallen": -1.0, "dispensary_fall": -1.0,
		"source_fall": -1.0, "front_start": -1.0, "front_at_home": -1.0, "home_fall": -1.0, "all_fallen": -1.0,
		"front_done": -1.0}
	var fallen: Dictionary = {}
	for e: Dictionary in events:
		var t: float = float(e["t"])
		match String(e["type"]):
			"state":
				var z: StringName = e["zone"]
				var s: int = int(e["state"])
				if z == start and s == Model.ZoneState.NERVOUS and m["start_nervous"] < 0.0:
					m["start_nervous"] = t
				if z == start and s == Model.ZoneState.CHAOS and m["start_chaos"] < 0.0:
					m["start_chaos"] = t
				if s == Model.ZoneState.FALLEN and not fallen.has(z):
					fallen[z] = t
					if z == start:
						m["start_fallen"] = t
					if z == dispensary:
						m["dispensary_fall"] = t
					if z == source:
						m["source_fall"] = t
					if z == home:
						m["home_fall"] = t
					if fallen.size() == total:
						m["all_fallen"] = t
			"front_started":
				if m["front_start"] < 0.0:
					m["front_start"] = t
			"front_entered":
				if e["zone"] == home and m["front_at_home"] < 0.0:
					m["front_at_home"] = t
			"front_done":
				if m["front_done"] < 0.0:
					m["front_done"] = t
	return m


## Očekávaný čas OPEN (pravidlo 26): max(svítání, `front_done`), nejpozději `latest_s`.
## `front_done` < 0 = nepřišlo (otevře se pojistkou).
static func expected_open(dawn_s: float, front_done_s: float, latest_s: float) -> float:
	if front_done_s < 0.0:
		return latest_s
	return minf(maxf(dawn_s, front_done_s), latest_s)


## Očekávaný čas DEPARTED (pravidlo 26): OPEN + `wait_s`.
static func expected_departed(open_s: float, wait_s: float) -> float:
	return open_s + wait_s


## Medián pole (prázdné = -1).
static func median(values: Array) -> float:
	if values.is_empty():
		return -1.0
	var v: Array = values.duplicate()
	v.sort()
	var n: int = v.size()
	return float(v[n / 2]) if n % 2 == 1 else (float(v[n / 2 - 1]) + float(v[n / 2])) * 0.5
