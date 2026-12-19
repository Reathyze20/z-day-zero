extends Node
## Globální sběrnice signálů. Systémy o sobě nemusí vědět – jeden vyšle,
## ostatní poslouchají. Nové signály přidávej sem s krátkým popisem.

## Něco udělalo hluk (kroky, rozbité okno, výstřel). Zombie poslouchají.
@warning_ignore("unused_signal")
signal noise_emitted(position: Vector3, radius: float)

## Změnil se stav zóny města (klid → nervozita → chaos → padlá).
@warning_ignore("unused_signal")
signal zone_state_changed(zone_id: StringName, new_state: int)

## Zombie chytila hráče (zástupný stav útoku; rvačka a nákaza přijdou později).
@warning_ignore("unused_signal")
signal player_grabbed(player: Node3D, zombie: Node3D)

## Kousač (instance zombie `Biter`) kousl souseda (0.0.3c). Okamžik kousnutí = čas 0 odpočtu proměny.
@warning_ignore("unused_signal")
signal neighbour_bitten(neighbour: Node3D, biter: Node3D)

## Soused změnil stav proměny (NeighbourBrain.State: zdravý → kousnutý → leží (krmení) → křeče → ztuhnutí → proměněný).
@warning_ignore("unused_signal")
signal neighbour_state_changed(neighbour: Node3D, old_state: int, new_state: int)

## Soused se proměnil, na jeho místě se aktivovala `zombie`.
@warning_ignore("unused_signal")
signal neighbour_turned(neighbour: Node3D, zombie: Node3D)

## Pokus scénáře proměny skončil (NeighbourBrain.Outcome: chycen / utekl / nezpozorován).
@warning_ignore("unused_signal")
signal attempt_finished(index: int, outcome: int)

## Kousač začal žrát souseda (0.0.3c, pravidlo 5).
@warning_ignore("unused_signal")
signal biter_feeding_started(biter: Node3D, neighbour: Node3D)

## Žeroucího kousače něco vyrušilo (pravidlo 13): `cause` 0 blízkost, 1 zrak, 2 hluk.
@warning_ignore("unused_signal")
signal biter_disturbed(biter: Node3D, cause: int)

## Nevyrušený kousač po proměně souseda odešel a zmizel (pravidlo 14).
@warning_ignore("unused_signal")
signal biter_left(biter: Node3D)

## Začal pokus scénáře proměny (start scény, F4, Shift+F4 = `quick`). Záznam pokusů (RunRecorder).
@warning_ignore("unused_signal")
signal attempt_started(index: int, quick: bool)

## Zombie přešla do jiného stavu automatu (ZombieBrain.State). Záznam pokusů (RunRecorder).
@warning_ignore("unused_signal")
signal zombie_state_changed(zombie: Node3D, old_state: int, new_state: int)

## Hráč uložil poznámku z hraní (F2). Záznam pokusů (RunRecorder) ji vloží mezi vzorky.
@warning_ignore("unused_signal")
signal playtest_note_added(text: String)

# --- Obrana (0.0.3d, docs/design/obrana.md) ---

## Hráč zasáhl zombii úderem nebo odstrčením. `hit` (HitInfo) nese poškození (už s bonusem
## zezadu a únavou), skutečné nové zapotácení `stagger_applied`, energii, materiál a místo zásahu
## (kolo 2: pocit zásahu, otřes kamery jen u `hit.attacker`).
@warning_ignore("unused_signal")
signal zombie_hit(zombie: Node3D, attacker: Node3D, hit: HitInfo)

## Zombie umřela (zdraví 0). Tělo leží do resetu F4.
@warning_ignore("unused_signal")
signal zombie_killed(zombie: Node3D, attacker: Node3D)

## Hráč sebral předmět do ruky.
@warning_ignore("unused_signal")
signal item_picked(player: Node3D, item: Node3D)

## Hráč položil předmět k nohám (G nebo výměna E).
@warning_ignore("unused_signal")
signal item_dropped(player: Node3D, item: Node3D)

## Předmět se rozbil (výdrž 0) a zmizel z ruky; `at` = kde byl v ruce (kolo 2: třísky a zvuk).
@warning_ignore("unused_signal")
signal item_broken(item: Node3D, at: Vector3)

## Hráč zahájil úder a zaplatil za něj staminu (BUG-22: měření pokusu ho počítá jako úder,
## i když ho chycení přeruší). `item` = předmět v ruce nebo null (odstrčení).
@warning_ignore("unused_signal")
signal melee_swing_started(player: Node3D, item: Node3D)

## Úder se vyhodnotil v okamžiku zásahu (měření pokusu, pravidlo 29): `target` = zasažená
## zombie nebo null, `aware` = zombie o hráči věděla, `noise` = poloměr hluku zásahu (0 = naprázdno).
@warning_ignore("unused_signal")
signal melee_swing(player: Node3D, item: Node3D, target: Node3D, aware: bool, noise: float)

## Úder zrušilo chycení dřív, než nastal zásah (BUG-22); `melee_swing` pro něj nepřijde.
@warning_ignore("unused_signal")
signal melee_swing_interrupted(player: Node3D, item: Node3D)

## Scénář F6 chce zombie navíc (Pozorování): seznam `[x, z, typ]`. Prázdný = odklidit.
signal scenario_crowd_requested(spots: Array)
