extends RefCounted
## Měření pohybu hráče (Tělo a útěk, pravidlo 89), čistá logika bez scény. Hráč volá `step` každý
## fyzikální snímek s vodorovnou rychlostí po pohybu a směrem vstupu; `summary` dá průměry za pokus.
## Hodnoty jsou ze skutečného pohybu (s tím, co hráč opravdu mačkal), ne z konstant.

## Pod touto rychlostí (m/s) hráč stojí.
const REST: float = 0.1
const Buf := preload("res://scripts/player/input_buffer.gd")

## Klíče počitadel stisků podle `InputBuffer.Outcome` a jejich názvy v `[auto]`.
const OUTCOME_KEYS: PackedStringArray = ["deferred", "buffered", "dropped"]
const OUTCOME_TEXT: PackedStringArray = ["odložené", "z bufferu", "zahozené"]

## Podíl cílové rychlosti, který se počítá jako „rozjetý“.
const REACH: float = 0.9
## Obrat = nový směr vstupu svírá s předchozím aspoň 150° (kosinus).
const REVERSE_COS: float = -0.866
## Obrat se měří jen z pohybu aspoň touto rychlostí (m/s).
const TURN_MIN_SPEED: float = 1.0


static func initial() -> Dictionary:
	return {"prev_speed": 0.0, "accel_t": -1.0, "run_done": false, "accel_sprint": false,
		"run_sum": 0.0, "run_n": 0, "sprint_sum": 0.0, "sprint_n": 0,
		"brake_d": -1.0, "brake_sum": 0.0, "brake_n": 0,
		"prev_dir": Vector2.ZERO, "turn_t": -1.0, "turn_dir": Vector2.ZERO, "turn_sum": 0.0, "turn_n": 0}


## Jeden snímek: `velocity` vodorovná rychlost po pohybu (x, z), `dir` směr vstupu (nula = nic),
## `target` cílová rychlost režimu, `run_speed` a `sprint_speed` rychlosti běhu a sprintu.
static func step(m: Dictionary, velocity: Vector2, dir: Vector2, target: float, run_speed: float,
		sprint_speed: float, delta: float) -> Dictionary:
	var s := m.duplicate()
	var speed := velocity.length()
	var moving := dir.length_squared() > 0.01
	_step_accel(s, speed, moving, target, run_speed, sprint_speed, delta)
	_step_brake(s, speed, moving, sprint_speed, delta)
	_step_turn(s, velocity, dir, moving, target, delta)
	s["prev_speed"] = speed
	s["prev_dir"] = dir.normalized() if moving else Vector2.ZERO
	return s


## Z klidu na 90 % běhu a sprintu: měří se od snímku, kdy hráč z klidu začal mačkat směr; puštění
## měření zruší. Počítá se jen čistý rozjezd: cílová rychlost už v prvním snímku je běh (sprint), jinak
## by čas měřil hlavně okamžik, kdy hráč zmáčkl Shift (log 2026-12-17). Rozjezd do běhu má jen čas běhu.
static func _step_accel(s: Dictionary, speed: float, moving: bool, target: float, run_speed: float,
		sprint_speed: float, delta: float) -> void:
	if float(s["accel_t"]) < 0.0:
		if not moving or float(s["prev_speed"]) >= REST or target < REACH * run_speed:
			return
		s["accel_t"] = 0.0
		s["run_done"] = false
		s["accel_sprint"] = target >= REACH * sprint_speed
	if not moving:
		s["accel_t"] = -1.0
		return
	s["accel_t"] = float(s["accel_t"]) + delta
	if not s["run_done"] and speed >= REACH * run_speed:
		s["run_done"] = true
		s["run_sum"] = float(s["run_sum"]) + float(s["accel_t"])
		s["run_n"] = int(s["run_n"]) + 1
		if not s["accel_sprint"]:
			s["accel_t"] = -1.0
			return
	if speed >= REACH * sprint_speed:
		s["sprint_sum"] = float(s["sprint_sum"]) + float(s["accel_t"])
		s["sprint_n"] = int(s["sprint_n"]) + 1
		s["accel_t"] = -1.0


## Brzdná dráha ze sprintu: od puštění směru při aspoň 90 % sprintu do zastavení. Nový směr ji zruší.
static func _step_brake(s: Dictionary, speed: float, moving: bool, sprint_speed: float, delta: float) -> void:
	if float(s["brake_d"]) < 0.0:
		if moving or float(s["prev_speed"]) < REACH * sprint_speed:
			return
		s["brake_d"] = 0.0
	if moving:
		s["brake_d"] = -1.0
		return
	s["brake_d"] = float(s["brake_d"]) + speed * delta
	if speed < REST:
		s["brake_sum"] = float(s["brake_sum"]) + float(s["brake_d"])
		s["brake_n"] = int(s["brake_n"]) + 1
		s["brake_d"] = -1.0


