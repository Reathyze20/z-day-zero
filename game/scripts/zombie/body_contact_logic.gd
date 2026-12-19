extends RefCounted
## Nejbližší sousedka tělem (docs/design/zivy_svet.md, pravidla 20 až 22): zakopnutí o padlou a
## odstrčení v hloučku. Jen `static func`; stav (páry, čas zablokování, cooldowny) drží
## `scenes/zombie/zombie_live_body.gd`. Nic z toho nevydává hluk ani řev (pravidlo 22).

## Zakopne jen zombie rychlejší než tohle (m/s, pravidlo 20).
const TRIP_MIN_SPEED: float = 2.5
## Zablokovaná = jede pomaleji než tenhle podíl chtěné rychlosti (pravidlo 21).
const BLOCK_RATIO: float = 0.3
## Pod touhle chtěnou rychlostí (m/s) zombie nikam nejde, takže ani není zablokovaná.
const MIN_WANTED: float = 0.3
## Dotek dvou zombií pro odstrčení (m) a délka bočního posunu (s), pravidlo 21.
const SHOVE_TOUCH: float = 0.8
const SHOVE_TIME: float = 0.25


## Zakopne zombie o ležící (pravidlo 20)? Rychlost nad 2,5 m/s, do `radius` od ní, a jen jednou
## na dvojici (`already`).
static func trips(speed: float, dist: float, radius: float, already: bool) -> bool:
	return speed > TRIP_MIN_SPEED and dist <= radius and not already


## Spadne zakopnutá místo zapotácení? Hod `r` pod `fall_chance` a pád smí nastat (`allowed`:
## cooldowny a výjimky pravidel 4 a 5), jinak jen zapotácení.
static func trip_falls(r: float, fall_chance: float, allowed: bool) -> bool:
	return allowed and r < fall_chance


## Jak dlouho (s) je zombie zablokovaná (pravidlo 21): roste, dokud jede pod 30 % chtěné rychlosti,
## jinak se nuluje. `wanted` = rychlost, kterou chce mozek (ve dveřích čekající chce 0).
static func blocked_time(prev: float, speed: float, wanted: float, delta: float) -> float:
	if wanted < MIN_WANTED or speed >= BLOCK_RATIO * wanted:
		return 0.0
	return prev + delta


## Odstrčí sousedka zablokovanou zombii (pravidlo 21)? Dotýkají se, zombie je aspoň `block_time`
## zablokovaná, sousedka se hýbe a je rychlejší, a obě jsou mimo `tune_shove_cooldown`.
static func shoved(dist: float, blocked_t: float, block_time: float, speed: float, other_speed: float,
		ready: bool, other_ready: bool) -> bool:
	return dist <= SHOVE_TOUCH and blocked_t >= block_time and other_speed >= MIN_WANTED \
		and other_speed > speed and ready and other_ready


## Boční posun odstrčené (m/s): kolmo na pohyb strkající, na stranu, kde odstrčená stojí; přímo
## v cestě doprava. Strkající nezpomalí (posun dostane jen odstrčená).
static func shove_velocity(pusher_vel: Vector3, pusher_pos: Vector3, shoved_pos: Vector3, speed: float) -> Vector3:
	var fwd := Vector3(pusher_vel.x, 0.0, pusher_vel.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(shoved_pos.x - pusher_pos.x, 0.0, shoved_pos.z - pusher_pos.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var rel := Vector3(shoved_pos.x - pusher_pos.x, 0.0, shoved_pos.z - pusher_pos.z)
	if rel.dot(side) < 0.0:
		side = -side
	return side * speed
