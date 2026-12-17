class_name IntensityLogic
extends RefCounted
## Rytmus intenzity (0.0.9a, sireni.md pravidla 39–42): náběh → vrchol → doznění → oddech.
## Intenzita je číslo 0–1. Čistá logika, stav je Dictionary.

enum Phase { BUILD, PEAK, FADE, RELAX }

const RISE_HUNTED: float = 0.35  ## za s, když hráče něco honí
const RISE_GRABBED: float = 0.8  ## za s při rvačce
const RISE_NEAR: float = 0.12  ## za s, když je zombie blíž než 10 m
const RISE_HURT: float = 0.5  ## jednorázový skok při zranění
const DECAY: float = 0.04  ## za s v klidu


static func default_params() -> Dictionary:
	return {"tune_peak_threshold": 0.7, "tune_calm_threshold": 0.25, "tune_relax_s": 35.0,
		"tune_relax_after_front_s": 60.0}


static func new_state() -> Dictionary:
	return {"phase": Phase.BUILD, "intensity": 0.0, "relax_left": 0.0, "peaks": 0}


## Nová intenzita. Roste při honění, chycení, zranění a blízké zombii, klesá jen v klidu,
## nikdy během útoku (pravidlo 39). `inputs` = {hunted, grabbed, hurt (poprvé), near}.
static func next_intensity(i: float, inputs: Dictionary, dt: float) -> float:
	var rise: float = 0.0
	if inputs.get("hunted", false):
		rise += RISE_HUNTED * dt
	if inputs.get("grabbed", false):
		rise += RISE_GRABBED * dt
	if inputs.get("near", false):
		rise += RISE_NEAR * dt
	if inputs.get("hurt", false):
		rise += RISE_HURT
	var attacking: bool = inputs.get("hunted", false) or inputs.get("grabbed", false) or inputs.get("hurt", false)
	if attacking:
		return clampf(i + rise, i, 1.0)
	if rise > 0.0:
		return clampf(i + rise, 0.0, 1.0)
	return clampf(i - DECAY * dt, 0.0, 1.0)


## Krok automatu fází. Vrátí `true`, když se fáze změnila.
static func step(state: Dictionary, inputs: Dictionary, dt: float, params: Dictionary) -> bool:
	var i: float = next_intensity(state["intensity"], inputs, dt)
	state["intensity"] = i
	var phase: int = state["phase"]
	var next: int = phase
	match phase:
		Phase.BUILD:
			if i > float(params["tune_peak_threshold"]):
				next = Phase.PEAK
		Phase.PEAK:
			if i < float(params["tune_peak_threshold"]):
				next = Phase.FADE
		Phase.FADE:
			if i > float(params["tune_peak_threshold"]):
				next = Phase.PEAK
			elif i < float(params["tune_calm_threshold"]):
				next = Phase.RELAX
				state["relax_left"] = float(params["tune_relax_s"])
		Phase.RELAX:
			state["relax_left"] = float(state["relax_left"]) - dt
			if float(state["relax_left"]) <= 0.0:
				next = Phase.BUILD
	if next == phase:
		return false
	if next == Phase.PEAK:
		state["peaks"] = int(state["peaks"]) + 1
	state["phase"] = next
	return true


## Po průchodu fronty dlouhý oddech (pravidlo 42).
static func relax_after_front(state: Dictionary, params: Dictionary) -> bool:
	var changed: bool = state["phase"] != Phase.RELAX
	state["phase"] = Phase.RELAX
	state["relax_left"] = float(params["tune_relax_after_front_s"])
	return changed


## Smí se v aktivní oblasti doplnit zombie? Jen v náběhu a když hlava fronty není v dosahu varování
## (pravidla 41, 42). Fronta samotná se touto bránou neřídí.
static func allow_refill(state: Dictionary, front_near: bool) -> bool:
	return state["phase"] == Phase.BUILD and not front_near


static func phase_name(phase: int) -> String:
	return ["náběh", "vrchol", "doznění", "oddech"][phase]
