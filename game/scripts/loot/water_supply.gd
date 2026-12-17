extends RefCounted
## Zdroj pitné vody (0.0.6, pravidlo 29). Jediný zdroj pravdy „teče kohoutek?“. V 0.0.6 teče do `off_time`
## sekund od začátku pokusu (náhrada výpadku vody), 0.0.9b ho přepíše stavem zóny.


## Teče voda v zóně `zone_id` v čase `run_time` (s od začátku pokusu)? `off_time` je `tune_tap_off_time`.
static func is_on(_zone_id: int, run_time: float, off_time: float = 480.0) -> bool:
	return run_time < off_time
