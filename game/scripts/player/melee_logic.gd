extends RefCounted
## Čistá logika boje zblízka (0.0.3d Obrana, docs/design/obrana.md): výběr cíle v kuželu,
## výběr předmětu k sebrání, unavený úder, zapotácení s odolností, opotřebení. Bez scény.
## Směr: yaw 0 = do -Z (stejně jako hráč a zombie), vzdálenosti jsou vodorovné.

## „Ve směru natočení“ pro sebrání: ±90° (pravidlo 5), stupně celkem.
const PICKUP_FRONT_ARC: float = 180.0
## Kliknutí v posledních tolika s cyklu se zapamatuje (pravidlo 10).
const CLICK_BUFFER: float = 0.15
## Předmět praská při výdrži ≤ tolika z plné (pravidlo 25).
## Odstupy za zády hráče pro upuštění u zdi (BUG-18), m.
const DROP_BACK_STEPS: Array[float] = [0.25, 0.5, 0.75]
const CRACK_FRACTION: float = 0.25

const Brain := preload("res://scripts/zombie/zombie_brain.gd")

## Připravený úder (sekce 12.3, pravidla 82–84): švihnout hned, počkat, nebo švihnout po čekání.
enum ReadyStep { SWING_NOW, WAIT, SWING_TIMEOUT }
## Fáze úderu: nic, připravený úder čeká (12.3), běží cyklus švihu.
enum SwingPhase { IDLE, READY, SWING }
## Stav výseče dosahu (pravidlo 89), pozdější má přednost.
enum ArcState { NORMAL, IN_REACH, READY, FLASH }
## Zóna zásahu (kolo 2B, pravidla 40–57): pořadí odpovídá pruhu indikátoru odspodu.
enum Zone { LEGS, TORSO, HEAD }
## Sražená zombie (kolo 2B, pravidla 58–60): stojí, padá, leží, vstává.
enum DownPhase { NONE, FALL, LIE, RISE }


## Je bod `pos` v kuželu úderu: do `reach` m a nejvýš `arc_deg` / 2 od natočení?
static func in_arc(origin: Vector3, facing_yaw: float, pos: Vector3, reach: float, arc_deg: float) -> bool:
	var to := Vector2(pos.x - origin.x, pos.z - origin.z)
	var d := to.length()
	if d > reach:
		return false
	if d < 0.0001:
		return true
	var forward := Vector2(-sin(facing_yaw), -cos(facing_yaw))
	return absf(forward.angle_to(to)) <= deg_to_rad(arc_deg) * 0.5


## Index cíle úderu (pravidlo 12, kolo 2 pravidlo 37): nejbližší v kuželu a do dosahu
## + `tolerance`, který nemá zeď mezi (`blocked[i]`). -1 = máchnutí naprázdno.
static func select_target(origin: Vector3, facing_yaw: float, positions: Array[Vector3], blocked: Array,
		reach: float, arc_deg: float, tolerance: float = 0.0) -> int:
	var best := -1
	var best_d := INF
	var limit := reach + maxf(tolerance, 0.0)
	for i in positions.size():
		if blocked[i] or not in_arc(origin, facing_yaw, positions[i], limit, arc_deg):
			continue
		var d := _flat(origin, positions[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Index předmětu k sebrání (pravidlo 5): do `radius` m má přednost nejbližší ve směru
## natočení (±90°), jinak nejbližší vůbec. -1 = nic v dosahu.
## `blocked[i]` = mezi hráčem a předmětem je zeď (BUG-18), takový předmět sebrat nejde.
static func choose_pickup(origin: Vector3, facing_yaw: float, positions: Array[Vector3], radius: float,
		blocked: Array = []) -> int:
	var front := -1
	var front_d := INF
	var any := -1
	var any_d := INF
	for i in positions.size():
		var d := _flat(origin, positions[i])
		if d > radius or (i < blocked.size() and bool(blocked[i])):
			continue
		if d < any_d:
			any_d = d
			any = i
		if in_arc(origin, facing_yaw, positions[i], radius, PICKUP_FRONT_ARC) and d < front_d:
			front_d = d
			front = i
	return front if front >= 0 else any


## Místa, kam jde upustit předmět (BUG-18), v pořadí přednosti: `ahead` m před hráčem,
## u nohou a pak kousek za zády (aby dlouhý předmět u zdi nestrčil do zdi).
static func drop_candidates(origin: Vector3, facing_yaw: float, ahead: float) -> Array[Vector3]:
	var forward := Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))
	var result: Array[Vector3] = [origin + forward * ahead, origin]
	for back: float in DROP_BACK_STEPS:
		result.append(origin - forward * back)
	return result


