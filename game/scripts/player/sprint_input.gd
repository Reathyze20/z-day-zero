extends RefCounted
## Ovládání běhu a sprintu (Tělo a útěk, pravidla 8–12). Čistá logika bez scény: hráč drží stav
## (`initial`) a každý snímek ho posune `tick` podle Shiftu a držených směrů. Obě varianty vrací
## stejný požadovaný režim (`Stamina.Mode`), liší se jen výkladem vstupu.
##  A (výchozí): stisk Shiftu = sprint hned (pravidlo 68), puštění dřív než `tap_time` je ťuk a přepne běh,
##     pozdější puštění jen ukončí sprint a vrátí stav přepínače.
##     Přepínač se sám vypne po `TOGGLE_IDLE_OFF` s bez pohybového vstupu.
##  B: držený Shift = běh, dvojité ťuknutí stejného směru (< `double_tap`) při Shiftu = sprint,
##     dokud hráč drží ten směr a Shift.
##  HOLD (režisér 2026-12-18): jen dva stupně, držený Shift = běh, bez Shiftu chůze; bez ťuku a sprintu.

const Stamina := preload("res://scripts/player/stamina.gd")

const SCHEME_A: int = 0
const SCHEME_B: int = 1
const SCHEME_HOLD: int = 2
## Bity držených směrů (akce `move_*`).
const DIR_FORWARD: int = 1
const DIR_BACK: int = 2
const DIR_LEFT: int = 4
const DIR_RIGHT: int = 8
const DIRS: Array[int] = [DIR_FORWARD, DIR_BACK, DIR_LEFT, DIR_RIGHT]
## Pravidlo 9: přepínač běhu (A) se vypne po tolika s stání.
const TOGGLE_IDLE_OFF: float = 1.0


static func initial() -> Dictionary:
	return {"mode": Stamina.Mode.IDLE, "shift_held": 0.0, "shift_was": false, "toggle": false, "idle": 0.0,
		"dirs": 0, "tap_dir": 0, "tap_age": INF, "sprint_dir": 0}


## Posune stav o snímek. `dirs` = bity držených směrů, `sneak` = držený Ctrl.
static func tick(state: Dictionary, scheme: int, shift_down: bool, dirs: int, sneak: bool, delta: float,
		tap_time: float, double_tap: float) -> Dictionary:
	var s := state.duplicate()
	var moving := dirs != 0
	# Varianta A: ťuk = puštění Shiftu dřív než `tap_time` přepne běh.
	if shift_down:
		s["shift_held"] = (float(state["shift_held"]) + delta) if bool(state["shift_was"]) else 0.0
	elif bool(state["shift_was"]) and scheme == SCHEME_A and float(state["shift_held"]) < tap_time:
		s["toggle"] = not bool(state["toggle"])
	s["shift_was"] = shift_down
	_track_double_tap(s, state, shift_down, dirs, delta, double_tap)
	s["idle"] = 0.0 if moving else float(state["idle"]) + delta
	if float(s["idle"]) > TOGGLE_IDLE_OFF:
		s["toggle"] = false
	s["mode"] = requested_mode(scheme, shift_down, bool(s["toggle"]), int(s["sprint_dir"]) != 0, moving, sneak)
	return s


## Požadovaný režim z vyloženého vstupu (pravidlo 11). Plížení má přednost (pravidlo 7).
## Ve variantě A dá držený Shift sprint od prvního snímku (pravidlo 68, nahrazuje 8); jestli šlo o ťuk,
## se pozná až na hraně puštění v `tick`.
static func requested_mode(scheme: int, shift_down: bool, run_toggle: bool, dir_sprint: bool, moving: bool,
		sneak: bool) -> Stamina.Mode:
	if not moving:
		return Stamina.Mode.IDLE
	if sneak:
		return Stamina.Mode.SNEAK
	if scheme == SCHEME_HOLD:
		return Stamina.Mode.RUN if shift_down else Stamina.Mode.WALK
	if scheme == SCHEME_B:
		if not shift_down:
			return Stamina.Mode.WALK
		return Stamina.Mode.SPRINT if dir_sprint else Stamina.Mode.RUN
	if shift_down:
		return Stamina.Mode.SPRINT
	return Stamina.Mode.RUN if run_toggle else Stamina.Mode.WALK


## Varianta B (pravidlo 10): druhý stisk stejného směru do `double_tap` s od prvního stisku při drženém
## Shiftu zapne sprint v tom směru; puštění směru nebo Shiftu ho ukončí. Zapisuje do `s`.
static func _track_double_tap(s: Dictionary, state: Dictionary, shift_down: bool, dirs: int, delta: float,
		double_tap: float) -> void:
	var pressed := dirs & ~int(state["dirs"])
	var sprint_dir := int(state["sprint_dir"])
	if sprint_dir != 0 and ((dirs & sprint_dir) == 0 or not shift_down):
		sprint_dir = 0
	s["tap_age"] = float(state["tap_age"]) + delta
	for d in DIRS:
		if (pressed & d) == 0:
			continue
		if shift_down and d == int(state["tap_dir"]) and float(s["tap_age"]) <= double_tap:
			sprint_dir = d
			s["tap_dir"] = 0
			s["tap_age"] = INF
		else:
			s["tap_dir"] = d
			s["tap_age"] = 0.0
	s["sprint_dir"] = sprint_dir
	s["dirs"] = dirs
