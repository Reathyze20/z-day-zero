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
static func text_for(data: Dictionary, kind: String, pick: int, zone: String, dir_word: String, places: Dictionary = {}) -> String:
	var list: Array = data.get(kind, [])
	if list.is_empty():
		return ""
	var t: String = String(list[posmod(pick, list.size())])
	return fill_places(t.replace("{mesto}", String(data.get("mesto", ""))).replace("{zona}", zone).replace("{smer}", dir_word), places)


## Slovní směr (genitiv: „od severu“ by zněl „ze severu“, proto tvar po „od/z“) z vektoru na mapě (x východ, y jih).
static func direction_word(v: Vector2) -> String:
	if v.length() < 0.001:
		return "okolí"
	var a: float = fposmod(rad_to_deg(atan2(v.y, v.x)), 360.0)
	var names: Array = ["východu", "jihovýchodu", "jihu", "jihozápadu", "západu", "severozápadu", "severu", "severovýchodu"]
	return names[int(roundf(a / 45.0)) % 8]


## Dosadí popisky míst z plánu úrovně (`{vydejna}`, `{evakuace}`), start_a_finale.md pravidlo 14.
static func fill_places(text: String, places: Dictionary) -> String:
	return text.replace("{vydejna}", String(places.get("vydejna", ""))).replace("{evakuace}", String(places.get("evakuace", "")))


## Šablona míst se zástupným znakem, který `places` nezná (hlášení by znělo napůl).
static func needs_places(text: String, places: Dictionary) -> bool:
	for key: String in ["vydejna", "evakuace"]:
		if text.contains("{%s}" % key) and not places.has(key):
			return true
	return false


## Index prvního hlášení události ve frontě, které smí zaznít (pravidlo 12: čeká na mezeru, nezahazuje se). -1 = nic.
static func next_event(pending: Array, now: float, last_said: float, gap: float) -> int:
	if pending.is_empty() or not can_say(now, last_said, gap):
		return -1
	return 0