## První volné místo z `drop_candidates` (`blocked[i]` = zeď v cestě nebo předmět by byl ve zdi).
## Když není volné žádné, leží u nohou hráče (druhé místo).
static func pick_drop_point(candidates: Array[Vector3], blocked: Array) -> Vector3:
	for i in candidates.size():
		if i >= blocked.size() or not bool(blocked[i]):
			return candidates[i]
	return candidates[1] if candidates.size() > 1 else candidates[0]


## Statistiky jednoho úderu (pravidlo 14): unavený úder má poškození × `tired_damage`
## a cyklus × `tired_slowdown`. `tune` = {tired_damage, tired_slowdown}. Vrací kopii `stats`
## s upraveným poškozením a cyklem a klíčem `tired`.
static func swing_profile(stats: Dictionary, tired: bool, tune: Dictionary) -> Dictionary:
	var result := stats.duplicate()
	result["tired"] = tired
	if tired:
		var slowdown := float(tune["tired_slowdown"])
		result["damage"] = float(stats["damage"]) * float(tune["tired_damage"])
		if bool(stats.get("hit_ends", false)):
			# Pravidlo 110: únava prodlužuje připravenost a cyklus minutí, čas do zásahu ne.
			var hit_time := float(stats["hit_time"])
			result["rearm"] = float(stats["rearm"]) * slowdown
			result["cycle"] = hit_time + float(result["rearm"])
			result["miss_cycle"] = hit_time + (float(stats["miss_cycle"]) - hit_time) * slowdown
		else:
			result["cycle"] = float(stats["cycle"]) * slowdown
	return result


## Poškození zásahu (pravidlo 18): zombie, která o hráči neví, dostane × `unaware_mult`.
static func hit_damage(damage: float, unaware: bool, unaware_mult: float) -> float:
	return damage * unaware_mult if unaware else damage


## Pilíř 2 (obrana, pravidlo 70): nejkratší čistý čas zabití vědomé zombie (s). Pevná mez, ne ladění.
const PILLAR_MIN_KILL_TIME: float = 2.0


## Pravidlo 102: kolik ran do trupu vědomé zombie má potřebovat lehká zbraň. Nejméně `min_hits`,
## a aspoň tolik, aby čistý čas zabití ((rány − 1) × cyklus + čas do zásahu) nespadl pod pilíř 2.
## Rychlá zbraň tak dostane víc ran, pomalá méně.
static func light_hits(cycle: float, hit_time: float, min_hits: int) -> int:
	var by_time := ceili((PILLAR_MIN_KILL_TIME - hit_time) / maxf(cycle, 0.001) - 0.000001) + 1
	return maxi(min_hits, by_time)


## Rezerva v počtu ran (pravidlo 102): poškození = zdraví / (rány − rezerva), takže zaokrouhlení vyjde
## přesně na `light_hits` a rána do hlavy nože (× 1,1) nezabije o ránu dřív.
const LIGHT_HITS_MARGIN: float = 0.2


