extends RefCounted
## Tělo zombie (docs/design/telo_a_utek.md, pravidlo 86): souběžný automat vedle mozku (`Brain.State`).
## Mozek si drží svůj stav i během těla mimo FREE. Jen `static func` nad slovníkem časovačů, ať jde
## testovat bez scény. Pohyb (odhoz, oblouk přelézání) a pózy zůstávají v `zombie.gd`.

const Melee := preload("res://scripts/player/melee_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## FREE = tělo poslouchá mozek; STAGGERED = zapotácení (stojí, nese ji odhoz); DOWN = leží nebo
## vstává po sražení, podražení či pádu z plotu; RISING = vstává po proměně (nevidí, neslyší);
## CLIMBING = přelézá překážku. Hit-stop (`freeze`) není stav, jen na chvíli zastaví všechno.
enum State { FREE, STAGGERED, DOWN, RISING, CLIMBING }

## Tělesný projev přechodu stavu (pravidlo 96), greybox bez animace: STARTLE = zarazí se (krátký záklon),
## CROUCH = přikrčí se k rozběhu (předklon), LOOK = otočí hlavu (rozhlédne se), SWAY = zakolísá.
enum Cue { NONE, STARTLE, CROUCH, LOOK, SWAY }
## Délky projevů (s) a jejich největší náklon (rad), greybox podle oka.
const CUE_TIMES: Dictionary = {Cue.STARTLE: 0.25, Cue.CROUCH: 0.3, Cue.LOOK: 0.6, Cue.SWAY: 0.5}
const CUE_STARTLE_TILT: float = 0.15
const CUE_CROUCH_TILT: float = 0.25
const CUE_LOOK_HEAD: float = 0.6
const CUE_LOOK_ROLL: float = 0.06
const CUE_SWAY_ROLL: float = 0.2
const CUE_SWAY_TILT: float = 0.05


## Časovače těla (s). `down_t` −1 = neleží; `down_lie` −1 = ležení `down_time` ze vstupů, jinak vlastní
## (pád z plotu); `rise_total` = celé vstávání po proměně (póza).
static func initial_timers() -> Dictionary:
	return {
		"freeze": 0.0,
		"rise": 0.0,
		"rise_total": 0.0,
		"stagger": 0.0,
		"immunity": 0.0,
		"down_t": -1.0,
		"down_lie": -1.0,
		"down_immunity": 0.0,
		"climbing": false,
	}


## Stav těla z časovačů. Pořadí je pořadí větvení pohybu zombie: vstávání > přelézání > ležení > zapotácení.
static func state_of(timers: Dictionary) -> State:
	if float(timers["rise"]) > 0.0:
		return State.RISING
	if bool(timers["climbing"]):
		return State.CLIMBING
	if float(timers["down_t"]) >= 0.0:
		return State.DOWN
	if float(timers["stagger"]) > 0.0:
		return State.STAGGERED
	return State.FREE


## Krok těla o `delta` s. `body` = stav z minulého kroku (pro `changed`), `timers` z `initial_timers`,
## `inputs`: `stagger_immunity`, `fall_time`, `down_time`, `get_up_time`, `down_immunity` (`tune_*`).
## Pořadí jako dřív v `_physics_process`: hit-stop (vše ostatní stojí) → vstávání po proměně (taky) →
## zapotácení a odolnost → sražení. Přelézání krokuje `zombie.gd` až po mozku (jen čte `climbing`).
## Vrací {state, changed, timers, frozen, rising, rose, stagger_ended, got_up}; `timers` je nová kopie.
static func body_step(body: int, timers: Dictionary, inputs: Dictionary, delta: float) -> Dictionary:
	var t := timers.duplicate()
	var r := {"frozen": false, "rising": false, "rose": false, "stagger_ended": false, "got_up": false}
	if float(t["freeze"]) > 0.0:
		t["freeze"] = maxf(float(t["freeze"]) - delta, 0.0)
		r["frozen"] = true
		return _result(body, t, r)
	if float(t["rise"]) > 0.0:
		t["rise"] = maxf(float(t["rise"]) - delta, 0.0)
		r["rising"] = true
		r["rose"] = float(t["rise"]) <= 0.0
		return _result(body, t, r)
	if float(t["stagger"]) > 0.0 or float(t["immunity"]) > 0.0:
		var s := Melee.tick_stagger(float(t["stagger"]), float(t["immunity"]), delta,
			float(inputs["stagger_immunity"]))
		t["stagger"] = s["stagger_left"]
		t["immunity"] = s["immunity_left"]
		r["stagger_ended"] = s["ended"]
	t["down_immunity"] = maxf(float(t["down_immunity"]) - delta, 0.0)
	if float(t["down_t"]) >= 0.0:
		t["down_t"] = float(t["down_t"]) + delta
		if Melee.down_phase(float(t["down_t"]), float(inputs["fall_time"]), lie_time(t, inputs),
				float(inputs["get_up_time"])) == Melee.DownPhase.NONE:
			t["down_t"] = -1.0
			t["down_immunity"] = float(inputs["down_immunity"])
			r["got_up"] = true
	return _result(body, t, r)


## Zapotácení zásahu (pravidlo 101): kdo se nepotácí (`still`: leží, vstává, právě sražená), dostane 0,
## ostatní aspoň `minimum` s, ať je i lehký zásah čitelný. Odolnost rozhoduje dál `Melee.apply_stagger`.
static func hit_stagger(stagger: float, minimum: float, still: bool) -> float:
	if still:
		return 0.0
	return maxf(stagger, minimum)


## Kam ucukne trup (pravidlo 101): jednotkový směr náklonu `Visual` (x = záklon, y = úklon doleva, jako
## `BodyLean`) po ráně ve směru `hit_dir` (od útočníka k zombii, svět) u těla natočeného na `yaw`
## (0 = do −Z). Rána bez vodorovného směru = záklon.
static func recoil_dir(hit_dir: Vector3, yaw: float) -> Vector2:
	var flat := Vector3(hit_dir.x, 0.0, hit_dir.z)
	if flat.length_squared() < 0.000001:
		return Vector2(1.0, 0.0)
	flat = flat.normalized()
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return Vector2(-flat.dot(forward), -flat.dot(right)).normalized()


## Náklon `Visual` (x = záklon, y = úklon doleva) z pózy `pose_tilt` (kladná = zapotácení, záporná =
## výpad) a cuku `flinch` (rad, ≥ 0). Větší z kladné pózy a cuku míří od rány (`recoil` z `recoil_dir`);
## výpad bez cuku zůstává předklonem. S `recoil` = (1, 0) je to dřívější `maxf(pose_tilt, flinch)`.
static func recoil_tilt(pose_tilt: float, flinch: float, recoil: Vector2) -> Vector2:
	var back := maxf(pose_tilt, flinch) if flinch > 0.0 else pose_tilt
	if back <= 0.0:
		return Vector2(back, 0.0)
	return recoil * back


## Projev přechodu mozku `from` → `to` z důvodu `reason` (`Brain.Reason`), pravidlo 96. `alerted` = právě
## běží signál pozornosti (3F), ten je projevem příchodu do INVESTIGATE sám. Zásah (cuk), skript, reset,
## chycení (výpad) a žraní (vlastní póza) projev nepřidávají.
static func transition_cue(from: int, to: int, reason: int, alerted: bool) -> Cue:
	if from == to or reason == Brain.Reason.HIT or reason == Brain.Reason.SCRIPT or reason == Brain.Reason.RESET:
		return Cue.NONE
	if from == Brain.State.ATTACK:
		return Cue.SWAY
	match to:
		Brain.State.INVESTIGATE:
			return Cue.NONE if alerted else Cue.STARTLE
		Brain.State.CHASE:
			return Cue.CROUCH
		Brain.State.SEARCH, Brain.State.WANDER:
			return Cue.LOOK
	return Cue.NONE


## Délka projevu `cue` (s), NONE = 0.
static func cue_time(cue: int) -> float:
	return float(CUE_TIMES.get(cue, 0.0))


## Póza projevu `cue` v čase `t` od začátku: x = záklon, y = úklon doleva (náklon `Visual` jako
## `BodyLean`), z = natočení hlavy doleva (rad). Na začátku a od `cue_time` dál nula.
static func cue_pose(cue: int, t: float) -> Vector3:
	var time := cue_time(cue)
	if time <= 0.0 or t <= 0.0 or t >= time:
		return Vector3.ZERO
	var u := t / time
	var bump := sin(PI * u)
	var wave := sin(TAU * u)
	match cue:
		Cue.STARTLE:
			return Vector3(CUE_STARTLE_TILT * bump, 0.0, 0.0)
		Cue.CROUCH:
			return Vector3(-CUE_CROUCH_TILT * bump, 0.0, 0.0)
		Cue.LOOK:
			return Vector3(0.0, CUE_LOOK_ROLL * wave, CUE_LOOK_HEAD * wave)
		Cue.SWAY:
			return Vector3(CUE_SWAY_TILT * bump, CUE_SWAY_ROLL * wave * (1.0 - u), 0.0)
	return Vector3.ZERO


## Doba ležení aktuálního sražení: po pádu z plotu vlastní (`down_lie`), jinak `down_time` ze vstupů.
static func lie_time(timers: Dictionary, inputs: Dictionary) -> float:
	var own := float(timers["down_lie"])
	return own if own >= 0.0 else float(inputs["down_time"])


## Sražení, podražení nebo pád z plotu (`lie` s ležení, −1 = `down_time`): pád začíná od nuly
## a končí zapotácení (pravidlo 100 obrany). Vrací novou kopii časovačů.
static func knock_down(timers: Dictionary, lie: float) -> Dictionary:
	var t := timers.duplicate()
	t["down_t"] = 0.0
	t["down_lie"] = lie
	t["stagger"] = 0.0
	return t


static func _result(body: int, t: Dictionary, r: Dictionary) -> Dictionary:
	var now := state_of(t)
	r["state"] = now
	r["changed"] = now != body
	r["timers"] = t
	return r
