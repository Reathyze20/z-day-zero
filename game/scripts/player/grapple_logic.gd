extends RefCounted
## Rvačka při chycení (docs/design/rvacka_pri_chyceni.md): čistá logika bez scény. Stav rvačky je
## Dictionary (`start`), stisky (`press_breakout`, `press_hit`) a krok času (`step`) vrací nový stav.
## Sevření `grip` je 0–1 (1 = plné, 0 = vyproštění), odpočet kousnutí `bite_left` v s.

## RUNNING = rvačka běží, FREED = vyproštění (sevření 0 dřív než odpočet, remíza = hráč, pravidlo 19),
## BITTEN = odpočet doběhl (pravidla 20 a 23: rána, nebo kousnutí).
enum Result { RUNNING, FREED, BITTEN }

## Sevření pod touto hodnotou je nula (součet ran a kroků vytrhávání v plovoucí čárce).
const GRIP_EPS: float = 0.0001


## Laditelná čísla rvačky (klíče = jména `tune_*` uzlu `Grapple` bez prefixu). Procenta sevření jsou
## v procentech jako v F1, logika je převádí na podíl.
static func params(bite_time: float = 1.4, breakout_time: float = 0.6, breakout_tired_time: float = 1.6,
		breakout_stamina: float = 35.0, grab_hit_interval: float = 0.3, grab_hit_base: float = 35.0,
		grab_hit_sharp: float = 35.0, grab_hit_stamina: float = 5.0, grab_noise_interval: float = 0.5) -> Dictionary:
	return {"bite_time": bite_time, "breakout_time": breakout_time, "breakout_tired_time": breakout_tired_time,
		"breakout_stamina": breakout_stamina, "grab_hit_interval": grab_hit_interval, "grab_hit_base": grab_hit_base,
		"grab_hit_sharp": grab_hit_sharp, "grab_hit_stamina": grab_hit_stamina,
		"grab_noise_interval": grab_noise_interval}


## Pravidlo 8: doba vytržení zbývajícího sevření `grip` s výdrží `stamina` v okamžiku stisku.
## grip × lerp(unavený čas, čas, min(1, výdrž / (cena × grip))).
static func breakout_duration(grip: float, stamina: float, p: Dictionary) -> float:
	if grip <= 0.0:
		return 0.0
	var need := float(p["breakout_stamina"]) * grip
	var k := 1.0 if need <= 0.0 else minf(1.0, maxf(stamina, 0.0) / need)
	return grip * lerpf(float(p["breakout_tired_time"]), float(p["breakout_time"]), k)


## Pravidlo 12: o kolik (podíl 0–1) sníží sevření jedna rána předmětem s ostrostí `sharpness`.
static func hit_grip_loss(sharpness: float, p: Dictionary) -> float:
	return (float(p["grab_hit_base"]) + float(p["grab_hit_sharp"]) * sharpness) / 100.0


## Kolik ran předmětem s ostrostí `sharpness` vyprostí z plného sevření (0 = rána sevření nesníží).
static func hits_to_free(sharpness: float, p: Dictionary) -> int:
	var loss := hit_grip_loss(sharpness, p)
	if loss <= 0.0:
		return 0
	return ceili(1.0 / loss - GRIP_EPS)


## Začátek rvačky: plné sevření, odpočet `bite_time`, hluk hned (pravidlo 16).
static func start(p: Dictionary) -> Dictionary:
	return {"grip": 1.0, "bite_left": float(p["bite_time"]), "elapsed": 0.0, "noise_left": 0.0,
		"result": Result.RUNNING, "spent": 0.0, "landed": 0, "noise": false, "breaking": false,
		"break_rate": 0.0, "hit_left": -1.0, "hit_queued": false, "used_hit": false, "used_breakout": false,
		"first_press": -1.0}


## Pravidla 7 a 8: RMB spustí vytrhávání zbývajícího sevření; rychlost podle výdrže `stamina`
## v okamžiku stisku. Je to závazek: druhé RMB se ignoruje a rána, která ještě nedopadla, se zruší.
static func press_breakout(s: Dictionary, stamina: float, p: Dictionary) -> Dictionary:
	var r := _pressed(s)
	if int(s["result"]) != Result.RUNNING or bool(s["breaking"]):
		return r
	var grip := float(s["grip"])
	var duration := breakout_duration(grip, stamina, p)
	r["breaking"] = true
	r["break_rate"] = grip / duration if duration > 0.0 else INF
	r["hit_left"] = -1.0
	r["hit_queued"] = false
	r["used_breakout"] = true
	return r