## Obrat o 180°: od snímku, kdy se směr vstupu otočil, do 90 % cílové rychlosti v novém směru.
## Další změna směru nebo puštění měření zruší.
static func _step_turn(s: Dictionary, velocity: Vector2, dir: Vector2, moving: bool, target: float,
		delta: float) -> void:
	var nd := dir.normalized() if moving else Vector2.ZERO
	var prev: Vector2 = s["prev_dir"]
	if moving and prev != Vector2.ZERO and prev.dot(nd) <= REVERSE_COS \
			and float(s["prev_speed"]) >= TURN_MIN_SPEED:
		s["turn_t"] = 0.0
		s["turn_dir"] = nd
	if float(s["turn_t"]) < 0.0:
		return
	var td: Vector2 = s["turn_dir"]
	if not moving or td.dot(nd) < 0.95:
		s["turn_t"] = -1.0
		return
	s["turn_t"] = float(s["turn_t"]) + delta
	if velocity.dot(td) >= REACH * target:
		s["turn_sum"] = float(s["turn_sum"]) + float(s["turn_t"])
		s["turn_n"] = int(s["turn_n"]) + 1
		s["turn_t"] = -1.0


## Průměry za pokus (−1 = nezměřeno): `t_run90` a `t_sprint90` s z klidu na 90 % běhu / sprintu,
## `brake_sprint` m brzdná dráha ze sprintu, `t_turn180` s obrat o 180°.
static func summary(m: Dictionary) -> Dictionary:
	return {"t_run90": _mean(m, "run_sum", "run_n"), "t_sprint90": _mean(m, "sprint_sum", "sprint_n"),
		"brake_sprint": _mean(m, "brake_sum", "brake_n"), "t_turn180": _mean(m, "turn_sum", "turn_n")}


static func _mean(m: Dictionary, sum_key: String, n_key: String) -> float:
	var n := int(m.get(n_key, 0))
	return float(m.get(sum_key, 0.0)) / n if n > 0 else -1.0


# --- Stisky (pravidlo 89) --------------------------------------------------------

## Prázdná počitadla: {"deferred": {akce: počet}, "buffered": {...}, "dropped": {...}}.
static func press_counts() -> Dictionary:
	return {"deferred": {}, "buffered": {}, "dropped": {}}


## Započte stisk `action` (`InputBuffer.Action`) s osudem `outcome` (`InputBuffer.Outcome`).
static func count_press(counts: Dictionary, action: int, outcome: int) -> Dictionary:
	if outcome < 0 or outcome >= OUTCOME_KEYS.size() or action < 0 or action >= Buf.ACTION_NAMES.size():
		return counts
	var c := counts.duplicate(true)
	var by_action: Dictionary = c[OUTCOME_KEYS[outcome]]
	var name := Buf.ACTION_NAMES[action]
	by_action[name] = int(by_action.get(name, 0)) + 1
	return c


## Konec F2 `[auto]` řádku: pohyb (`summary`) a stisky podle osudu a akce.
static func auto_text(summary_data: Dictionary, counts: Dictionary) -> String:
	var text := ", z klidu na 90 %% běhu %s s, sprintu %s s, brzdná dráha %s m, obrat %s s" % [
		_num(summary_data.get("t_run90", -1.0)), _num(summary_data.get("t_sprint90", -1.0)),
		_num(summary_data.get("brake_sprint", -1.0)), _num(summary_data.get("t_turn180", -1.0))]
	var parts := PackedStringArray()
	for i in OUTCOME_KEYS.size():
		var by_action: Dictionary = counts.get(OUTCOME_KEYS[i], {})
		var total := 0
		var detail := PackedStringArray()
		for name in Buf.ACTION_NAMES:
			var n := int(by_action.get(name, 0))
			if n > 0:
				total += n
				detail.append("%s %d" % [name, n])
		var part := "%s %d" % [OUTCOME_TEXT[i], total]
		if not detail.is_empty():
			part += " (%s)" % ", ".join(detail)
		parts.append(part)
	return text + ", stisky " + ", ".join(parts)


static func _num(value: Variant) -> String:
	var v := float(value)
	return "%.2f" % v if v >= 0.0 else "-"