## Poškození rány do trupu bez zóny a únavy (pravidlo 102). Lehká zbraň (`stats.light`) zabije vědomou
## zombii s `params.health` za `light_hits(...)` ran, `params.light_hits` 0 = vypnuto. Silnější ránu
## nesnižuje, ostatní zbraně vrací `stats.damage` beze změny.
static func light_damage(stats: Dictionary, params: Dictionary) -> float:
	var damage := float(stats["damage"])
	var min_hits := int(params.get("light_hits", 0))
	if min_hits <= 0 or not bool(stats.get("light", false)):
		return damage
	var hits := light_hits(float(stats["cycle"]), float(stats["hit_time"]), min_hits)
	return maxf(damage, float(params["health"]) / (float(hits) - LIGHT_HITS_MARGIN))


## Pravidlo 102 (dokročení): pohyb kláves, jehož směr k zombii má kosinus pod touto mezí, je „pryč“
## a dokročení zruší. Úkrok do strany (kosinus kolem 0) se sčítá, couvání i šikmo pryč (−0,7) ruší.
const FOLLOWUP_AWAY_COS: float = -0.3


## Pravidlo 102: táhne pohyb kláves `move_dir` pryč od zombie ve směru `to_target` (XZ)?
static func followup_away(move_dir: Vector3, to_target: Vector3) -> bool:
	var m := Vector2(move_dir.x, move_dir.z)
	var t := Vector2(to_target.x, to_target.z)
	if m.length_squared() < 0.0001 or t.length_squared() < 0.0001:
		return false
	return m.normalized().dot(t.normalized()) < FOLLOWUP_AWAY_COS


## Pravidlo 102: délka dokročení (m) při začátku úderu, 0 = bez dokročení. `since_hit` = čas od zásahu,
## který zombii nesrazil ani nezabil, do kliknutí (s), `window` = `tune_followup_window` (0 = vypnuto).
## `torso_item` = úder předmětem do trupu (ne nápřah do hlavy, kop ani odstrčení). Zombie na `target`
## musí být v úhlu `arc_deg` od směru úderu `yaw`; hráč dojde nejvýš o `step` a jen do vzdálenosti
## `reach` od ní. Pohyb kláves `move_dir` pryč od zombie dokročení zruší.
static func followup_step(origin: Vector3, yaw: float, target: Vector3, move_dir: Vector3, since_hit: float,
		window: float, step: float, reach: float, arc_deg: float, torso_item: bool) -> float:
	if window <= 0.0 or since_hit > window or not torso_item:
		return 0.0
	var to := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	var dist := to.length()
	if dist <= reach or not in_arc(origin, yaw, target, INF, arc_deg):
		return 0.0
	if followup_away(move_dir, to):
		return 0.0
	return minf(step, dist - reach)


## Pravidlo 102: posun dokročení v jednom snímku (m). Rovnoměrně `speed` (délka / čas do zásahu), nejvýš
## zbytek `left`, nikdy blíž než `reach` od zombie ve vzdálenosti `dist`; `away` (hráč táhne pryč) = 0.
static func followup_advance(left: float, dist: float, reach: float, speed: float, delta: float, away: bool) -> float:
	if away or left <= 0.0:
		return 0.0
	return clampf(minf(speed * delta, left), 0.0, maxf(dist - reach, 0.0))


## Pravidlo 104: je pohyb hráče ještě zpomalený úderem? Zásah (`hit_landed`) ukončí švih a po odrazu
## `rebound` s od zásahu (`since_hit`) je pohyb volný, i když další rána ještě není připravená. Minutí
## a švih do zásahu zpomalují dál.
static func move_slowed(hit_landed: bool, since_hit: float, rebound: float) -> bool:
	return not hit_landed or since_hit < rebound


## Pravidlo 108: prázdná paměť stisku po zásahu (`pending` = stisk čeká, `ok` = padl do okna dokročení).
static func hit_buffer_state() -> Dictionary:
	return {"pending": false, "ok": false}


