class_name HitInfo
extends RefCounted
## Jeden zásah zombie úderem nebo odstrčením (obrana kolo 2, sekce 11.10). Vyplní ho `Melee`,
## zombie ho zpracuje v `take_hit` a doplní, co se skutečně stalo (`stagger_applied`, `killed`),
## a pošle ho dál v `Events.zombie_hit`. Pocit zásahu (`HitFeel`, kamera) čte jen tenhle záznam.
## Zóny zásahu (hlava / trup / nohy) přibudou v části B.

## Materiál pro odstrčení holou rukou (není `ItemData.MaterialKind`).
const MATERIAL_NONE: int = -1

## Útočník (hráč). V co-opu podle něj kamera pozná „svůj“ zásah.
var attacker: Node3D = null
## Poškození už s bonusem zezadu a únavou.
var damage: float = 0.0
## Zapotácení a odhození, která úder nabízí (zombie je může odmítnout odolností).
var stagger: float = 0.0
var knockback: float = 0.0
## Vodorovný směr od útočníka k zombii.
var dir: Vector3 = Vector3.ZERO
## Hybnost p (kg·m/s), energie KE (J), tvrdost H, ostrost s a materiál předmětu.
var impulse: float = 0.0
var energy: float = 0.0
var hardness: float = 0.0
var sharpness: float = 0.0
var material: int = MATERIAL_NONE
## Místo zásahu ve světě (třísky, zvuk).
var point: Vector3 = Vector3.ZERO
## Délka hit-stopu útočníka i zombie (pravidlo 63), s.
var hitstop: float = 0.0
## Vyplní zombie: skutečné nové zapotácení (0 = nezapotácela) a zda zásah zabil.
var stagger_applied: float = 0.0
var killed: bool = false


## KE × H, ze kterého rostou hit-stop, otřes, třísky a hlasitost (pravidla 63–67).
func energy_h() -> float:
	return energy * hardness
