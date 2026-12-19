extends RefCounted
## Nápřah do hlavy (obrana sekce 14, docs/design/obrana.md, pravidla 107–108): doba nabití a krok
## nápřahu. Klik = rychlá rána do trupu, podržení LMB nabíjí, puštění po plném nabití = rána do hlavy.
## Ukazatel výšky (pruh, značka, třes, strach) je zrušený (pravidlo 106). Bez scény.

const Logic := preload("res://scripts/player/melee_logic.gd")

## Co krok nápřahu vystřelí: nic, rychlou ránu do trupu (klik, puštění před plným nabitím,
## zapamatovaný klik, odstrčení), nebo ránu do hlavy (puštění po plném nabití).
enum Fire { NONE, QUICK, HEAVY }


## Doba plného nabití nápřahu do hlavy (sekce 14, pravidlo 108): `heavy_charge_time` × (1 +
## `heavy_charge_inertia` × `i_tot`). Těžká věc se nabíjí déle.
static func charge_time(i_tot: float, params: Dictionary) -> float:
	return float(params["heavy_charge_time"]) * (1.0 + float(params["heavy_charge_inertia"]) * maxf(i_tot, 0.0))


## Výchozí stav nápřahu pro `aim_step`: nabíjí, čas nabíjení (s), drží LMB, stisk padl do okna
## zapamatovaného kliknutí, co tento krok vystřelil.
static func aim_state() -> Dictionary:
	return {"charging": false, "t": 0.0, "held": false, "late_press": false, "fire": Fire.NONE}


## Nabití 0–1 (pro ukazatel nabití a bota); `charge` = doba plného nabití z `charge_time`.
static func charge_fraction(state: Dictionary, charge: float) -> float:
	if not bool(state["charging"]):
		return 0.0
	if charge <= 0.0:
		return 1.0
	return clampf(float(state["t"]) / charge, 0.0, 1.0)


## Jeden krok nápřahu (pravidla 47, 49, 107, 108). `phase` je fáze úderu před tímto krokem
## (`Logic.SwingPhase`), `cycle_left` čas do konce cyklu (jen ve SWING), `charge` doba plného nabití.
## Výsledek `fire` se předá jako stisk do `Logic.swing_step`. Zrušení (E, G, chycení, kopnutí) = `aim_state()`.
static func aim_step(state: Dictionary, delta: float, pressed: bool, released: bool, has_item: bool,
		phase: int, cycle_left: float, charge: float) -> Dictionary:
	var s := state.duplicate()
	s["fire"] = Fire.NONE
	if not has_item:
		# Odstrčení hned při stisku, bez nápřahu (pravidlo 49); zapamatování řeší `swing_step`.
		s["charging"] = false
		s["held"] = false
		if pressed:
			s["fire"] = Fire.QUICK
		return s
	if s["charging"]:
		s["t"] = float(s["t"]) + delta
		if released:
			s["fire"] = Fire.HEAVY if float(s["t"]) >= charge - 0.000001 else Fire.QUICK
			s["charging"] = false
			s["held"] = false
		return s
	match phase:
		Logic.SwingPhase.SWING:
			if pressed:
				s["held"] = true
				s["late_press"] = Logic.accepts_buffered_click(cycle_left)
			if released and s["held"]:
				s["held"] = false
				if s["late_press"]:
					s["fire"] = Fire.QUICK
				s["late_press"] = false
		Logic.SwingPhase.READY:
			# Stisk během čekání se zahodí (pravidlo 86), jeho puštění nic neudělá.
			s["held"] = false
		_:
			if pressed:
				s["held"] = true
			if s["held"]:
				s["charging"] = true
				s["t"] = 0.0
				s["late_press"] = false
				if released:
					s["fire"] = Fire.QUICK
					s["charging"] = false
					s["held"] = false
	return s