## Pravidla 108 a 109: stisk útoku mezi zásahem a koncem připravenosti se zapamatuje (nejvýš jeden, další
## se zahodí). `since_hit` = čas od zásahu, `rebound` = odraz, `window` = `tune_followup_window`. Okno
## dokročení se počítá od konce odrazu, stisk během odrazu platí jako 0 s od jeho konce.
static func hit_buffer_press(buf: Dictionary, since_hit: float, rebound: float, window: float) -> Dictionary:
	if bool(buf["pending"]):
		return buf
	var since_rebound := maxf(since_hit - rebound, 0.0)
	return {"pending": true, "ok": window > 0.0 and since_rebound <= window}


## Násobič poškození do hlavy (pravidlo 50): 1 + `head_bonus` × (1 − s). Tupé věci víc, nůž málo.
static func head_multiplier(sharpness: float, params: Dictionary) -> float:
	return 1.0 + float(params["head_bonus"]) * (1.0 - clampf(sharpness, 0.0, 1.0))


## Účinek zásahu do zóny (kolo 2B, pravidla 50–57). `stats` = {damage, stagger, knockback} úderu
## bez únavy, `params` = `tune_*` Melee bez prefixu a `health` zasažené zombie. Poškození se násobí
## v pořadí zóna × nic netušící × unavený a ořízne stropem jedné rány (0,48 / 0,95 × zdraví).
## Vrací {damage, stagger, knockback, limp_step}. Podražení a sražení rozhoduje zombie (`knocks_down`).
static func zone_hit(stats: Dictionary, zone: int, sharpness: float, unaware: bool, tired: bool,
		params: Dictionary) -> Dictionary:
	var damage := light_damage(stats, params)
	var stagger := float(stats["stagger"])
	var knockback := float(stats["knockback"])
	var limp_step := 0.0
	match zone:
		Zone.HEAD:
			damage *= head_multiplier(sharpness, params)
			stagger = minf(float(params["stagger_max"]), stagger * float(params["head_stun"]))
			knockback *= float(params["head_knockback"])
		Zone.LEGS:
			damage *= float(params["legs_damage"])
			stagger *= float(params["legs_stagger"])
			knockback = 0.0
			limp_step = float(params["limp_per_hit"]) * (1.0 + float(params["limp_sharp"]) * clampf(sharpness, 0.0, 1.0))
	if unaware:
		damage *= float(params["unaware_damage"])
	if tired:
		damage *= float(params["tired_damage"])
	var cap := float(params["max_hit_unaware"] if unaware else params["max_hit_aware"]) * float(params["health"])
	return {"damage": minf(damage, cap), "stagger": stagger, "knockback": knockback, "limp_step": limp_step}


## Zóna rány předmětem nebo odstrčení (sekce 14, pravidla 107, 108, 110), rozhodnutá při zásahu:
## plný nápřah (`charged`) a ležící nebo vstávající zombie (`target_down`) = hlava, jinak trup.
## Prázdné ruce (`has_item` = false) jsou vždy trup. Nohy jen kopnutím (`kick_hit`).
static func strike_zone(charged: bool, target_down: bool, has_item: bool) -> Zone:
	if has_item and (charged or target_down):
		return Zone.HEAD
	return Zone.TORSO


## Účinek kopnutí (sekce 14, pravidla 109 a 52–54): poškození `kick_damage` × nic netušící ×
## unavený se stropem jedné rány, zapotácení `shove_stagger` × `legs_stagger`, bez odhozu, krok kulhání
## `limp_per_hit`. Do ležící nebo vstávající zombie (`target_down`) jen poškození. Podražení rozhoduje
## zombie (`knocks_down` s hybností `kick_impulse`). Vrací stejné klíče jako `zone_hit`.
static func kick_hit(params: Dictionary, unaware: bool, tired: bool, target_down: bool) -> Dictionary:
	var damage := float(params["kick_damage"])
	if unaware:
		damage *= float(params["unaware_damage"])
	if tired:
		damage *= float(params["tired_damage"])
	var cap := float(params["max_hit_unaware"] if unaware else params["max_hit_aware"]) * float(params["health"])
	var stagger := 0.0 if target_down else float(params["shove_stagger"]) * float(params["legs_stagger"])
	var limp_step := 0.0 if target_down else float(params["limp_per_hit"])
	return {"damage": minf(damage, cap), "stagger": stagger, "knockback": 0.0, "limp_step": limp_step}


