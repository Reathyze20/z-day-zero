class_name BarricadeLogic
extends RefCounted
## Čistá logika barikád (0.0.7 Domov, docs/design/domov.md): výdrž otvoru (pravidla 2, 5), blokování
## otvoru nábytkem (17, 18), kdo bouchá (22–25), tlačení (13), úzké místo (27, 29) a stupně čitelnosti (33).
## Uzly (`OpeningBarricade`, `Pushable`, zombie, hráč) jen drží stav a volají tyhle funkce.

const DoorLogic := preload("res://scripts/building/door_logic.gd")
const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Poslední podnět zombie pro tabulku 22: vidí / slyší hráče zblízka, hluk hráče, hluk bariéry (povolení,
## páčení, zatloukání má zdroj hráč), světlo (háček 0.0.8), hluk jiné zombie, hluk světa (bez zdroje).
enum Stimulus { NONE, PLAYER_SENSED, PLAYER_NOISE, BARRIER_NOISE, LIGHT, ZOMBIE_NOISE, WORLD_NOISE }
## Co udělá E u otvoru (pravidla 7, 9, 11): nic (E patří dveřím nebo sebrání), zatlouct, odbít, gesto „nejde“.
enum Work { NONE, BOARD, UNBOARD, DENY }


## Výchozí ladění (kap. 4); uzel `BarricadeTuning` vrací stejný tvar přes `tune()`.
static func default_tune() -> Dictionary:
	return {
		"door_hp": 20.0, "pried_factor": 0.4, "glass_hp": 4.0, "board_hp": 12.0, "boards_max": 3,
		"board_time": 2.4, "board_hits": 4, "board_noise": 14.0, "unboard_time": 1.5,
		"hp_per_kg": 1.0, "min_block_mass": 5.0,
		"push_speed": 1.6, "push_ref_mass": 20.0, "push_min_speed": 0.3, "push_max_mass": 150.0,
		"push_noise": 6.0, "push_noise_interval": 0.5,
		"block_cover": 0.6, "block_depth": 0.8, "block_items_max": 3,
		"bang_damage": 0.35, "bang_spread": 0.2, "bang_slots_door": 3, "bang_slots_window": 2,
		"break_shove": 0.6, "break_noise": 20.0, "window_climb_time": 1.2, "grab_pull": 0.6,
	}


## Základ výdrže dveří (pravidlo 2): zavřené nebo zamčené `door_hp`, vypáčené × `pried_factor`,
## otevřené a povolené 0.
static func door_base_hp(state: int, pried: bool, t: Dictionary) -> float:
	if state != DoorLogic.State.CLOSED and state != DoorLogic.State.LOCKED:
		return 0.0
	return float(t["door_hp"]) * (float(t["pried_factor"]) if pried else 1.0)


## Základ výdrže okna: celé sklo `glass_hp`, rozbité 0.
static func window_base_hp(glass_intact: bool, t: Dictionary) -> float:
	return float(t["glass_hp"]) if glass_intact else 0.0


## Součet dílů (pravidla 2 a 18): základ + prkna + nejvýš `block_items_max` největších kusů nábytku.
static func parts_hp(base: float, boards: int, furniture: Array, t: Dictionary) -> float:
	var vals: Array[float] = []
	for v: Variant in furniture:
		vals.append(float(v))
	vals.sort()
	vals.reverse()
	var sum := base + float(boards) * float(t["board_hp"])
	for i in mini(vals.size(), int(t["block_items_max"])):
		sum += vals[i]
	return sum


## Zbývající výdrž po nasčítaném poškození `damage` (nikdy záporná).
static func remaining_hp(base: float, boards: int, furniture: Array, damage: float, t: Dictionary) -> float:
	return maxf(parts_hp(base, boards, furniture, t) - damage, 0.0)


## Úder zombie (pravidla 5 a 23): nové nasčítané poškození a jestli otvor povolil. Otvor s nulovou
## výdrží dílů (otevřený, rozbitý bez prken) je průchozí a nepovoluje.
static func apply_hit(damage: float, mult: float, parts: float, t: Dictionary) -> Dictionary:
	if parts <= 0.0:
		return {"damage": damage, "broken": false}
	var d := damage + float(t["bang_damage"]) * mult
	return {"damage": d, "broken": parts - d <= 0.0}


## Osobní násobič úderu (pravidlo 23): 1 ± `spread` ze seedu zombie (deterministický, bez stavu).
static func bang_multiplier(seed_value: int, spread: float) -> float:
	var h := hash(seed_value * 7919 + 17)
	var u := float(absi(h) % 10001) / 10000.0
	return 1.0 + (u * 2.0 - 1.0) * spread


## Pravidlo 17: blokuje věc otvor? Otvor: střed `center`, jednotková tečna `tangent` (podél stěny), šířka
## `width`. Věc: střed `item_center`, poloviční rozměry půdorysu `item_half` (lokální X, Z), natočení `yaw`
## (kolem svislé osy jako v Godotu). Pokrytí šířky ≥ `cover` a bližší hrana do `depth` od roviny otvoru,
## z kterékoli strany. Vše na podlaze (x, z).
static func blocks_opening(center: Vector2, tangent: Vector2, width: float, item_center: Vector2,
		item_half: Vector2, yaw: float, cover: float, depth: float) -> bool:
	if width <= 0.0:
		return false
	var t := tangent.normalized()
	var n := Vector2(-t.y, t.x)
	var ax := Vector2(cos(yaw), -sin(yaw)) * item_half.x
	var az := Vector2(sin(yaw), cos(yaw)) * item_half.y
	var rel := item_center - center
	var t_mid := rel.dot(t)
	var t_ext := absf(ax.dot(t)) + absf(az.dot(t))
	var n_mid := rel.dot(n)
	var n_ext := absf(ax.dot(n)) + absf(az.dot(n))
	var lo := maxf(t_mid - t_ext, -width * 0.5)
	var hi := minf(t_mid + t_ext, width * 0.5)
	if (hi - lo) / width < cover - 0.0001:
		return false
	var gap := maxf(absf(n_mid) - n_ext, 0.0)
	return gap <= depth + 0.0001


## Pravidlo 22: bouchá zombie ve stavu `state` s posledním podnětem `stimulus` do otvoru?
## CHASE jen za hráčem, INVESTIGATE za hlukem hráče, bariéry nebo světlem; ostatní obejdou.
static func should_bang(state: int, stimulus: int) -> bool:
	match state:
		Brain.State.CHASE:
			return stimulus == Stimulus.PLAYER_SENSED or stimulus == Stimulus.PLAYER_NOISE
		Brain.State.INVESTIGATE:
			return stimulus == Stimulus.PLAYER_SENSED or stimulus == Stimulus.PLAYER_NOISE \
				or stimulus == Stimulus.BARRIER_NOISE or stimulus == Stimulus.LIGHT
	return false


## Podnět z druhu zdroje hluku (`Brain.NoiseSource`, pravidlo 87).
static func stimulus_of_noise(kind: int) -> int:
	match kind:
		Brain.NoiseSource.PLAYER:
			return Stimulus.PLAYER_NOISE
		Brain.NoiseSource.OTHER:
			return Stimulus.BARRIER_NOISE
		Brain.NoiseSource.ZOMBIE:
			return Stimulus.ZOMBIE_NOISE
		Brain.NoiseSource.WORLD:
			return Stimulus.WORLD_NOISE
	return Stimulus.NONE


## Pravidlo 24: kolik bouchání zbývá v čase `now`, když poslední podnět „ano“ přišel v `lure_clock`.
static func bang_time_left(now: float, lure_clock: float, bang_time: float) -> float:
	return clampf(bang_time - (now - lure_clock), 0.0, bang_time)


## Pravidlo 25: zabere slot u otvoru pro `who` (id). `holders` se mění na místě. Vrací true, když `who`
## slot má (už měl, nebo byl volný).
static func slot_claim(holders: Array, who: int, slots: int) -> bool:
	if holders.has(who):
		return true
	if holders.size() >= slots:
		return false
	holders.append(who)
	return true


static func slot_release(holders: Array, who: int) -> void:
	holders.erase(who)


## Pravidlo 8: kolik úderů kladiva padne v úseku [t0, t1) úkonu dlouhého `time` s `hits` údery.
## Údery jsou v časech k × time / hits (k = 0 … hits − 1), první tedy hned při stisku.
static func hammer_hits(t0: float, t1: float, time: float, hits: int) -> int:
	if hits <= 0 or time <= 0.0 or t1 <= t0:
		return 0
	var step := time / float(hits)
	var n := 0
	for k in hits:
		var at := float(k) * step
		if at >= t0 - 0.000001 and at < t1 - 0.000001:
			n += 1
	return n


## Pravidla 7, 9, 11: úkon E u otvoru. `plank` = v ruce prkno (tag `barricade`), `hammer` = má předmět
## s tagem `hammer`, `door_state` = `DoorLogic.State` (u okna −1). Dveře OPEN zatlouct nejde (E je zavře),
## povolené (BROKEN) také ne (oprava je mimo rozsah). Odbíjí se jen dveře a jen bez prkna v ruce.
static func work_kind(plank: bool, hammer: bool, is_door: bool, door_state: int, boards: int,
		boards_max: int) -> int:
	var closed := not is_door or door_state == DoorLogic.State.CLOSED or door_state == DoorLogic.State.LOCKED
	if plank:
		if not closed:
			return Work.NONE
		if not hammer or boards >= boards_max:
			return Work.DENY
		return Work.BOARD
	if is_door and boards > 0:
		return Work.UNBOARD if hammer else Work.DENY
	return Work.NONE
