extends RefCounted
## Hřiště pohybu (Tělo a útěk, pravidlo 76): rozložení překážek pro zkoušku pocitu z pohybu bez zombií
## („prázdné hřiště 30 s“, bot P1). Čtverec 40 × 40 m, kvádry ve formátu arény
## [střed X, střed Z, šířka X, hloubka Z, výška]. Dveře přibudou, až budou existovat (pravidla 32–40).

## Poloviční strana hřiště (m), obvodové zdi stojí za ní.
const HALF: float = 20.0
const WALL_HEIGHT: float = 3.0

## Sloup 1 × 1 m a sloup 2 × 2 m (obíhání, zastavení u zdi).
const PILLARS: Array = [
	[-12.0, -2.0, 1.0, 1.0, WALL_HEIGHT],
	[-5.0, -2.0, 2.0, 2.0, WALL_HEIGHT],
]
## Řada tří „aut“ s průchozími mezerami 1,6 m.
const CARS: Array = [
	[3.5, -2.0, 4.4, 2.0, 1.5],
	[9.5, -2.0, 4.4, 2.0, 1.5],
	[15.5, -2.0, 4.4, 2.0, 1.5],
]
## Nízký přelezitelný plot (stejný rozměr jako na hřišti).
const FENCE: Array = [-6.0, -11.0, 4.0, 0.2, 0.9]
## Slalom: pět sloupků po 3 m.
const SLALOM: Array = [
	[-12.0, 7.0, 0.3, 0.3, 1.0],
	[-9.0, 7.0, 0.3, 0.3, 1.0],
	[-6.0, 7.0, 0.3, 0.3, 1.0],
	[-3.0, 7.0, 0.3, 0.3, 1.0],
	[0.0, 7.0, 0.3, 0.3, 1.0],
]
## Rovinka 30 m podél jižní strany (+Z): čára přes pruh každý metr od `STRAIGHT_FROM`.
const STRAIGHT_FROM := Vector3(-15.0, 0.0, 15.0)
const STRAIGHT_LENGTH: int = 30
## Šířka pruhu rovinky (délka čáry napříč), m.
const LANE_WIDTH: float = 3.0
## Start hráče 2 m před první čarou rovinky, čelem podél ní.
const START := Vector3(-17.0, 0.1, 15.0)


## Všechny pevné kvádry hřiště (sloupy, auta, plot, slalom) ve formátu arény.
static func blocks() -> Array:
	var out: Array = []
	out.append_array(PILLARS)
	out.append_array(CARS)
	out.append(FENCE)
	out.append_array(SLALOM)
	return out


## Středy čar rovinky (y = 0), jedna na každý metr včetně 0 a 30 m.
static func line_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in STRAIGHT_LENGTH + 1:
		out.append(STRAIGHT_FROM + Vector3(float(i), 0.0, 0.0))
	return out
