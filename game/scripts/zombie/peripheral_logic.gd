extends RefCounted
## Čistá logika periferního vidění a signálu pozornosti (docs/design/periferni_videni.md, sekce 3
## a 8). Jen `static func`, ať jde testovat bez scény. `ZombieBrain.can_see` a `next_state` se
## nemění: zahlédnutí je podnět jako slyšený hluk, ohlédnutí je podstav INVESTIGATE.

const Brain := preload("res://scripts/zombie/zombie_brain.gd")


## Je cíl v pásmu periferie (pravidlo 1)? Úhel od směru pohledu je nad středním kuželem
## a nejvýš `peri_half_rad`, na obě strany. Vodorovně, dosah řeší `can_glimpse`.
static func in_band(eye_pos: Vector3, view_yaw: float, target_pos: Vector3, center_half_rad: float,
		peri_half_rad: float) -> bool:
	var to := Vector2(target_pos.x - eye_pos.x, target_pos.z - eye_pos.z)
	if to.length_squared() < 0.000001:
		return false
	var forward := Vector2(-sin(view_yaw), -cos(view_yaw))
	var angle := absf(forward.angle_to(to))
	return angle > center_half_rad and angle <= peri_half_rad


## Dosah periferie (pravidlo 2): při plížení `min(sneak_range, base)`, plížení ho nikdy nezvětší.
static func peripheral_range(base: float, sneak_range: float, sneaking: bool) -> float:
	return minf(sneak_range, base) if sneaking else base


## Zahlédne periferie hráče v tomto snímku (pravidla 1–4)? V pásmu, v dosahu, v pohybu aspoň
## `min_speed` a bez zdi mezi nimi. Dosah 0 periferii vypne.
static func can_glimpse(eye_pos: Vector3, view_yaw: float, target_pos: Vector3, target_speed: float,
		center_half_rad: float, peri_half_rad: float, range_m: float, min_speed: float,
		wall_between: bool) -> bool:
	if wall_between or range_m <= 0.0 or target_speed < min_speed:
		return false
	var d := Vector2(target_pos.x - eye_pos.x, target_pos.z - eye_pos.z).length()
	if d > range_m:
		return false
	return in_band(eye_pos, view_yaw, target_pos, center_half_rad, peri_half_rad)


## Měřič zahlédnutí (pravidlo 6): roste o `delta`, když periferie hráče vidí, jinak klesá
## o `delta × decay`, nejníž na 0.
static func step_meter(meter: float, glimpsing: bool, delta: float, decay: float) -> float:
	if glimpsing:
		return meter + delta
	return maxf(meter - delta * decay, 0.0)


## Koho zombie zahlédla (pravidla 7 a 18): index hráče s nejvyšším měřičem nad prahem, při shodě
## nejbližšího. −1 = nikdo.
static func pick_glimpsed(meters: Array, distances: Array, notice_time: float) -> int:
	var best := -1
	for i in meters.size():
		var m := float(meters[i])
		if m < notice_time:
			continue
		if best < 0 or m > float(meters[best]) \
				or (is_equal_approx(m, float(meters[best])) and float(distances[i]) < float(distances[best])):
			best = i
	return best


## Platí periferie (pravidla 15 a 16)? Ne v CHASE a ATTACK, při omámení ani u neaktivní nebo
## vstávající zombie (`active` = aktivní a dovstávala).
static func active_in(state: Brain.State, dazed: bool, active: bool) -> bool:
	if dazed or not active:
		return false
	return state != Brain.State.CHASE and state != Brain.State.ATTACK


# --- Signál pozornosti (sekce 3F, pravidla 26–30) ---

## Smí se signál zahrát (pravidlo 26)? `state` = stav, do kterého zombie právě přešla (nebo WANDER
## u GLANCE). Ne v CHASE, ATTACK, při omámení a u neaktivní zombie; mezi dvěma signály aspoň
## `cooldown` s (`since_last` = s od posledního).
static func alert_allowed(state: Brain.State, dazed: bool, active: bool, since_last: float,
		cooldown: float) -> bool:
	if not active_in(state, dazed, active):
		return false
	return since_last >= cooldown


## Náklon kapsle bez kosti hlavy ke zdroji (pravidlo 28). `rel_yaw` = úhel zdroje od směru těla
## (kladný doleva, jako yaw). Vrací (rotation.x, rotation.z) uzlu `Visual`: −x = předklon,
## +z = úklon doleva.
static func alert_lean(rel_yaw: float, amount: float) -> Vector2:
	return Vector2(-cos(rel_yaw) * amount, sin(rel_yaw) * amount)


## Jak dlouho zombie po zahlédnutí stojí (pravidla 9 a 27): zaražení + otočení těla o `turn_angle`
## rychlostí `turn_speed` + dívání `look_time`. Zaražení se jen přičítá.
static func look_back_stand_time(freeze: float, turn_angle: float, turn_speed: float, look_time: float) -> float:
	var turn := absf(turn_angle) / turn_speed if turn_speed > 0.0 else 0.0
	return maxf(freeze, 0.0) + turn + look_time


## Krok ohlédnutí (pravidlo 9). `held` = jak dlouho se už dívá (s), −1 = ještě se otáčí. Dívání
## začne, když chyba natočení těla klesne pod `reached` (rad); ohlédnutí končí v `look_time`.
static func look_back_step(held: float, facing_error: float, reached: float, delta: float) -> float:
	if held < 0.0:
		return 0.0 if absf(facing_error) <= reached else -1.0
	return held + delta


## Reakční doba středního kužele (pravidlo 6 `infikovany.md`) za jeden snímek. Během zaražení
## (`freezing`, pravidlo 27, BUG-28) stojí: hlava se ke zdroji otočí, ale reakce začne běžet až po
## zaražení, takže signál CHASE nezrychlí. Kdo není vidět, má reakci od nuly.
static func notice_step(progress: float, sees: bool, freezing: bool, delta: float) -> float:
	if not sees:
		return 0.0
	return progress if freezing else progress + delta
