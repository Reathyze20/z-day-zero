extends RefCounted
## Automat psa za plotem (docs/design/zivy_svet.md, D, pravidla 25 a 26). Série štěkání trvá
## `bark_time` a štěká se každých `BARK_INTERVAL`; další série nejdřív za `cooldown` po konci
## předchozí; po `max_series` sériích pes zaleze a do konce běhu mlčí.

enum Phase { IDLE, BARKING, COOLDOWN, HIDDEN }

## Mezera mezi štěknutími v sérii (s), pravidlo 26.
const BARK_INTERVAL: float = 1.5

var phase: Phase = Phase.IDLE
## Kolik sérií už začalo.
var series: int = 0
## Čas v aktuální fázi (s) a čas dalšího štěknutí od začátku série.
var phase_time: float = 0.0
var next_bark: float = 0.0


## Spouštěč (pravidlo 25): živá postava v pohybu do `radius`; plížící se hráč psa nespustí.
static func triggers(distance: float, radius: float, moving: bool, sneaking: bool) -> bool:
	return moving and not sneaking and distance <= radius


## Zkusí začít sérii. Vrací její číslo (od 1), nebo 0, když pes nemůže (štěká, cooldown, zalezlý).
func try_start(max_series: int) -> int:
	if phase != Phase.IDLE or series >= max_series:
		return 0
	series += 1
	phase = Phase.BARKING
	phase_time = 0.0
	next_bark = 0.0
	return series


## Posune čas o `delta`. Vrací počet štěknutí v tomto kroku. Po sérii jde pes do cooldownu, po
## poslední sérii (`max_series`) hned do HIDDEN.
func tick(delta: float, bark_time: float, cooldown: float, max_series: int) -> int:
	match phase:
		Phase.BARKING:
			phase_time += delta
			var barks := 0
			while next_bark <= phase_time and next_bark < bark_time:
				barks += 1
				next_bark += BARK_INTERVAL
			if phase_time >= bark_time:
				phase = Phase.HIDDEN if series >= max_series else Phase.COOLDOWN
				phase_time = 0.0
			return barks
		Phase.COOLDOWN:
			phase_time += delta
			if phase_time >= cooldown:
				phase = Phase.IDLE
	return 0
