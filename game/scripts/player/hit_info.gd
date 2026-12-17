class_name HitInfo
extends RefCounted
## Jeden zásah zombie úderem nebo odstrčením (obrana kolo 2, sekce 11.10). Vyplní ho `Melee`,
## zombie ho zpracuje v `take_hit` a doplní, co se skutečně stalo (`stagger_applied`, `killed`),
## a pošle ho dál v `Events.zombie_hit`. Pocit zásahu (`HitFeel`, kamera) čte jen tenhle záznam.
## Kolo 2B: zóna zásahu, krok kulhání a zda zásah zombii srazil nebo podrazil.

const Logic := preload("res://scripts/player/melee_logic.gd")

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
## Sekce 12 obrany: účinek rány S = clamp(poškození / `tune_strong_hit_damage`) (cuk, záblesk, nápisy)
## a tvrdost rány E = clamp(KE × H / `tune_knockback_energy_ref`) (odhoz). `hardness` výše je tvrdost
## materiálu H, proto se E jmenuje `hit_hardness`.
var effect: float = 0.0
var hit_hardness: float = 0.0
## Vyplní zombie: skutečné nové zapotácení (0 = nezapotácela) a zda zásah zabil.
var stagger_applied: float = 0.0
var killed: bool = false
## Vyplní zombie: reakce (`&"stagger"`, `&"flinch"`, `&"none"`, pravidla 74–77) a skutečný odhoz v m
## (0 bez zapotácení, pravidlo 80; `knockback` výše je odhoz, který rána nabízí).
var reaction: StringName = &"none"
var knockback_applied: float = 0.0
## Kolo 2B: zóna (`MeleeLogic.Zone`, odstrčení = trup), o kolik zásah sníží násobič rychlosti
## (jen nohy, pravidlo 53) a vyplní zombie: zda ji zásah srazil (hlava) nebo podrazil (nohy).
var zone: int = Logic.Zone.TORSO
var limp_step: float = 0.0
var knocked_down: bool = false
## Vyplní zombie: zda před zásahem ležela nebo vstávala (dorazení, pravidlo 73) a její kulhání po zásahu.
var was_down: bool = false
var limp_after: float = 1.0
## Sekce 14 (pravidlo 109): zásah kopnutím (zóna nohy), ne předmětem ani odstrčením.
var kick: bool = false
## Pravidlo 102: kolik m hráč dokročil k zombii během úderu, který zasáhl (0 = bez dokročení).
var followup: float = 0.0


## KE × H, ze kterého rostou hit-stop, otřes, třísky a hlasitost (pravidla 63–67).
func energy_h() -> float:
	return energy * hardness
