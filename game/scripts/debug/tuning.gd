extends RefCounted
## Laditelné hodnoty. Panel F1 ukáže každou číselnou `@export var tune_*` na uzlech
## ve skupině `tunable`. Logika je ve `static func`, aby šla testovat bez scény.

const PREFIX := "tune_"


## Z `get_property_list()` vybere číselné proměnné s prefixem `tune_`.
static func tunable_props(property_list: Array) -> Array:
	var result: Array = []
	for p: Dictionary in property_list:
		var name: String = p["name"]
		if not name.begins_with(PREFIX):
			continue
		if p["type"] != TYPE_FLOAT and p["type"] != TYPE_INT:
			continue
		result.append(p)
	return result


## Rozsah posuvníku: z `@export_range("min,max,step")`, jinak 0 až trojnásobek výchozí hodnoty.
static func slider_range(prop: Dictionary, default_value: float) -> Dictionary:
	if prop["hint"] == PROPERTY_HINT_RANGE:
		var parts: PackedStringArray = String(prop["hint_string"]).split(",")
		if parts.size() >= 2:
			var step := float(parts[2]) if parts.size() >= 3 and parts[2].is_valid_float() else 0.0
			return {"min": float(parts[0]), "max": float(parts[1]), "step": step}
	var is_int: bool = prop["type"] == TYPE_INT
	return {"min": 0.0, "max": maxf(1.0, absf(default_value) * 3.0), "step": 1.0 if is_int else 0.0}


## Přidá uzel pod klíč `<uzel>.<proměnná>` → {"nodes": [uzly], "prop": popis}. Uzly se stejným
## jménem (např. `ZombieVisual` v každé zombie) sdílí jeden klíč a posuvník nastaví všechny.
static func add_binding(bindings: Dictionary, node_name: String, node: Object, prop: Dictionary) -> void:
	var key := "%s.%s" % [node_name, prop["name"]]
	if not bindings.has(key):
		bindings[key] = {"nodes": [], "prop": prop}
	(bindings[key]["nodes"] as Array).append(node)


## Preset jako JSON: klíč `<uzel>.<proměnná>` → číslo.
static func serialize_preset(values: Dictionary) -> String:
	return JSON.stringify(values, "\t")


## Načte preset. Špatný JSON nebo nečíselné hodnoty ignoruje (vrací jen platné záznamy).
static func parse_preset(text: String) -> Dictionary:
	var json := JSON.new()
	var result := {}
	if json.parse(text) != OK:
		return result
	var data: Variant = json.data
	if not (data is Dictionary):
		return result
	for key: Variant in data:
		if data[key] is float or data[key] is int:
			result[str(key)] = float(data[key])
	return result
