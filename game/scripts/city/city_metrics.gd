extends RefCounted
## Tabulka metrik města (docs/design/mesto.md, sekce 5 a 7): jediný zdroj rozměrů, čte ji
## stavba města i kontrola seedu. Hodnoty z 0.0.3e se nemění; nejsou to tune, mění je jen rozhodnutí.

## Výřez a mřížky.
const SLICE_SIZE: float = 400.0
const CENTER_STEP: float = 50.0
const ZONE_GRID: int = 2
const RING: float = 150.0
const GRID_CELL: float = 0.5
const MAX_POCKET: float = 25.0
const MIN_BUILDINGS: int = 40

## Tělo hráče a zombie (kapsle `player.tscn`, `zombie.tscn`).
const BODY_RADIUS: float = 0.35
const BODY_HEIGHT: float = 1.8

## Průchody (m).
const PASS_1: float = 1.2
const PASS_15: float = 1.8
const PASS_2: float = 2.4

## Ulice: šířka vozovky podle třídy (`prepare_city.py` už zapisuje `w`), chodník o 2 cm výš.
const STREET_WIDTH: Dictionary = {&"primary": 8.0, &"residential": 6.0, &"service": 4.0, &"footway": 2.0}
const ROAD_HEIGHT: float = 0.01
const SIDEWALK_RAISE: float = 0.02

## Bariéry (pravidlo 18): výška podle typu, ne podle tagu `height`.
const FENCE_HEIGHT: float = 1.0
const GATE_HEIGHT: float = 1.2
const HEDGE_HEIGHT: float = 1.4
const WALL_HEIGHT: float = 1.8
const FENCE_THICKNESS: float = 0.1
const GATE_THICKNESS: float = 0.1
const HEDGE_THICKNESS: float = 0.8
const WALL_THICKNESS: float = 0.3

## Okrajový zátaras (pravidlo 25).
const BARRICADE_HEIGHT: float = 1.8
const BARRICADE_THICKNESS: float = 0.6

## Auto (pravidlo 20): délka × šířka × výška.
const CAR_LENGTH: float = 4.2
const CAR_WIDTH: float = 1.8
const CAR_HEIGHT: float = 1.5
const CAR_GAP_MAX: float = 1.8

## Zrak blokuje překážka vyšší než tohle (`zombie_arena.gd`).
const VIEW_BLOCK_HEIGHT: float = 1.2

## Budovy.
const FLOOR_HEIGHT: float = 3.0
const DOOR_W: float = 1.0
const DOOR_H: float = 2.1

## Rozestup úkrytů na trase (m), 2–4 s běhu.
const COVER_MIN: float = 9.0
const COVER_MAX: float = 18.0

## Rychlosti z 0.0.3e (m/s).
const SPEED_SNEAK: float = 1.6
const SPEED_WALK: float = 3.5
const SPEED_RUN: float = 4.5
const SPEED_SPRINT: float = 6.5

## Navmesh výřezu (log 2026-12-17: Recast zaokrouhlí poloměr na buňky, proto 0,5 jako aréna).
const NAV_CELL: float = 0.25
const NAV_AGENT_RADIUS: float = 0.5

## POI aspoň tak daleko od zdí (pravidlo 30).
const POI_WALL_CLEAR: float = 0.6

## Fyzikální vrstvy jako v aréně (pravidlo 24).
const WORLD_LAYER: int = 1
const WALL_LAYER: int = 2
