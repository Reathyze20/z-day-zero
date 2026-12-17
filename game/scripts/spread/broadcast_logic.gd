class_name BroadcastLogic
extends RefCounted
## Rozhlas (0.0.9a, sireni.md pravidla 13–17). Čistá logika: výběr a doplnění šablony, odstup hlášení.

const KIND_BY_STATE: Array = ["", "nervous", "chaos", "fallen"]  ## podle SpreadModel.ZoneState


## Smí rozhlas promluvit? Nejvýš jednou za `gap` s (pravidlo 17).
static func can_say(now: float, last_said: float, gap: float) -> bool:
	return last_said < 0.0 or now - last_said >= gap


## Druh hlášení pro nový stav zóny hráče; prázdný řetězec = rozhlas mlčí (klid).
static func kind_for_state(state: int) -> String:
	if state < 0 or state >= KIND_BY_STATE.size():
		return ""
	return KIND_BY_STATE[state]


## Šablona druhu `kind` s indexem `pick` (zalomí se) a doplněnými {mesto}, {zona}, {smer}.
static func text_for(data: Dictionary, kind: String, pick: int, zone: String, dir_word: String) -> String:
	var list: Array = data.get(kind, [])
	if list.is_empty():
		return ""
	var t: String = String(list[posmod(pick, list.size())])
	return t.replace("{mesto}", String(data.get("mesto", ""))).replace("{zona}", zone).replace("{smer}", dir_word)


## Slovní směr (genitiv: „od severu“ by zněl „ze severu“, proto tvar po „od/z“) z vektoru na mapě (x východ, y jih).
static func direction_word(v: Vector2) -> String:
	if v.length() < 0.001:
		return "okolí"
	var a: float = fposmod(rad_to_deg(atan2(v.y, v.x)), 360.0)
	var names: Array = ["východu", "jihovýchodu", "jihu", "jihozápadu", "západu", "severozápadu", "severu", "severovýchodu"]
	return names[int(roundf(a / 45.0)) % 8]
