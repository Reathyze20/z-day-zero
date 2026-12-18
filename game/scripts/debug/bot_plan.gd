extends RefCounted
## Bot scénářů (ladicí, `tests/bot_runner.gd`, spouští `tools/bot_runs.py`): čistá logika bez scény.
## Scénáře jsou deklarativní v `res://tests/bot_scenarios.json` (start, časový limit, seznam kroků);
## tady je jejich kontrola a výpočty řízení (vstup pohybu, tanec kolem překážky) a míření s chybou.

## Katalog scénářů (čte ho i `tools/bot_runs.py`).
const SCENARIOS_FILE := "res://tests/bot_scenarios.json"


## Vstup pohybu (osa X = doprava, osa Y = dozadu, jako `Input.get_vector`) pro směr `dir` ve světě
## (x, z) při natočení kamery `camera_yaw`. Inverze `Player.camera_relative`.
static func move_input(dir: Vector2, camera_yaw: float) -> Vector2:
	if dir.length_squared() < 0.000001:
		return Vector2.ZERO
	var local := Vector3(dir.x, 0.0, dir.y).normalized().rotated(Vector3.UP, -camera_yaw)
	return Vector2(local.x, local.z)


## Bod na elipse (střed `center`, poloosy `radii` v x a z) pod parametrickým úhlem `angle`.
static func ellipse_point(center: Vector2, radii: Vector2, angle: float) -> Vector2:
	return center + Vector2(radii.x * cos(angle), radii.y * sin(angle))


## Parametrický úhel bodu `p` vůči elipse (i mimo ni: úhel jeho průmětu ze středu).
static func ellipse_angle(center: Vector2, radii: Vector2, p: Vector2) -> float:
	return atan2((p.y - center.y) / maxf(radii.y, 0.01), (p.x - center.x) / maxf(radii.x, 0.01))


## Tanec kolem překážky (jako hráč u sloupu): cíl je strana elipsy naproti hrozbě `threat`.
## Vrací další bod na elipse o nejvýš `step` rad blíž k té straně (kratší cestou), nebo null,
## když je hráč od ní blíž než `deadzone` rad (stojí, překážka je mezi ním a zombií).
static func dance_target(center: Vector2, radii: Vector2, player: Vector2, threat: Vector2, step: float,
		deadzone: float) -> Variant:
	var here := ellipse_angle(center, radii, player)
	var wanted := ellipse_angle(center, radii, threat) + PI
	var diff := wrapf(wanted - here, -PI, PI)
	if absf(diff) < deadzone:
		return null
	return ellipse_point(center, radii, here + signf(diff) * minf(step, absf(diff)))


## Kam bot „klikne“: cíl plus normální chyba kurzoru se směrodatnou odchylkou `sigma` m na osu.
static func aim_point(target: Vector2, sigma: float, rng: RandomNumberGenerator) -> Vector2:
	if sigma <= 0.0:
		return target
	return target + Vector2(rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))


## Kroky scénáře a jejich povinné klíče (popis v hlavičce `res://tests/bot_scenarios.json`).
const STEPS: Dictionary = {
	"goto": ["path"], "dance": ["center", "radius"], "stand": [], "pickup": ["item"], "loot": ["container"], "fight": [],
	"spawn_second": [], "approach": [], "grapple": [],
}
## Rvačka (0.0.3e+): jak bot v kroku `grapple` hraje (rmb = vytrhávání, lmb = drží ránu, combo = obojí).
const GRAPPLE_METHODS: Array[String] = ["rmb", "lmb", "combo", "none"]
## `run` = běh (Tělo a útěk); bot ho drží přepínačem `SprintInput`, ne ťukem Shiftu.
const MODES: Array[String] = ["walk", "run", "sprint", "sneak"]
## Podmínky kroku `stand` (`until`): zombie hledá, je zpět v procházení, nikdo hráče nevidí, honí.
const UNTIL: Array[String] = ["search", "wander", "lost", "chase"]
## Stav zombie na startu: honí hráče, prochází, nebo stojí ve WANDER (`hold`, periferie P6).
const ZOMBIE_STATES: Array[String] = ["chase", "wander", "hold"]
## Taktiky v kroku `fight` (`aim`, obrana sekce 14): „heavy“ = nápřah do hlavy nebo kopnutí, ležící dorazit
## (`heavy_step`), „kick“ = jen kopání.
const AIM_TACTICS: Array[String] = ["heavy", "kick"]
## Odpovědi na výpad v kroku `fight` (`react`, boj jako volba 114): bot stojí a ve chvíli, kdy zombie začne
## nápřah výpadu, klikne („click“, rychlá rána) nebo kopne („kick“). Pokus měří, jestli ho zombie chytí.
const REACTIONS: Array[String] = ["click", "kick"]

## Krok taktiky „heavy“ (`heavy_step`): čekat, pustit nápřah, kopnout (z nápřahu, pravidlo 92).
enum HeavyStep { WAIT, RELEASE, KICK }


