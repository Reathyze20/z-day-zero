extends RefCounted
## Čistá logika závěsu na okně (0.0.9b, docs/design/proud_a_voda.md pravidla 31–38).
## Zakrytí = držet E `cover_s` a stát, odhrnutí = stisk E a hotovo za `uncover_s`.

## Co udělá stisk E u okna se závěsem: zakrývat (držet), nebo odhrnout.
enum Press { COVER, UNCOVER }


static func press_kind(covered: bool) -> int:
	return Press.UNCOVER if covered else Press.COVER


## Krok zakrývání. Puštění E nebo pohyb ruší (postup se zahodí, okno zůstane odkryté, pravidlo 32).
## Vrací `{"progress", "cancelled", "done"}`.
static func cover_step(progress: float, held: bool, moving: bool, delta: float, cover_s: float) -> Dictionary:
	if not held or moving:
		return {"progress": 0.0, "cancelled": true, "done": false}
	var p := progress + delta / maxf(cover_s, 0.001)
	if p >= 1.0:
		return {"progress": 1.0, "cancelled": false, "done": true}
	return {"progress": p, "cancelled": false, "done": false}


## Zbývá odhrnutí? Čas se odečítá, 0 = hotovo (pravidlo 33). `uncover_s` 0 = okamžitě.
static func uncover_step(left: float, delta: float) -> float:
	return maxf(left - delta, 0.0)


## Svítí okno ven (pravidla 19, 35)? Zakryté nikdy.
static func lets_light_out(shining: bool, covered: bool) -> bool:
	return shining and not covered


## Blokuje okno zrak (pravidlo 36)? Zakryté ano, závěs na zatlučeném okně se nenabízí.
static func blocks_sight(covered: bool) -> bool:
	return covered


## Nabízí se závěs? Ne na zatlučeném okně (pravidlo 34).
static func offered(boarded: bool) -> bool:
	return not boarded
