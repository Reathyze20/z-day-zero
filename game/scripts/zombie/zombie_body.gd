extends RefCounted
## Tělo zombie (docs/design/telo_a_utek.md, pravidlo 86): souběžný automat vedle mozku (`Brain.State`).
## Mozek si drží svůj stav i během těla mimo FREE. Jen `static func` nad slovníkem časovačů, ať jde
## testovat bez scény. Pohyb (odhoz, oblouk přelézání) a pózy zůstávají v `zombie.gd`.

const Melee := preload("res://scripts/player/melee_logic.gd")

## FREE = tělo poslouchá mozek; STAGGERED = zapotácení (stojí, nese ji odhoz); DOWN = leží nebo
## vstává po sražení, podražení či pádu z plotu; RISING = vstává po proměně (nevidí, neslyší);
## CLIMBING = přelézá překážku. Hit-stop (`freeze`) není stav, jen na chvíli zastaví všechno.
enum State { FREE, STAGGERED, DOWN, RISING, CLIMBING }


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