## Chyby scénáře (prázdné = v pořádku). Kontroluje jméno, ID, limit a kroky.
static func validate(scenario: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	var label := String(scenario.get("name", "?"))
	for key: String in ["id", "name"]:
		if String(scenario.get(key, "")).is_empty():
			errors.append("%s: chybí %s" % [label, key])
	if float(scenario.get("limit", 0.0)) <= 0.0:
		errors.append("%s: chybí kladný limit (s)" % label)
	if scenario.has("repeat_steps") and not scenario["repeat_steps"] is bool:
		errors.append("%s: repeat_steps musí být true/false" % label)
	if scenario.has("grab_mode") and not (_is_number(scenario["grab_mode"]) and int(scenario["grab_mode"]) in [0, 1, 2]):
		errors.append("%s: grab_mode musí být 0, 1 nebo 2" % label)
	if scenario.has("end_on_grapple") and not scenario["end_on_grapple"] is bool:
		errors.append("%s: end_on_grapple musí být true/false" % label)
	errors.append_array(_start_errors(label, scenario.get("start", {})))
	var steps: Variant = scenario.get("steps", [])
	if not steps is Array:
		errors.append("%s: steps není pole" % label)
		return errors
	for i in (steps as Array).size():
		var step: Dictionary = steps[i]
		var kind := String(step.get("do", ""))
		if not STEPS.has(kind):
			errors.append("%s krok %d: neznámý krok '%s'" % [label, i + 1, kind])
			continue
		for key: String in STEPS[kind]:
			if not step.has(key):
				errors.append("%s krok %d (%s): chybí %s" % [label, i + 1, kind, key])
		if step.has("mode") and not MODES.has(String(step["mode"])):
			errors.append("%s krok %d: neznámý mode '%s'" % [label, i + 1, step["mode"]])
		if step.has("until") and not UNTIL.has(String(step["until"])):
			errors.append("%s krok %d: neznámá podmínka until '%s'" % [label, i + 1, step["until"]])
		if step.has("spin") and not _is_number(step["spin"]):
			errors.append("%s krok %d: spin musí být číslo (rad/s)" % [label, i + 1])
		if step.has("aim") and not AIM_TACTICS.has(String(step["aim"])):
			errors.append("%s krok %d: neznámá taktika aim '%s'" % [label, i + 1, step["aim"]])
		if step.has("react") and not REACTIONS.has(String(step["react"])):
			errors.append("%s krok %d: neznámá odpověď react '%s'" % [label, i + 1, step["react"]])
		errors.append_array(_grapple_errors(label, i, step))
		if step.has("click_dist"):
			var cd: Variant = step["click_dist"]
			if not cd is Array or (cd as Array).size() != 2 or float(cd[0]) > float(cd[1]) or float(cd[0]) < 0.0:
				errors.append("%s krok %d: click_dist musí být [min, max], 0 ≤ min ≤ max" % [label, i + 1])
	return errors


## Chyby kroku rvačky: `method`, `reaction` (s, ≥ 0), `stamina` (0–100) a místo druhé zombie `at` [x, z].
static func _grapple_errors(label: String, i: int, step: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	if step.has("method") and not GRAPPLE_METHODS.has(String(step["method"])):
		errors.append("%s krok %d: neznámá method '%s'" % [label, i + 1, step["method"]])
	if step.has("reaction") and not (_is_number(step["reaction"]) and float(step["reaction"]) >= 0.0):
		errors.append("%s krok %d: reaction musí být číslo ≥ 0 (s)" % [label, i + 1])
	if step.has("stamina") and not (_is_number(step["stamina"]) and float(step["stamina"]) >= 0.0
			and float(step["stamina"]) <= 100.0):
		errors.append("%s krok %d: stamina musí být číslo 0–100" % [label, i + 1])
	if step.has("at") and not (step["at"] is Array and (step["at"] as Array).size() == 2):
		errors.append("%s krok %d: at musí být [x, z]" % [label, i + 1])
	return errors


## Chyby startu: `zombie_state`, `zombie_yaw` (stupně), `zombie_deaf` a přepis `zombie_tune`
## (jen `tune_*` s číslem).
static func _start_errors(label: String, start: Variant) -> PackedStringArray:
	var errors: PackedStringArray = []
	if not start is Dictionary:
		errors.append("%s: start není slovník" % label)
		return errors
	var st: Dictionary = start
	if st.has("zombie_state") and not ZOMBIE_STATES.has(String(st["zombie_state"])):
		errors.append("%s: neznámý zombie_state '%s'" % [label, st["zombie_state"]])
	if st.has("zombie_yaw") and not _is_number(st["zombie_yaw"]):
		errors.append("%s: zombie_yaw musí být číslo (stupně)" % label)
	if st.has("zombie_deaf") and not st["zombie_deaf"] is bool:
		errors.append("%s: zombie_deaf musí být true/false" % label)
	var tune: Variant = st.get("zombie_tune", {})
	if not tune is Dictionary:
		errors.append("%s: zombie_tune není slovník" % label)
		return errors
	for key: Variant in (tune as Dictionary):
		if not String(key).begins_with("tune_"):
			errors.append("%s: zombie_tune smí měnit jen tune_*, ne '%s'" % [label, key])
		elif not _is_number(tune[key]):
			errors.append("%s: zombie_tune %s musí být číslo" % [label, key])
	return errors


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


## Přepis z příkazové řádky `--tune=jméno=hodnota` (A/B běh, např. bez periferie): `{jméno: hodnota}`,
## nebo prázdný slovník, když to není `tune_*` s číslem.
static func parse_tune_arg(arg: String) -> Dictionary:
	var parts := arg.split("=", true, 1)
	if parts.size() != 2 or not parts[0].begins_with("tune_") or not parts[1].is_valid_float():
		return {}
	return {parts[0]: parts[1].to_float()}


## Scénáře z textu katalogu (`{"scenarios": [...]}`); rozbitý JSON = prázdné pole.
static func load_scenarios(text: String) -> Array:
	var json := JSON.new()
	if json.parse(text) != OK:
		return []
	var data: Variant = json.data
	if not data is Dictionary:
		return []
	var list: Variant = (data as Dictionary).get("scenarios", [])
	return list if list is Array else []


## Scénář podle jména, nebo prázdný slovník.
static func find(scenarios: Array, scenario_name: String) -> Dictionary:
	for s: Dictionary in scenarios:
		if String(s.get("name", "")) == scenario_name:
			return s
	return {}


## Začít úder teď? Zombie ve vzdálenosti `dist` se blíží rychlostí `closing` (m/s, záporná = vzdaluje
## se); za `lead` s (reakce + čas do zásahu) musí být v dosahu `reach`. Tak to dělá hráč, který
## nechá zombii přijít a mávne včas.
static func should_swing(dist: float, closing: float, lead: float, reach: float) -> bool:
	return dist - maxf(closing, 0.0) * lead <= reach


## Vzdálenost, při které bot v kroku `fight` klikne (sekce 12.3 obrany, varianty O1e a O2e): náhodně
## z rozmezí `click_dist` [min, max], jako člověk v playtestu 3. Bez rozmezí −1 (řídí se `should_swing`).
static func click_distance(step: Dictionary, rng: RandomNumberGenerator) -> float:
	if not step.has("click_dist"):
		return -1.0
	var cd: Array = step["click_dist"]
	return rng.randf_range(float(cd[0]), float(cd[1]))


## Bod `dist` m za zády zombie na `pos` s natočením `yaw` (yaw 0 = dívá se k −Z, jako
## `Player.yaw_towards`). Cíl kroku `approach` (připlížení zezadu).
static func behind_point(pos: Vector2, yaw: float, dist: float) -> Vector2:
	return pos + Vector2(sin(yaw), cos(yaw)) * dist


## Taktika „heavy“ (obrana sekce 14, pravidlo 111, O1z a V1z) při drženém nápřahu s nabitím `charge`
## (0–1): plně nabitý pustí, když bude zombie v dosahu `reach` za čas do zásahu `hit_time`; nenabitý
## kopne, když zombie dojde na dosah kopnutí `kick_reach` za nápřah kopnutí `kick_time` (RMB nápřah
## zruší a kopne, pravidlo 92). Ležící (`down`) zombii dorazí ranou v dosahu (do hlavy i bez nabití,
## pravidlo 110). Jinak čeká.
static func heavy_step(charge: float, dist: float, closing: float, down: bool, reach: float, hit_time: float,
		kick_reach: float, kick_time: float) -> HeavyStep:
	if charge >= 1.0 or down:
		return HeavyStep.RELEASE if should_swing(dist, closing, hit_time, reach) else HeavyStep.WAIT
	if should_swing(dist, closing, kick_time, kick_reach):
		return HeavyStep.KICK
	return HeavyStep.WAIT


## Taktika „heavy“ před nápřahem: kopnout místo nápřahu, když zombie (stojící) dojde na dosah kopnutí
## `kick_reach` dřív, než se nápřah nabije za `charge_time` s. Jako hráč, který vidí, že nápřah nestihne.
static func kick_first(dist: float, closing: float, down: bool, charge_time: float, kick_reach: float) -> bool:
	return not down and should_swing(dist, closing, charge_time, kick_reach)


## Kam se B1 schová v domově (sireni.md 15.8): body mřížky po `step` m uvnitř `rect` (okraj `step` / 2),
## seřazené od nejvzdálenějšího od `away_from` (kotva). Bot vezme první, který leží na navmeshi.
## Neprázdný `zone` (polygon zóny domova) vyřadí body mimo zónu: obálka diagonálního domova sahá do sousední zóny.
static func hide_candidates(rect: Rect2, away_from: Vector2, step: float,
		zone: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	var y: float = rect.position.y + step * 0.5
	while y < rect.end.y:
		var x: float = rect.position.x + step * 0.5
		while x < rect.end.x:
			if zone.is_empty() or Geometry2D.is_point_in_polygon(Vector2(x, y), zone):
				pts.append(Vector2(x, y))
			x += step
		y += step
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(away_from) > b.distance_squared_to(away_from))
	return PackedVector2Array(pts)
