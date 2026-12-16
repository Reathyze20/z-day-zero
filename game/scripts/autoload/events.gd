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
