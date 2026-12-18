extends RefCounted
## Čistá logika agregátu (0.0.9b P1, docs/design/proud_a_voda.md pravidla 21–29). Uzel `UtilityGenerator` jen drží
## stav a volá tyhle funkce. Stav je Dictionary: `mode`, `fuel` (s běhu), `t` (čas v rozběhu), `pulse_in`,
## `stop_left` (doznívání po vypnutí).

enum Mode { EMPTY, OFF, STARTING, RUNNING }
const MODE_NAMES: PackedStringArray = ["bez paliva", "vypnuto", "startuje", "běží"]
## Události, které `step` hlásí uzlu (hluk a zvuk).
const EV_STARTED: String = "started"
const EV_PULSE: String = "pulse"
const EV_RAN_OUT: String = "ran_out"


static func default_params() -> Dictionary:
	return {"tune_gen_fuel_s": 240.0, "tune_gen_start_s": 2.0, "tune_gen_stop_s": 0.5,
		"tune_gen_start_noise": 28.0, "tune_gen_noise": 20.0, "tune_gen_noise_interval_s": 1.2,
		"tune_gen_refuel_time": 3.0, "tune_refuel_noise": 3.0}


## Nový agregát: bez paliva, vypnutý.
static func new_state() -> Dictionary:
	return {"mode": Mode.EMPTY, "fuel": 0.0, "t": 0.0, "pulse_in": 0.0, "stop_left": 0.0}


## Svítí z agregátu? Jen za běhu (rozběh ještě nenapájí, pravidlo 24).
static func powers(st: Dictionary) -> bool:
	return int(st["mode"]) == Mode.RUNNING


## Dá se natankovat (nádrž není plná)?
static func can_refuel(st: Dictionary, params: Dictionary) -> bool:
	return float(st["fuel"]) < float(params["tune_gen_fuel_s"]) - 0.001


## Plná nádrž (pravidlo 23). EMPTY se stává OFF.
static func refuel(st: Dictionary, params: Dictionary) -> Dictionary:
	var out := st.duplicate()
	out["fuel"] = float(params["tune_gen_fuel_s"])
	if int(out["mode"]) == Mode.EMPTY:
		out["mode"] = Mode.OFF
	return out


## Stisk E na agregátu (pravidlo 24): `{"state", "deny", "event"}`. Bez paliva gesto „nejde“, OFF startuje,
## rozběh i běh vypnou okamžitě.
static func press(st: Dictionary, params: Dictionary) -> Dictionary:
	var out := st.duplicate()
	match int(st["mode"]):
		Mode.EMPTY:
			return {"state": out, "deny": true, "event": ""}
		Mode.OFF:
			out["mode"] = Mode.STARTING
			out["t"] = 0.0
			out["stop_left"] = 0.0
			return {"state": out, "deny": false, "event": EV_STARTED}
		_:
			out["mode"] = Mode.OFF
			out["stop_left"] = float(params["tune_gen_stop_s"])
			return {"state": out, "deny": false, "event": ""}


## Krok času: rozběh → běh, palivo ubývá jen za běhu (pravidlo 23), puls hluku za běhu (26, 29).
## Vrací `{"state", "events": Array[String]}`.
static func step(st: Dictionary, delta: float, params: Dictionary) -> Dictionary:
	var out := st.duplicate()
	var events: Array[String] = []
	out["stop_left"] = maxf(float(out["stop_left"]) - delta, 0.0)
	match int(out["mode"]):
		Mode.STARTING:
			out["t"] = float(out["t"]) + delta
			if float(out["t"]) >= float(params["tune_gen_start_s"]):
				out["mode"] = Mode.RUNNING
				out["pulse_in"] = float(params["tune_gen_noise_interval_s"])
		Mode.RUNNING:
			out["fuel"] = maxf(float(out["fuel"]) - delta, 0.0)
			out["pulse_in"] = float(out["pulse_in"]) - delta
			if float(out["pulse_in"]) <= 0.0:
				out["pulse_in"] = float(params["tune_gen_noise_interval_s"])
				events.append(EV_PULSE)
			if float(out["fuel"]) <= 0.0:
				out["mode"] = Mode.EMPTY
				events.append(EV_RAN_OUT)
	return {"state": out, "events": events}


## Místo agregátu v přízemí domova (pravidlo 21, zjednodušeně): jeden ze čtyř rohů obdélníku odsazený o `inset` m,
## nikdy nejbližší ke dveřím, výběr ze seedu. Plný výběr místnosti bez hlavního vstupu čeká na plán budovy.
static func spot(rect: Rect2, door: Vector2, seed_value: int, inset: float = 1.2) -> Vector2:
	var corners: Array[Vector2] = [
		rect.position + Vector2(inset, inset),
		Vector2(rect.end.x - inset, rect.position.y + inset),
		rect.end - Vector2(inset, inset),
		Vector2(rect.position.x + inset, rect.end.y - inset)]
	var nearest := 0
	for i in corners.size():
		if corners[i].distance_to(door) < corners[nearest].distance_to(door):
			nearest = i
	var choices: Array[Vector2] = []
	for i in corners.size():
		if i != nearest:
			choices.append(corners[i])
	return choices[absi(hash([seed_value, "generator"])) % choices.size()]