## Pravidlo 114: kop nezastaví výpad. Zombie v nápřahu výpadu nebo ve skoku (`lunge_left` > 0), zasažená
## kopem, se nepodrazí ani nezapotácí, jen přijde o zdraví a rozkulhá se. Klik se tohoto pravidla netýká.
static func kick_holds_lunge(is_kick: bool, lunge_left: float) -> bool:
	return is_kick and lunge_left > 0.0


## Zapotácení zásahu s ohledem na pravidlo 114: kop do výpadu dá 0 (bez podlahy), jinak `stagger`.
static func kick_lunge_stagger(holds: bool, stagger: float) -> float:
	return 0.0 if holds else stagger


## Pravidlo 115: cyklus kopu. Minutý kop má navíc zotavení `miss_recovery` (stejné číslo jako minutá rána).
static func kick_cycle(base_cycle: float, hit: bool, miss_recovery: float) -> float:
	return base_cycle if hit else base_cycle + miss_recovery


## Násobič rychlosti kulhající zombie po zásahu do nohou (pravidlo 53): klesne o `step`, nejníž `floor`.
static func limp_after(limp: float, step: float, floor_value: float) -> float:
	return maxf(minf(floor_value, limp), limp - maxf(step, 0.0))


## Srazí zásah zombii na zem (pravidla 54, 59, 60, 100)? Nohy od `trip_impulse`, hlava od
## `knockdown_impulse` (hybnost p), jen když zombie neleží ani nevstává (`down`) a nemá odolnost
## po vstání. Trup nikdy.
static func knocks_down(zone: int, impulse: float, trip_impulse: float, knockdown_impulse: float, down: bool,
		immunity_left: float) -> bool:
	if down or immunity_left > 0.0:
		return false
	match zone:
		Zone.LEGS:
			return impulse >= trip_impulse
		Zone.HEAD:
			return impulse >= knockdown_impulse
	return false


## Slovo pro F3 podle zóny, která zombii poslala na zem (BUG-31): nohy = podražení, jinak sražení.
static func down_word(zone: int) -> String:
	return "PODRAŽENA" if zone == Zone.LEGS else "SRAŽENA"


## Řádek F3 nad ležící zombií (BUG-31): jak se dostala na zem a fáze („leží 1.2 s“, „padá“, „vstává“).
## `left` = zbývající čas ležení (s). Stojící zombie = prázdný text.
static func down_text(phase: int, zone: int, left: float) -> String:
	match phase:
		DownPhase.FALL:
			return "%s, padá" % down_word(zone)
		DownPhase.LIE:
			return "%s, leží %.1f s" % [down_word(zone), left]
		DownPhase.RISE:
			return "%s, vstává" % down_word(zone)
	return ""


## Fáze sražené zombie `t` s po sražení (pravidla 58 a 60): pád `fall`, ležení `lie`, vstávání `rise`,
## potom NONE (stojí a honí).
static func down_phase(t: float, fall: float, lie: float, rise: float) -> DownPhase:
	if t < fall:
		return DownPhase.FALL
	if t < fall + lie:
		return DownPhase.LIE
	if t < fall + lie + rise:
		return DownPhase.RISE
	return DownPhase.NONE


## Póza sražené zombie: 0 = stojí, 1 = leží. Pád zrychluje (t²), vstávání se nejdřív prudce zvedne
## a pak dorovná (jako vstání po proměně, `_apply_rise_pose`).
static func down_pose(t: float, fall: float, lie: float, rise: float) -> float:
	match down_phase(t, fall, lie, rise):
		DownPhase.FALL:
			var k := clampf(t / fall, 0.0, 1.0) if fall > 0.0 else 1.0
			return k * k
		DownPhase.LIE:
			return 1.0
		DownPhase.RISE:
			var left := clampf((fall + lie + rise - t) / rise, 0.0, 1.0) if rise > 0.0 else 0.0
			return left * left
	return 0.0


