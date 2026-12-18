extends RefCounted
## Obsah kontejnerů a rozmístění (0.0.6 Loot a potřeby, docs/design/loot.md, pravidla 10–22). Čisté funkce:
## obsah slotu je funkce (seed, id kontejneru, slot, druh, bohatost), nic se nelosuje za běhu.

## Druhy kontejnerů (tabulka 4a): `slots` = kolik míst obsahu, `mult` = násobek času hledání, `noise_mult` = násobek
## hluku hledání, `label` = slovo do popisku („E: prohledat skříň“), `size` a `color` = greybox kvádr s barevnou
## horní plochou, `table` = váhy předmětů (id záznamu v `game/data/items`). `obvious_empty` = zjevně vybrakované místo.
const KINDS: Dictionary = {
	&"popelnice": {"slots": 2, "mult": 0.5, "noise_mult": 0.6, "label": "popelnici", "size": Vector3(0.7, 1.0, 0.7),
		"color": Color(0.35, 0.4, 0.38), "table": {"bucket": 4, "bottle": 4, "voda": 1, "knife": 1}},
	&"auto_kufr": {"slots": 1, "mult": 1.0, "noise_mult": 1.5, "label": "kufr auta", "size": Vector3(1.4, 0.7, 0.9),
		"color": Color(0.5, 0.2, 0.2), "table": {"crowbar": 3, "hammer": 2, "kanystr": 2, "bateri": 2}},
	&"skrinka": {"slots": 2, "mult": 1.0, "noise_mult": 0.8, "label": "skříň", "size": Vector3(0.9, 1.1, 0.5),
		"color": Color(0.7, 0.55, 0.3), "table": {"voda": 2, "kompot": 2, "knife": 2, "pan": 2, "bottle": 1}},
	&"sklep_bedna": {"slots": 2, "mult": 1.5, "noise_mult": 1.0, "label": "bednu", "size": Vector3(0.9, 0.6, 0.7),
		"color": Color(0.55, 0.4, 0.2), "table": {"kompot": 3, "voda": 2, "prkna": 2, "hammer": 2, "bucket": 4}},
	&"garaz_police": {"slots": 2, "mult": 1.5, "noise_mult": 1.3, "label": "garážovou polici",
		"size": Vector3(1.4, 1.2, 0.5), "color": Color(0.3, 0.4, 0.6),
		"table": {"crowbar": 2, "hammer": 2, "kanystr": 2, "prkna": 2, "bateri": 2, "bucket": 3}},
	&"sklad": {"slots": 2, "mult": 1.5, "noise_mult": 1.3, "label": "sklad", "size": Vector3(1.2, 1.0, 0.8),
		"color": Color(0.6, 0.6, 0.25), "table": {"voda": 3, "prkna": 2, "bateri": 2, "bucket": 3}},
	&"kryt_co": {"slots": 2, "mult": 2.0, "noise_mult": 1.5, "label": "skříň v krytu", "size": Vector3(1.0, 1.4, 0.6),
		"color": Color(0.2, 0.55, 0.45),
		"table": {"voda": 3, "bateri": 2, "kompot": 2, "kanystr": 1, "bucket": 4, "bottle": 2}},
	&"vydej_co": {"slots": 2, "mult": 1.0, "noise_mult": 1.0, "label": "výdejní pult", "size": Vector3(1.2, 1.0, 0.7),
		"color": Color(0.25, 0.5, 0.7), "table": {}},
	&"obchod_police": {"slots": 0, "mult": 1.0, "noise_mult": 1.0, "label": "polici", "size": Vector3(1.4, 1.3, 0.4),
		"color": Color(0.45, 0.45, 0.45), "obvious_empty": true, "table": {}},
}

## Pevný obsah pultů výdejny CO (start_a_finale.md pravidlo 22): nelosuje se, aby hlášení rozhlasu platilo.
## Druh -> pole pultů, každý pult je pole id předmětů (nejvýš `slots`).
const FIXED: Dictionary = {
	&"vydej_co": [[&"prkna", &"prkna"], [&"hammer", &"bateri"], [&"voda"]],
}

## Výchozí řádka pro neznámý druh (pravidlo 16): jedno místo, haraburdí.
const DEFAULT_KIND: Dictionary = {"slots": 1, "mult": 1.0, "noise_mult": 1.0, "label": "bednu",
	"size": Vector3(0.8, 0.8, 0.8), "color": Color(0.5, 0.5, 0.5), "table": {"bucket": 1, "bottle": 1}}

## Štítky předmětů, které jsou „užitečné“ pro výpravu (pravidlo 20): potřeby a stavba, ne zbraně a haraburdí.
const USEFUL_TAGS: PackedStringArray = ["drink", "barricade", "fuel", "light"]

