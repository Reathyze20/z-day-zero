extends RefCounted
## Výdrž u postavy (Tělo a útěk, pravidlo 59): kdy je oblouk na zemi vidět a jakou má barvu.
## Čistá logika bez scény; kreslí `scenes/player/stamina_ring.gd`.

## Oblouk zmizí tolik s po naplnění výdrže.
const HIDE_AFTER: float = 1.0
## Pod tímto podílem výdrže je oblouk oranžový.
const LOW_FRACTION: float = 0.3
## Pomalé blikání vyčerpaného hráče (Hz) a rozsah průhlednosti.
const BLINK_HZ: float = 1.25
const BLINK_ALPHA_MIN: float = 0.25
const ALPHA: float = 0.85
const WHITE: Color = Color(1.0, 1.0, 1.0, ALPHA)
const ORANGE: Color = Color(1.0, 0.55, 0.1, ALPHA)
const RED: Color = Color(1.0, 0.12, 0.1, ALPHA)


## Na startu je výdrž plná a oblouk skrytý. `full_t` = jak dlouho je výdrž plná (s), `t` = čas pro blikání.
static func initial() -> Dictionary:
	return {"full_t": HIDE_AFTER, "t": 0.0}


static func step(state: Dictionary, value: float, max_value: float, delta: float) -> Dictionary:
	var full := value >= max_value - 0.0001
	return {"full_t": float(state["full_t"]) + delta if full else 0.0, "t": float(state["t"]) + delta}


static func is_visible(state: Dictionary) -> bool:
	return float(state["full_t"]) < HIDE_AFTER


## Barva oblouku: vyčerpaný červená s pomalým blikáním, pod 30 % oranžová, jinak bílá.
static func color(fraction: float, exhausted: bool, t: float) -> Color:
	if exhausted:
		var c := RED
		var wave := 0.5 + 0.5 * cos(TAU * BLINK_HZ * t)
		c.a = lerpf(BLINK_ALPHA_MIN, ALPHA, wave)
		return c
	if fraction < LOW_FRACTION:
		return ORANGE
	return WHITE


## Pulz oblouku (pravidlo 65, Shift u vyčerpaného hráče): doba (s) a největší zvětšení.
const PULSE_TIME: float = 0.25
const PULSE_SCALE: float = 1.3


## Měřítko oblouku `elapsed` s od pulzu (INF = žádný pulz): půlvlna sinu od 1 k `PULSE_SCALE` a zpět.
static func pulse_scale(elapsed: float) -> float:
	if elapsed <= 0.0 or elapsed >= PULSE_TIME:
		return 1.0
	return 1.0 + (PULSE_SCALE - 1.0) * sin(PI * elapsed / PULSE_TIME)