## Zásah se zapotácením `stagger` s (pravidla 19–20). Během zapotácení ani odolnosti se
## zapotácení neprodlužuje ani neobnovuje. Vrací {stagger_left, staggered}; `staggered`
## = zásah nově zapotácel (jen pak se použije i odhození).
static func apply_stagger(stagger_left: float, immunity_left: float, stagger: float) -> Dictionary:
	if stagger_left > 0.0 or immunity_left > 0.0 or stagger <= 0.0:
		return {"stagger_left": stagger_left, "staggered": false}
	return {"stagger_left": stagger, "staggered": true}


## Odpočet zapotácení a odolnosti. Když zapotácení v tomto kroku skončí, začne odolnost
## `immunity` s. Vrací {stagger_left, immunity_left, ended}.
static func tick_stagger(stagger_left: float, immunity_left: float, delta: float, immunity: float) -> Dictionary:
	if stagger_left > 0.0:
		var left := stagger_left - delta
		if left <= 0.0:
			return {"stagger_left": 0.0, "immunity_left": immunity, "ended": true}
		return {"stagger_left": left, "immunity_left": 0.0, "ended": false}
	return {"stagger_left": 0.0, "immunity_left": maxf(0.0, immunity_left - delta), "ended": false}


## Zásah zombie (pravidla 17, 20, 22): ubere zdraví (i během zapotácení), zapotácí podle
## `apply_stagger`; při zdraví 0 je zombie mrtvá a už se nepotácí. Odhoz `knockback` m se použije
## jen se zapotácením (sekce 12, pravidlo 80); odolnost zásah nemění (75).
## Vrací {health, stagger_left, immunity_left, staggered, killed, knockback}.
static func resolve_hit(health: float, stagger_left: float, immunity_left: float, damage: float,
		stagger: float, knockback: float = 0.0) -> Dictionary:
	var left := maxf(0.0, health - damage)
	if left <= 0.0:
		return {"health": 0.0, "stagger_left": 0.0, "immunity_left": 0.0, "staggered": false, "killed": true,
			"knockback": 0.0}
	var s := apply_stagger(stagger_left, immunity_left, stagger)
	var staggered: bool = s["staggered"]
	return {"health": left, "stagger_left": s["stagger_left"], "immunity_left": immunity_left,
		"staggered": staggered, "killed": false, "knockback": maxf(knockback, 0.0) if staggered else 0.0}


## Účinek rány S (sekce 12): clamp(skutečné poškození / `strong_hit_damage`, 0, 1). Jak rána bolí:
## cuk, záblesk, nápisy.
static func hit_effect(damage: float, strong_hit_damage: float) -> float:
	if strong_hit_damage <= 0.0:
		return 1.0 if damage > 0.0 else 0.0
	return clampf(damage / strong_hit_damage, 0.0, 1.0)


## Tvrdost rány E (sekce 12): clamp(KE × H / `energy_ref`, 0, 1). Jak rána zatlačí: odhoz.
static func hit_hardness(energy_h: float, energy_ref: float) -> float:
	if energy_ref <= 0.0:
		return 1.0 if energy_h > 0.0 else 0.0
	return clampf(energy_h / energy_ref, 0.0, 1.0)


## Náklon cuku dozadu v rad (pravidlo 74): `flinch_min` + (`flinch_max` − `flinch_min`) × S.
## `params` = {flinch_min, flinch_max} (tune_* zombie bez prefixu).
static func flinch_angle(s: float, params: Dictionary) -> float:
	var lo := float(params["flinch_min"])
	return lo + (float(params["flinch_max"]) - lo) * clampf(s, 0.0, 1.0)