## Stav zóny → štítek `zone_mult` (pravidlo 18).
enum Zone { CALM, NERVOUS, CHAOS, FALLEN }


## Řádka druhu; neznámý druh dá výchozí řádku.
static func kind_row(kind: StringName) -> Dictionary:
	return KINDS.get(kind, DEFAULT_KIND)


static func is_obvious_empty(kind: StringName) -> bool:
	return bool(kind_row(kind).get("obvious_empty", false))


## Kolik pultů má druh s pevným obsahem (0 = losuje se).
static func fixed_counter_count(kind: StringName) -> int:
	return (FIXED.get(kind, []) as Array).size()


## Pevný obsah `index`-tého pultu; prázdný pro druh bez pevného obsahu.
static func fixed_contents(kind: StringName, index: int) -> Array[StringName]:
	var out: Array[StringName] = []
	var rows: Array = FIXED.get(kind, [])
	if index >= 0 and index < rows.size():
		for id: Variant in rows[index]:
			out.append(id as StringName)
	return out


## Počet míst obsahu druhu.
static func slot_count(kind: StringName) -> int:
	return int(kind_row(kind)["slots"])


## Násobič štědrosti podle stavu zóny (pravidlo 18). `nervous` a `chaos` jsou `tune_zone_mult_*`.
static func zone_mult(state: int, nervous: float = 0.85, chaos: float = 0.5) -> float:
	match state:
		Zone.CALM:
			return 1.0
		Zone.NERVOUS:
			return nervous
		Zone.CHAOS:
			return chaos
	return 0.0


## Bohatost (pravidlo 17): násobič zóny × (1 + bonus × vzdálenost od domova / nejvzdálenější bod výřezu).
static func richness(zone_state: int, distance_from_home: float, max_distance: float, distance_bonus: float,
		nervous: float = 0.85, chaos: float = 0.5) -> float:
	var ratio := 0.0 if max_distance <= 0.0 else clampf(distance_from_home / max_distance, 0.0, 1.0)
	return zone_mult(zone_state, nervous, chaos) * (1.0 + distance_bonus * ratio)


## Obsah slotu (pravidlo 16): id záznamu předmětu, `&""` = prázdno. Stejný vstup = stejný výsledek.
## Pravděpodobnost neprázdného slotu je `fill × richness` (pravidlo 17).
static func roll(seed_value: int, container_id: String, slot_index: int, kind: StringName, richness_value: float,
		fill: float = 0.45) -> StringName:
	var row := kind_row(kind)
	if bool(row.get("obvious_empty", false)):
		return &""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s|%d" % [seed_value, container_id, slot_index])
	if rng.randf() >= clampf(fill * richness_value, 0.0, 1.0):
		return &""
	return pick_weighted(row["table"] as Dictionary, rng.randf())


## Vybere klíč podle vah; `u` v [0, 1). Prázdná tabulka dá `&""`. Klíče se řadí abecedně, ať je výběr stálý.
static func pick_weighted(table: Dictionary, u: float) -> StringName:
	var keys: Array = table.keys()
	keys.sort()
	var total := 0.0
	for key: String in keys:
		total += float(table[key])
	if total <= 0.0:
		return &""
	var at := u * total
	for key: String in keys:
		at -= float(table[key])
		if at < 0.0:
			return StringName(key)
	return StringName(keys[keys.size() - 1])


## Celý obsah kontejneru: pole id předmětů bez prázdných míst (pořadí slotů).
static func contents(seed_value: int, container_id: String, kind: StringName, richness_value: float,
		fill: float = 0.45) -> Array[StringName]:
	var result: Array[StringName] = []
	for slot in slot_count(kind):
		var id := roll(seed_value, container_id, slot, kind, richness_value, fill)
		if id != &"":
			result.append(id)
	return result


## Střední počet užitečných předmětů v kontejneru (pravidlo 20): místa × pravděpodobnost × podíl užitečných.
## `useful` = id → bool (je předmět užitečný).
static func expected_useful(kind: StringName, richness_value: float, fill: float, useful: Dictionary) -> float:
	var row := kind_row(kind)
	var table: Dictionary = row["table"]
	var total := 0.0
	var good := 0.0
	for key: String in table:
		total += float(table[key])
		if bool(useful.get(key, false)):
			good += float(table[key])
	if total <= 0.0:
		return 0.0
	return float(row["slots"]) * clampf(fill * richness_value, 0.0, 1.0) * good / total


## Rozložení `count` předmětů do kruhu o poloměru `radius` kolem `center` (pravidlo 13), od úhlu `start`.
static func spill_points(center: Vector3, count: int, radius: float, start: float = 0.0) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in count:
		var a := start + TAU * float(i) / float(maxi(count, 1))
		points.append(center + Vector3(cos(a) * radius, 0.0, sin(a) * radius))
	return points
