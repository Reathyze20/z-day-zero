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
	"goto": ["path"], "dance": ["center", "radius"], "stand": [], "pickup": ["item"], "fight": [],
	"spawn_second": [], "approach": [],
}
const MODES: Array[String] = ["walk", "sprint", "sneak"]
## Podmínky kroku `stand` (`until`): zombie hledá, je zpět v procházení, nikdo hráče nevidí, honí.
const UNTIL: Array[String] = ["search", "wander", "lost", "chase"]


## Chyby scénáře (prázdné = v pořádku). Kontroluje jméno, ID, limit a kroky.
static func validate(scenario: Dictionary) -> PackedStringArray:
	var errors: PackedStringArray = []
	var label := String(scenario.get("name", "?"))
	for key: String in ["id", "name"]:
		if String(scenario.get(key, "")).is_empty():
			errors.append("%s: chybí %s" % [label, key])
	if float(scenario.get("limit", 0.0)) <= 0.0:
		errors.append("%s: chybí kladný limit (s)" % label)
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
		if step.has("click_dist"):
			var cd: Variant = step["click_dist"]
			if not cd is Array or (cd as Array).size() != 2 or float(cd[0]) > float(cd[1]) or float(cd[0]) < 0.0:
				errors.append("%s krok %d: click_dist musí být [min, max], 0 ≤ min ≤ max" % [label, i + 1])
	return errors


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
