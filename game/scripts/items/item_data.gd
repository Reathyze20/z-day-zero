class_name ItemData
extends Resource
## Předmět jako data (0.0.3d Obrana, docs/design/obrana.md, pravidla 1–3). Šest fyzikálních
## čísel; bojové statistiky se z nich vždy počítají (`weapon_stats.gd`), ručně se neladí.
## Pole pro jídlo a inventář (`tags`, `nutrition`, `hydration`, `slots`) čekají na 0.0.6.

## Materiál určuje tvrdost, zvučnost a křehkost (tabulka v `WeaponStats.material_constants`).
enum MaterialKind { WOOD, STEEL, CAST_IRON, GLASS, PLASTIC }

## Strojové jméno (měření pokusů, F3).
@export var id: StringName = &""
## Jméno pro F3 (1. pád), např. „Litinová pánev“.
@export var display_name: String = ""
## Jméno do popisku „E: vzít …“ (4. pád), např. „pánev“.
@export var prompt_name: String = ""
## Rozměry kvádru v m (X šířka, Y výška na zemi, Z hloubka).
@export var size: Vector3 = Vector3(0.1, 0.1, 0.1)
## Hmotnost v kg.
@export var mass: float = 1.0
@export var material: MaterialKind = MaterialKind.WOOD
## 0 = tupý, 1 = ostří / hrot.
@export_range(0.0, 1.0, 0.01) var sharpness: float = 0.0
## Šíře úderné plochy: 0 = tyč / hrot, 1 = plochá deska.
@export_range(0.0, 1.0, 0.01) var face: float = 0.0
## Pevnost konstrukce: 1 = jeden kus kovu, 0,3 = slepovaná židle.
@export_range(0.0, 1.0, 0.01) var sturdiness: float = 1.0

# --- Pro 0.0.6 (loot a potřeby), 0.0.3d je nepoužívá ---
@export var tags: PackedStringArray = PackedStringArray()
@export var nutrition: float = 0.0
@export var hydration: float = 0.0
@export var slots: int = 1


## Délka = nejdelší rozměr `size` (m).
func length() -> float:
	return maxf(size.x, maxf(size.y, size.z))
