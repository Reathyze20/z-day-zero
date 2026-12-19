## Procedurální náklon těla podle zrychlení (Tělo a útěk, pravidlo 64).
## Čistá logika: jen obraz, nemění kolize ani `facing_yaw`. Hráč i zombie.
## Výsledek je Vector2(předklon, úklon) v radiánech ve stejném smyslu jako `rotation.x` a `rotation.z`
## vizuálu: záporný předklon = dopředu (−Z těla), záporný úklon = doprava (+X těla).
extends RefCounted


## Cílový náklon pro vodorovné zrychlení `accel` (svět, m/s²) u těla natočeného na `yaw`
## (0 = do −Z). Zrychlení `ref_accel` dá plný náklon `max_rad`; víc ho nepřekročí ani šikmo.
static func target(accel: Vector3, yaw: float, ref_accel: float, max_rad: float) -> Vector2:
	if ref_accel <= 0.0 or max_rad <= 0.0:
		return Vector2.ZERO
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var flat := Vector3(accel.x, 0.0, accel.z)
	var lean := Vector2(-flat.dot(forward), -flat.dot(right)) * (max_rad / ref_accel)
	return lean.limit_length(max_rad)


## Exponenciální přiblížení k cíli rychlostí `speed` (1/s), nezávislé na snímkové frekvenci.
static func step(current: Vector2, goal: Vector2, speed: float, delta: float) -> Vector2:
	if delta <= 0.0 or speed <= 0.0:
		return current
	return current.lerp(goal, 1.0 - exp(-speed * delta))
