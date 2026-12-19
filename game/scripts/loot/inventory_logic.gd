extends RefCounted
## Batoh a ruka (0.0.6, docs/design/loot.md, pravidla 3–5, 7). Čistá logika nad neprůhlednými předměty
## (ve hře uzly `PickupItem`, v testech řetězce): kam sebraný předmět půjde a co udělá klávesa 1–8.

const Carry := preload("res://scripts/items/carry.gd")


## Prázdný batoh o `size` místech.
static func empty_slots(size: int) -> Array:
	var slots: Array = []
	slots.resize(maxi(size, 0))
	return slots


## Index prvního volného místa, −1 = plno.
static func first_free(slots: Array) -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1


static func count(slots: Array) -> int:
	var n := 0
	for s: Variant in slots:
		if s != null:
			n += 1
	return n


## Sebrání `item` třídy `cls` klávesou E (pravidlo 4). `hand` = co je v ruce (null = nic), `hand_packable` = jde
## to, co je v ruce, do batohu. Vrací {result, slots, hand, dropped, slot}: `result` je
## `&"hand"` (do ruky, případně se předchozí věc z ruky uložila do `slot`), `&"slot"` (do batohu na `slot`),
## `&"swap"` (výměna s rukou, `dropped` spadne k nohám) nebo `&"deny"` (příliš těžké, plný batoh nic nemění).
## Odchylka od textu pravidla 4: prázdná ruka bere první (zbraň je hned po ruce jako v 0.0.3d, boti).
static func pickup(item: Variant, cls: int, slots: Array, hand: Variant, hand_packable: bool) -> Dictionary:
	var out := slots.duplicate()
	var free := first_free(out)
	var result := {"result": &"deny", "slots": out, "hand": hand, "dropped": null, "slot": -1}
	if cls == Carry.Class.PUSH:
		return result
	if hand == null:
		result["result"] = &"hand"
		result["hand"] = item
		return result
	if cls == Carry.Class.PACK and free >= 0:
		out[free] = item
		result["result"] = &"slot"
		result["slot"] = free
		return result
	if cls == Carry.Class.HANDS and hand_packable and free >= 0:
		# Velká věc do rukou: dosavadní věc z ruky se uloží do batohu.
		out[free] = hand
		result["result"] = &"hand"
		result["hand"] = item
		result["slot"] = free
		return result
	result["result"] = &"swap"
	result["dropped"] = hand
	result["hand"] = item
	return result


## Klávesa 1–8 (`index` 0–7, pravidlo 5): prázdná ruka vezme, prázdné místo uloží, jinak se vymění. Věc, která
## nejde do batohu (`hand_packable` false), se do něj nevrátí. Vrací {ok, slots, hand}.
static func swap_slot(slots: Array, hand: Variant, hand_packable: bool, index: int) -> Dictionary:
	var out := slots.duplicate()
	var result := {"ok": false, "slots": out, "hand": hand}
	if index < 0 or index >= out.size():
		return result
	if out[index] == null and hand == null:
		return result
	if hand != null and not hand_packable:
		return result
	result["hand"] = out[index]
	out[index] = hand
	result["ok"] = true
	return result


## Odeber předmět z batohu (např. reset), vrací nový batoh.
static func remove(slots: Array, item: Variant) -> Array:
	var out := slots.duplicate()
	for i in out.size():
		if out[i] == item:
			out[i] = null
	return out
