extends RefCounted
## Hřiště (2026-12-16): náhodná místa pro zombie. Čistá logika bez scény, ať jde testovat.

## Kolikrát nejvýš zkusí náhodné místo pro všechny body dohromady.
const MAX_TRIES: int = 4000


## `count` náhodných bodů (y = 0) uvnitř čtverce ±(`half` - `clearance`), mimo kvádry `walls`
## ([střed X, střed Z, šířka X, hloubka Z, výška], jako `WALLS` arény) zvětšené o `clearance`,
## aspoň `min_player_dist` od `player_pos` a `min_spacing` od sebe (vše vodorovně).
## Stejné `layout_seed` = stejné body. Když se dost míst nenajde, vrátí méně.
static func pick_spawn_points(layout_seed: int, count: int, player_pos: Vector3, min_player_dist: float,
		min_spacing: float, walls: Array, half: float, clearance: float) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed
	var points: Array[Vector3] = []
	var limit := half - clearance
	var tries := 0
	while points.size() < count and tries < MAX_TRIES:
		tries += 1
		var p := Vector3(rng.randf_range(-limit, limit), 0.0, rng.randf_range(-limit, limit))
		if is_spawn_ok(p, points, player_pos, min_player_dist, min_spacing, walls, clearance):
			points.append(p)
	return points


## Je `p` volné místo: daleko od hráče, od už vybraných bodů a mimo kvádry (s odstupem)?
static func is_spawn_ok(p: Vector3, taken: Array[Vector3], player_pos: Vector3, min_player_dist: float,
		min_spacing: float, walls: Array, clearance: float) -> bool:
	if _flat(p, player_pos) < min_player_dist:
		return false
	for q in taken:
		if _flat(p, q) < min_spacing:
			return false
	for w: Array in walls:
		if absf(p.x - float(w[0])) < float(w[2]) * 0.5 + clearance \
				and absf(p.z - float(w[1])) < float(w[3]) * 0.5 + clearance:
			return false
	return true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Natočení zombie na startu: zády k hráči, odchylka `t` (-1 .. 1) = ±90°. Hráč je tak vždy mimo
## kužel zraku (poloviční úhel < 90°), i když stojí v dosahu. Konvence yaw jako `zombie.gd` `_yaw_to`.
static func spawn_yaw(at: Vector3, player_pos: Vector3, t: float) -> float:
	var away := atan2(player_pos.x - at.x, player_pos.z - at.z)
	return wrapf(away + clampf(t, -1.0, 1.0) * PI * 0.5, -PI, PI)
