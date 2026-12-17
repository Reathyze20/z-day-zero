class_name DayClock
extends RefCounted
## Den / noc (docs/design/den_noc.md): čistá pravidla bez scény. Čas běhu `t` (s) → `daylight` 0 (noc) až 1 (den),
## fáze, ztmavení světel, násobiče dohledu, skrytost, aktivita zombie a světlo baterky. Vše deterministické
## a bez stavu, uzel `DayNight` drží čas a jen volá tyto funkce.

## Fáze dne. Určují se z časových hranic, ne z prahu `daylight`, a v čase se nevracejí (pravidlo 2).
enum Phase { DAY, DUSK, NIGHT, DAWN }

const PHASE_NAMES: PackedStringArray = ["DEN", "SOUMRAK", "NOC", "SVÍTÁNÍ"]

## Odstín ztmavení Smyslů mimo pohled hráče (`#1A1F2E`, smysly.md); sdílí ho `Player.tune_view_shade_color`,
## F3 a duchové (pravidlo 10).
const SHADE_TINT := Color("1A1F2E")

## Jas barvy podle Rec. 709 (stejný vzorec pro test minima jasu i tón noci).
const LUMA := Vector3(0.2126, 0.7152, 0.0722)


static func default_params() -> Dictionary:
	return {"dusk_start": 600.0, "dusk_len": 120.0, "night_len": 240.0, "dawn_len": 180.0}


static func phase_name(phase: int) -> String:
	return PHASE_NAMES[phase] if phase >= 0 and phase < PHASE_NAMES.size() else "?"