## Jde LMB v rvačce (pravidla 11 a 13)? Ne s prázdnýma rukama (`armed` false, gesto „nejde“), ne během
## vytrhávání a ne po konci rvačky.
static func can_hit(s: Dictionary, armed: bool) -> bool:
	return armed and int(s["result"]) == Result.RUNNING and not bool(s["breaking"])


## Pravidlo 11: LMB naplánuje ránu za `grab_hit_interval`. Během čekání na dopad si stisk zapamatuje
## jednu další ránu (rychlejší klikání nezrychlí). Volající nejdřív zkontroluje `can_hit` (předmět).
static func press_hit(s: Dictionary, p: Dictionary) -> Dictionary:
	var r := _pressed(s)
	if not can_hit(s, true):
		return r
	if float(s["hit_left"]) >= 0.0:
		r["hit_queued"] = true
	else:
		r["hit_left"] = float(p["grab_hit_interval"])
	r["used_hit"] = true
	return r


## Metoda rvačky pro záznam (pravidlo 28): "rmb", "lmb", "combo" (rány, pak RMB), "none".
static func method_name(s: Dictionary) -> String:
	var hit := bool(s["used_hit"])
	var breakout := bool(s["used_breakout"])
	if hit and breakout:
		return "combo"
	if breakout:
		return "rmb"
	return "lmb" if hit else "none"


## Kopie stavu se zapsaným časem prvního stisku LMB nebo RMB (reakční čas, pravidlo 28).
static func _pressed(s: Dictionary) -> Dictionary:
	var r := s.duplicate()
	if float(s["first_press"]) < 0.0 and int(s["result"]) == Result.RUNNING:
		r["first_press"] = float(s["elapsed"])
	return r


## Krok rvačky o `dt` s. `hold_hit` = hráč drží LMB (opakuje rány, pravidlo 11), `sharpness` = ostrost
## předmětu v ruce. Vrací nový stav; jednorázové události kroku: `spent` (výdrž k odečtení), `landed`
## (dopadlé rány), `noise` (vydat hluk rvačky). Sevření a odpočet se vyhodnotí ve stejném kroku, remíza
## je vyproštění (pravidlo 19).
static func step(s: Dictionary, dt: float, hold_hit: bool, sharpness: float, p: Dictionary) -> Dictionary:
	var r := s.duplicate()
	r["spent"] = 0.0
	r["landed"] = 0
	r["noise"] = false
	if int(s["result"]) != Result.RUNNING:
		return r
	r["elapsed"] = float(s["elapsed"]) + dt
	r["bite_left"] = float(s["bite_left"]) - dt
	r["noise_left"] = float(s["noise_left"]) - dt
	if float(r["noise_left"]) <= 0.0:
		r["noise"] = true
		r["noise_left"] = float(r["noise_left"]) + maxf(float(p["grab_noise_interval"]), dt)
	if bool(s["breaking"]):
		# Pravidlo 9: výdrž úměrně odstraněnému sevření (cena za 100 %).
		var removed := minf(float(s["grip"]), float(s["break_rate"]) * dt)
		r["grip"] = float(s["grip"]) - removed
		r["spent"] = removed * float(p["breakout_stamina"])
	elif float(s["hit_left"]) >= 0.0:
		r["hit_left"] = float(s["hit_left"]) - dt
		if float(r["hit_left"]) <= GRIP_EPS:
			r["grip"] = maxf(0.0, float(s["grip"]) - hit_grip_loss(sharpness, p))
			r["landed"] = 1
			r["spent"] = float(p["grab_hit_stamina"])
			if hold_hit or bool(s["hit_queued"]):
				r["hit_left"] = float(r["hit_left"]) + float(p["grab_hit_interval"])
			else:
				r["hit_left"] = -1.0
			r["hit_queued"] = false
	if float(r["grip"]) <= GRIP_EPS:
		r["grip"] = 0.0
		r["result"] = Result.FREED
	elif float(r["bite_left"]) <= GRIP_EPS:
		r["bite_left"] = 0.0
		r["result"] = Result.BITTEN
	return r


## Pravidla 9 a 14: ubere `amount` výdrže ze stavu `Stamina` (nikdy pod 0) a nastaví prodlevu obnovy
## `regen_delay`. Na nule je hráč vyčerpaný jako po sprintu. Nulový výdaj stav nemění.
static func drain_stamina(state: Dictionary, amount: float, regen_delay: float) -> Dictionary:
	if amount <= 0.0:
		return state
	var r := state.duplicate()
	r["value"] = maxf(0.0, float(state["value"]) - amount)
	r["delay"] = regen_delay
	if float(r["value"]) <= 0.0:
		r["exhausted"] = true
	return r
