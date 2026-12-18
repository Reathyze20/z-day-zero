extends RefCounted
## Automat alarmu auta (docs/design/zivy_svet.md, D, pravidla 23 a 24). Bez scény: uzel auta ho
## krmí časem a spouštěčem, automat říká, kolik pulsů hluku se má vydat. Alarm houká `alarm_time`
## s pulsy po `pulse` (první hned při spuštění), potom je do konce běhu mrtvý (vybitá baterie).

enum Phase { IDLE, RINGING, DEAD }

var phase: Phase = Phase.IDLE
## Čas od spuštění (s) a čas dalšího pulsu (s od spuštění).
var elapsed: float = 0.0
var next_pulse: float = 0.0


## Spustí alarm. Vrací true jen při přechodu IDLE → RINGING (jinak se nic neděje).
func start() -> bool:
	if phase != Phase.IDLE:
		return false
	phase = Phase.RINGING
	elapsed = 0.0
	next_pulse = 0.0
	return true


## Posune čas o `delta`. Vrací počet pulsů hluku, které v tomto kroku nastaly. Po `alarm_time` je DEAD.
func tick(delta: float, alarm_time: float, pulse: float) -> int:
	if phase != Phase.RINGING:
		return 0
	elapsed += delta
	var pulses := 0
	var step := maxf(pulse, 0.05)
	while next_pulse <= elapsed and next_pulse < alarm_time:
		pulses += 1
		next_pulse += step
	if elapsed >= alarm_time:
		phase = Phase.DEAD
	return pulses


## Spouštěč (pravidlo 23): pád nebo sražení zombie do `radius` (m) od auta.
static func triggers(distance: float, radius: float) -> bool:
	return distance <= radius


## Vzdálenost bodu od obrysu kvádru (m), 0 uvnitř. `local` = bod v půdorysu auta (x podél, y napříč),
## `half` = poloviční rozměry půdorysu. Alarm se tak spouští od karoserie, ne od středu auta.
static func distance_to_box(local: Vector2, half: Vector2) -> float:
	var outside := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.y) - half.y, 0.0))
	return outside.length()
