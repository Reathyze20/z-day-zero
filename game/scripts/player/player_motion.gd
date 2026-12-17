extends RefCounted
## Vodorovný pohyb hráče podle čtyř zrychlení (Tělo a útěk, pravidlo 70). Čistá logika bez scény,
## volá ji `Player._physics_process`; čísla ladí `Player.tune_accel_*`, `tune_decel`, `tune_reverse_accel`.
##
## Rychlost se rozloží podle požadovaného směru:
## - složka podél směru: pod chůzí roste o `accel_initial`, nad chůzí o `accel`, nad cílem klesá o `decel`,
## - složka kolmá na směr (zatáčka) mizí o `reverse_accel`,
## - složka proti směru (obrat) mizí o `reverse_accel` a zároveň se rozjíždí nový směr (`accel_initial`),
##   obě síly působí naráz jako u zatáčky, kde kolmá složka mizí a podélná roste současně.
## Bez požadovaného směru (puštěné klávesy) celá rychlost klesá o `decel`.


## Laditelná čísla pro `accel_step` (m/s²).
static func params(accel_initial: float, accel: float, decel: float, reverse_accel: float) -> Dictionary:
	return {"accel_initial": accel_initial, "accel": accel, "decel": decel, "reverse_accel": reverse_accel}


## Jeden krok vodorovné rychlosti. `desired` = směr × cílová rychlost (nulový = zastavit), `walk_speed` =
## hranice mezi rozjezdem a zrychlením. Svislá složka `velocity` se ignoruje (výsledek má y = 0).
static func accel_step(velocity: Vector3, desired: Vector3, walk_speed: float, p: Dictionary,
		delta: float) -> Vector3:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	var flat_desired := Vector3(desired.x, 0.0, desired.z)
	var target := flat_desired.length()
	if target < 0.0001:
		return v.move_toward(Vector3.ZERO, float(p["decel"]) * delta)
	var dir := flat_desired / target
	var along := v.dot(dir)
	var side := (v - dir * along).move_toward(Vector3.ZERO, float(p["reverse_accel"]) * delta)
	return dir * along_step(along, target, walk_speed, p, delta) + side


## Složka rychlosti podél požadovaného směru po kroku `delta` (může začít záporná = obrat).
static func along_step(along: float, target: float, walk_speed: float, p: Dictionary, delta: float) -> float:
	var initial := float(p["accel_initial"])
	if along > target:
		return maxf(target, along - float(p["decel"]) * delta)
	var t := delta
	if along < 0.0:
		var rate := float(p["reverse_accel"]) + initial
		var need := -along / rate
		if need >= t:
			return along + rate * t
		along = 0.0
		t -= need
	var cap := minf(walk_speed, target)
	if along < cap:
		var need := (cap - along) / initial
		if need >= t:
			return along + initial * t
		along = cap
		t -= need
	return minf(target, along + float(p["accel"]) * t)



## Pravidlo 71: rychlost po přeskoku (a budoucím ramenu, pravidlo 48) nikdy nad cílem režimu, který hráč
## drží po akci (`mode_target`, m/s); pomalejší rychlost se nezvětší.
static func exit_speed(speed_before: float, mode_target: float) -> float:
	return clampf(speed_before, 0.0, maxf(mode_target, 0.0))