## Útlum cuku: 1 v čase 0, plynule (kosinus) k 0 v `time`, potom 0.
static func flinch_envelope(t: float, time: float) -> float:
	if time <= 0.0 or t >= time:
		return 0.0
	return 0.5 * (1.0 + cos(PI * maxf(t, 0.0) / time))


## Reakce zombie na zásah (pravidla 74, 76, 77): `&"stagger"` (zapotácela), `&"flinch"` (jen cuk,
## třeba během odolnosti), `&"none"` (zabití nebo vstávání po proměně, jen záblesk).
## Kolo 2B: `&"down"` = zásah zombii srazil nebo podrazil (pád místo cuku, pravidlo 105); ležící
## a vstávající se předává jako `rising` (jen záblesk, pravidlo 59).
static func hit_reaction(killed: bool, rising: bool, staggered: bool, knocked_down: bool = false) -> StringName:
	if killed or rising:
		return &"none"
	if knocked_down:
		return &"down"
	return &"stagger" if staggered else &"flinch"


## Pilíř 2 (sekce 12.2, pravidlo 81): odhoz koupí nejvýš polovinu odolnosti, tedy
## max(`knockback_max`, `shove_knockback`) / `chase_speed` ≤ 0,5 × `immunity`.
static func knockback_time_ok(knockback_max: float, shove_knockback: float, chase_speed: float,
		immunity: float) -> bool:
	if chase_speed <= 0.0:
		return false
	return maxf(knockback_max, shove_knockback) / chase_speed <= 0.5 * immunity + 0.000001


## Výdrž po jednom zásahu (pravidlo 25).
static func wear(left: int) -> int:
	return maxi(0, left - 1)


## Varování „praská“: výdrž ≤ 25 % plné, nejméně 1 bod; rozbitý předmět už ne.
static func is_cracking(left: int, full: int) -> bool:
	if left <= 0:
		return false
	return left <= maxi(1, floori(float(full) * CRACK_FRACTION))


static func is_broken(left: int) -> bool:
	return left <= 0


## Připravený úder (sekce 12.3, pravidla 82–84). `d` = vzdálenost nejbližší živé zombie v kuželu
## (INF = žádná), `v_c` = jak rychle se k hráči přibližuje (záporná se bere jako 0), `time_to_hit`
## = čas od začátku švihu do zásahu, `waited` = jak dlouho už úder čeká.
## Švihne hned, když je zombie v dosahu + tolerance, nebo mimo rozšířený dosah (+ `ready_range`),
## nebo když v okamžiku zásahu bude v dosahu. Jinak čeká, nejdéle `ready_max` s.
static func ready_decision(d: float, v_c: float, time_to_hit: float, reach: float, tol: float,
		ready_range: float, waited: float, ready_max: float) -> ReadyStep:
	var hit_reach := reach + tol
	if d <= hit_reach or d > hit_reach + ready_range:
		return ReadyStep.SWING_NOW
	if d - maxf(v_c, 0.0) * time_to_hit <= hit_reach:
		return ReadyStep.SWING_NOW
	if waited >= ready_max:
		return ReadyStep.SWING_TIMEOUT
	return ReadyStep.WAIT


## Stav výseče dosahu (pravidlo 89): zásah > připravený úder čeká > zombie v dosahu > normální.
static func arc_state(in_reach: bool, ready: bool, flashing: bool) -> ArcState:
	if flashing:
		return ArcState.FLASH
	if ready:
		return ArcState.READY
	if in_reach:
		return ArcState.IN_REACH
	return ArcState.NORMAL


## Výchozí stav pro `swing_step`.
static func swing_state() -> Dictionary:
	return {"phase": SwingPhase.IDLE, "t": 0.0, "waited": 0.0, "buffered": false,
		"began": false, "started": false, "ended": false, "buffered_now": false}


