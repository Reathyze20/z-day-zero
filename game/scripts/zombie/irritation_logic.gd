extends RefCounted
## Čistá logika podráždění zombie (docs/design/zivy_svet.md, B, pravidla 9–17). Jen `static func`,
## ať jde testovat bez scény. Úroveň 0 = klid, 1 = ostražitá, 2 = podrážděná. Podráždění není stav
## mozku: je to čítač vedle `lure_source`, mozek z něj bere jen dosah kroku (pravidlo 15).

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

const CALM: int = 0
const ALERT: int = 1
const IRRITATED: int = 2


## Jeden krok čítače. `stimulus` = v tomto snímku přišel podnět (hluk do INVESTIGATE, pohled, světlo).
## Podnět: 0 → 1 (časovač = okno), 1 → 2 a 2 → 2 (časovač = `hold`). Bez podnětu časovač klesá;
## po vypršení 2 → 1 (časovač = okno, pravidlo 14) a 1 → 0 (pravidlo 12). Vrací {level, timer}.
static func step(level: int, timer: float, stimulus: bool, window: float, hold: float, delta: float) -> Dictionary:
	if stimulus:
		if level <= CALM:
			return {"level": ALERT, "timer": window}
		return {"level": IRRITATED, "timer": hold}
	if level <= CALM:
		return {"level": CALM, "timer": 0.0}
	var left := timer - delta
	if left > 0.0:
		return {"level": level, "timer": left}
	if level >= IRRITATED:
		return {"level": ALERT, "timer": window}
	return {"level": CALM, "timer": 0.0}


## Okno pro druhý podnět (pravidlo 16): v zóně NERVOUS nebo CHAOS × `zone_factor`, jinak beze změny.
## `zone_state` = `SpreadModel.ZoneState` zóny, kde zombie stojí; záporné = bez šíření (aréna).
static func window(base: float, zone_state: int, zone_factor: float) -> float:
	if zone_state == SpreadModel.ZoneState.NERVOUS or zone_state == SpreadModel.ZoneState.CHAOS:
		return base * zone_factor
	return base


## Dosah kroku hráče, který spustí CHASE (pravidlo 15): na úrovni 2 `irritated_range`, nikdy méně než
## běžný `base`. Platí jen pro krok hráče bez plížení, to hlídá `ZombieBrain.step_starts_chase`.
static func step_chase_range(base: float, irritated_range: float, level: int) -> float:
	return maxf(base, irritated_range) if level >= IRRITATED else base


## Typ zdroje podnětu pro `Events.zombie_irritated` a záznam: světlo, nebo druh hluku (`ZombieBrain.NoiseSource`).
static func source_name(kind: int, lure: int) -> StringName:
	if lure == Brain.Lure.LIGHT:
		return &"light"
	match kind:
		Brain.NoiseSource.PLAYER:
			return &"player"
		Brain.NoiseSource.ZOMBIE:
			return &"zombie"
		Brain.NoiseSource.WORLD:
			return &"world"
	return &"other"
