extends RefCounted
## Buffer vstupu a tabulka stav × vstup (Tělo a útěk, pravidla 66 a 67). Čistá logika bez scény.
## Stisk, který nejde provést hned, ale zámek skončí do `buffer` s (`Player.tune_input_buffer`), se uloží
## do místa (`slot`) a provede první snímek, kdy to jde; jinak se zahodí s gestem „nejde“ (pravidlo 65).
## Akce tělem (mezerník, LMB, RMB, E) mají jedno místo u hráče, Q/R vlastní místo u kamery.

## Zamčený stav hráče (řádky tabulky 67). ACTION = běží švih, kop nebo sebrání.
enum State { FREE, ACTION, AIM, HITSTOP, VAULT, CAMERA, STAGGER, GRABBED }
## Vstup (sloupce tabulky 67). SPRINT není v tabulce, je jen druh gesta (Shift u vyčerpaného hráče).
enum Action { VAULT, ATTACK, KICK, INTERACT, CAMERA, SPRINT }
## Buňka tabulky: P = provést, O = odložit podle 66, Z = zahodit bez gesta.
enum Cell { EXECUTE, DEFER, DISCARD }
## Co udělat se stiskem teď: provést, uložit do místa, zahodit s gestem, zahodit bez gesta.
enum Result { EXECUTE, DEFER, DROP, DISCARD }
## Osud stisku pro měření (pravidlo 89, `Events.press_resolved`): odložen, z bufferu proveden, zahozen.
enum Outcome { DEFERRED, BUFFERED, DROPPED }
## Názvy akcí pro záznam a [auto] řádek (pořadí podle `Action`).
const ACTION_NAMES: PackedStringArray = ["vault", "attack", "kick", "interact", "camera", "sprint"]

## Řádky podle `State`, sloupce mezerník, LMB, RMB, E, Q/R. „Obrana beze změny“ (LMB v nápřahu,
## LMB a RMB při chycení) = provést: stisk dostane dosavadní obsluha. RMB a E v nápřahu = provést:
## nápřah se zruší a provede se kop / sebrání (pravidla 92 a 108).
const TABLE: Array = [
	[Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE],  # FREE
	[Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.EXECUTE],  # ACTION
	[Cell.DEFER, Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE],  # AIM
	[Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.DEFER],  # HITSTOP
	[Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.EXECUTE],  # VAULT
	[Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE, Cell.EXECUTE, Cell.DEFER],  # CAMERA
	[Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.DEFER, Cell.EXECUTE],  # STAGGER
	[Cell.DISCARD, Cell.EXECUTE, Cell.EXECUTE, Cell.DISCARD, Cell.EXECUTE],  # GRABBED
]


## Buňka tabulky 67 pro stav `state` a vstup `action` (SPRINT a neznámé = provést).
static func cell(state: int, action: int) -> int:
	if state < 0 or state >= TABLE.size() or action < 0 or action > Action.CAMERA:
		return Cell.EXECUTE
	return int(TABLE[state][action])


## Pravidlo 66: co udělat se stiskem `action` ve stavu `state`, když zámek skončí za `lock_left` s
## (INF = neznámo, třeba držený nápřah) a buffer je `buffer` s (0 = bez bufferu).
static func decide(state: int, action: int, lock_left: float, buffer: float) -> int:
	match cell(state, action):
		Cell.DISCARD:
			return Result.DISCARD
		Cell.DEFER:
			return Result.DEFER if lock_left <= buffer + 0.000001 else Result.DROP
	return Result.EXECUTE


## Buffer (s) pro stisk `action`: přeskok má vlastní delší `vault` (pravidlo 94, doběh k hraně, která
## blikla), ostatní akce `input` (pravidlo 66).
static func buffer_for(action: int, input: float, vault: float) -> float:
	return vault if action == Action.VAULT else input


## Rezerva navíc k bufferu (s), ať uložený stisk přežije aspoň snímek, ve kterém zámek končí.
const GRACE: float = 0.02


## Prázdné místo: `action` −1 = nic, `left` zbývající čas (s), `expired` akce, která tento krok
## propadla (−1 = nic; volající pak ukáže gesto „nejde“).
static func empty_slot() -> Dictionary:
	return {"action": -1, "left": 0.0, "expired": -1}


## Uloží stisk `action` (novější přepíše starší) na `buffer` s.
static func store(slot: Dictionary, action: int, buffer: float) -> Dictionary:
	var s := slot.duplicate()
	s["action"] = action
	s["left"] = maxf(buffer, 0.0) + GRACE
	s["expired"] = -1
	return s


## Posune místo o `delta` s; po vypršení ho vyprázdní a jednou nahlásí propadlou akci v `expired`.
static func tick(slot: Dictionary, delta: float) -> Dictionary:
	var s := slot.duplicate()
	s["expired"] = -1
	if int(s["action"]) < 0:
		return s
	s["left"] = float(s["left"]) - delta
	if float(s["left"]) < 0.0:
		s["expired"] = int(s["action"])
		s["action"] = -1
		s["left"] = 0.0
	return s


## Drží místo stisk `action`?
static func holds(slot: Dictionary, action: int) -> bool:
	return int(slot["action"]) == action


static func clear(slot: Dictionary) -> Dictionary:
	var s := slot.duplicate()
	s["action"] = -1
	s["left"] = 0.0
	return s


## Řádek tabulky 67 pro hráče. Víc zámků naráz: chycen > hit-stop > přeskok > vrávorání > akce
## (švih, kop, sebrání) > nápřah > volný. Rotaci kamery řeší kamera sama (týká se jen Q/R).
static func player_state(grabbed: bool, frozen: bool, vaulting: bool, staggered: bool, action_running: bool,
		aiming: bool) -> int:
	if grabbed:
		return State.GRABBED
	if frozen:
		return State.HITSTOP
	if vaulting:
		return State.VAULT
	if staggered:
		return State.STAGGER
	if action_running:
		return State.ACTION
	if aiming:
		return State.AIM
	return State.FREE


## Gesto „nejde“ (pravidlo 65): posun vizuálu do strany (m) v čase `elapsed` od stisku. Půlvlna sinu:
## za `time` s cukne o `shake` m a vrátí se.
static func deny_offset(elapsed: float, time: float, shake: float) -> float:
	if time <= 0.0 or elapsed <= 0.0 or elapsed >= time:
		return 0.0
	return shake * sin(PI * elapsed / time)