static func _smooth(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Čas hry z uplynulého času běhu (pravidla 6 a 7): `start_s` posune začátek, při `follows` jde čas
## `spread_speed`krát rychleji, takže noc a fronta zůstanou sladěné.
static func clock_time(elapsed: float, start_s: float, spread_speed: float, follows: bool) -> float:
	return start_s + elapsed * (spread_speed if follows else 1.0)


## 1 ve dne, 0 v noci, mezi tím smoothstep (pravidlo 1).
static func daylight(t: float, p: Dictionary) -> float:
	var dusk_end := float(p["dusk_start"]) + float(p["dusk_len"])
	var night_end := dusk_end + float(p["night_len"])
	var dawn_end := night_end + float(p["dawn_len"])
	if t < float(p["dusk_start"]) or t >= dawn_end:
		return 1.0
	if t < dusk_end:
		return 1.0 - _smooth((t - float(p["dusk_start"])) / maxf(float(p["dusk_len"]), 0.001))
	if t < night_end:
		return 0.0
	return _smooth((t - night_end) / maxf(float(p["dawn_len"]), 0.001))


## Fáze z časových hranic. Po konci svítání je zase DEN (pilot má jednu noc).
static func phase(t: float, p: Dictionary) -> int:
	var dusk_end := float(p["dusk_start"]) + float(p["dusk_len"])
	var night_end := dusk_end + float(p["night_len"])
	var dawn_end := night_end + float(p["dawn_len"])
	if t < float(p["dusk_start"]) or t >= dawn_end:
		return Phase.DAY
	if t < dusk_end:
		return Phase.DUSK
	if t < night_end:
		return Phase.NIGHT
	return Phase.DAWN


## Čas začátku fáze (F6 skok, pravidlo 8).
static func phase_start(ph: int, p: Dictionary) -> float:
	var dusk_end := float(p["dusk_start"]) + float(p["dusk_len"])
	match ph:
		Phase.DUSK:
			return float(p["dusk_start"])
		Phase.NIGHT:
			return dusk_end
		Phase.DAWN:
			return dusk_end + float(p["night_len"])
	return 0.0


## Míra noci n = 1 − daylight.
static func night(daylight_value: float) -> float:
	return clampf(1.0 - daylight_value, 0.0, 1.0)


static func luma(c: Color) -> float:
	return LUMA.x * c.r + LUMA.y * c.g + LUMA.z * c.b


## Barva noci jako čistý odstín (největší složka 1): jas se řeší zvlášť násobičem síly světla, aby
## šedomodrá noc nebyla černá (pravidlo 10).
static func night_tint(night_color: Color) -> Color:
	var m := maxf(night_color.r, maxf(night_color.g, night_color.b))
	if m <= 0.0001:
		return Color.WHITE
	return Color(night_color.r / m, night_color.g / m, night_color.b / m, 1.0)


## Násobič síly světla: 1 ve dne, v noci tolik, aby výsledný jas (odstín × síla) byl `min_luma` dne.
static func energy_factor(daylight_value: float, night_color: Color, min_luma: float) -> float:
	var tl := maxf(luma(night_tint(night_color)), 0.0001)
	return lerpf(1.0, minf(1.0, min_luma / tl), night(daylight_value))


## Vypočtený jas osvětlení vůči dni (1 = den). Nikdy pod `min_luma` (pravidlo 10).
static func lighting_luma(daylight_value: float, night_color: Color, min_luma: float) -> float:
	var n := night(daylight_value)
	var tint_luma := lerpf(1.0, luma(night_tint(night_color)), n)
	return tint_luma * energy_factor(daylight_value, night_color, min_luma)


## Teplý nádech uprostřed soumraku (pravidlo 12): 0 až 1, vrchol uprostřed fáze SOUMRAK, jinde 0.
static func warm_weight(daylight_value: float, ph: int) -> float:
	if ph != Phase.DUSK:
		return 0.0
	var n := night(daylight_value)
	return 4.0 * n * (1.0 - n)


## Barva světla: den → odstín noci podle n, k tomu teplý nádech soumraku.
static func light_color(day_color: Color, night_color: Color, daylight_value: float, warm: float,
		warm_color: Color = Color.WHITE) -> Color:
	var c := day_color.lerp(night_tint(night_color), night(daylight_value))
	if warm > 0.0:
		c = c.lerp(warm_color, clampf(warm, 0.0, 1.0) * 0.6)
	return c


## Vztahy mezi laditelnými čísly (kap. 4): jinak by hra nebyla spravedlivá nebo čitelná.
static func settings_valid(s: Dictionary) -> bool:
	return float(s["night_view_factor"]) > 0.0 and float(s["night_view_factor"]) <= 1.0 \
		and float(s["night_min_luma"]) > 0.0 and float(s["conceal_effect"]) <= 1.0 \
		and float(s["conceal_dark"]) + float(s["conceal_still"]) <= 1.0 and float(s["night_pause"]) <= 1.0


# --- Dohled hráče (pravidla 14–16) ---------------------------------------------

## Násobič dosahu hráčova zraku na postavy: 1 ve dne, `night_factor` v noci (pravidlo 14).
## Násobí `tune_view_range` a `tune_view_peripheral_range`; úhly a blízký smysl se nemění.
static func view_range_factor(daylight_value: float, night_factor: float) -> float:
	return lerpf(1.0, night_factor, night(daylight_value))


## Dosah pro konkrétní postavu: v osvětlené oblasti plný (pravidlo 15), jinak s faktorem. Světlo ruší jen dosah,
## ne zorný úhel ani zeď (pravidlo 16), proto to řeší jen tuhle funkci.
static func effective_view_range(base: float, factor: float, lit: bool) -> float:
	return base if lit else base * factor


# --- Skrytost (pravidla 17–20) -------------------------------------------------

## Skrytost hráče 0 až 1: `n × (dark + still · stojí_nebo_se_plíží)`, ve světle 0, strop 1.
static func conceal(daylight_value: float, still: bool, lit: bool, p: Dictionary) -> float:
	if lit:
		return 0.0
	var c := night(daylight_value) * (float(p["conceal_dark"]) + (float(p["conceal_still"]) if still else 0.0))
	return clampf(c, 0.0, 1.0)


## Úkryt (skupina `hide_spot`, meta `concealment`): do 1 m od něj platí aspoň hodnota úkrytu.
static func with_hide_spot(c: float, spot: float, distance: float) -> float:
	return maxf(c, clampf(spot, 0.0, 1.0)) if distance <= HIDE_SPOT_RANGE else c


const HIDE_SPOT_RANGE: float = 1.0


## Dosah zraku zombie vůči hráči se skrytostí `c`: `base × (1 − effect · c)`. Zorný úhel, blízký smysl a sluch
## se nemění (pravidlo 18), tma hráče nedělá neviditelným.
static func effective_sight(base: float, c: float, effect: float) -> float:
	return maxf(base * (1.0 - effect * clampf(c, 0.0, 1.0)), 0.0)


## Zlomek dosahu zraku, který zombiím vůči hráči zůstane (`1 − effect · c`).
static func sight_factor(c: float, effect: float) -> float:
	return effective_sight(1.0, c, effect)


# --- Aktivita zombie (pravidla 21–22) ------------------------------------------

## Míra noci jako aktivita 0 až 1 (F3).
static func activity(daylight_value: float) -> float:
	return night(daylight_value)


## Rychlost bloudění × tolik (1 ve dne, `night_speed` v noci).
static func wander_speed_mult(daylight_value: float, night_speed: float) -> float:
	return lerpf(1.0, night_speed, activity(daylight_value))


## Šance na pauzu × tolik (1 ve dne, `night_pause` v noci; menší = zombie méně stojí).
static func pause_mult(daylight_value: float, night_pause: float) -> float:
	return lerpf(1.0, night_pause, activity(daylight_value))