## Jeden krok fáze úderu (pravidla 10, 82–87). `pressed` = stisk útoku v tomto kroku, `cycle` = cyklus
## běžícího švihu, `decide(waited) -> ReadyStep` = rozhodnutí připraveného úderu (`ready_decision`).
## Stisk v IDLE nebo zapamatované kliknutí na konci cyklu úder „zahájí“ (`began`): buď švihne hned,
## nebo čeká (READY). Švih (`started`) teprve začne cyklus, čekání se do něj nepočítá (87).
## Stisky během čekání se zahodí (86). Vrací nový stav s příznaky `began`, `started`, `ended`
## (skončil cyklus) a `buffered_now` (právě se zapamatovalo kliknutí).
static func swing_step(state: Dictionary, delta: float, pressed: bool, cycle: float, decide: Callable) -> Dictionary:
	var s := state.duplicate()
	s["began"] = false
	s["started"] = false
	s["ended"] = false
	s["buffered_now"] = false
	match int(s["phase"]):
		SwingPhase.SWING:
			s["t"] = float(s["t"]) + delta
			if pressed and not s["buffered"] and accepts_buffered_click(cycle - float(s["t"])):
				s["buffered"] = true
				s["buffered_now"] = true
			if float(s["t"]) >= cycle:
				s["ended"] = true
				s["phase"] = SwingPhase.IDLE
				s["t"] = 0.0
				if s["buffered"]:
					s["buffered"] = false
					_begin_swing(s, decide)
		SwingPhase.READY:
			s["waited"] = float(s["waited"]) + delta
			if int(decide.call(float(s["waited"]))) != ReadyStep.WAIT:
				_start_swing(s)
		_:
			if pressed:
				_begin_swing(s, decide)
	return s


static func _begin_swing(s: Dictionary, decide: Callable) -> void:
	s["began"] = true
	s["waited"] = 0.0
	if int(decide.call(0.0)) == ReadyStep.WAIT:
		s["phase"] = SwingPhase.READY
	else:
		_start_swing(s)


static func _start_swing(s: Dictionary) -> void:
	s["phase"] = SwingPhase.SWING
	s["t"] = 0.0
	s["started"] = true
	s["buffered"] = false


## Zapamatuje se kliknutí, když do konce cyklu zbývá `cycle_left` s (pravidlo 10)?
static func accepts_buffered_click(cycle_left: float) -> bool:
	return cycle_left <= CLICK_BUFFER + 0.000001


## Je zrušený úder „přerušený“ (BUG-22)? Jen když běžel a zásah ještě nenastal; po zásahu
## (i naprázdno) je už vyhodnocený.
static func swing_interrupted(swinging: bool, hit_done: bool) -> bool:
	return swinging and not hit_done


## Ví zombie o hráči (pravidlo 18)? Bonus zezadu jen ve WANDER / INVESTIGATE / SEARCH,
## a ne když vstává, je omámená po chycení nebo zapotácená.
static func is_unaware_state(state: int, rising: bool, dazed: bool, staggered: bool) -> bool:
	if rising or dazed or staggered:
		return false
	return state == Brain.State.WANDER or state == Brain.State.INVESTIGATE or state == Brain.State.SEARCH


## Plochá výseč dosahu (kolo 2, pravidlo 38) jako seznam trojúhelníků v místních souřadnicích:
## střed v počátku, poloměr `radius`, úhel `arc_deg` kolem yaw 0 (do -Z), `segments` dílků.
static func arc_fan(radius: float, arc_deg: float, segments: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	var half := deg_to_rad(arc_deg) * 0.5
	var n := maxi(segments, 1)
	for i in n:
		var a0 := -half + 2.0 * half * float(i) / n
		var a1 := -half + 2.0 * half * float(i + 1) / n
		result.append(Vector3.ZERO)
		result.append(Vector3(-sin(a0), 0.0, -cos(a0)) * radius)
		result.append(Vector3(-sin(a1), 0.0, -cos(a1)) * radius)
	return result


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
