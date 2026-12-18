extends RefCounted
## Token úzkého místa (0.0.7 Domov, pravidla 27–29): kapacita 1. Kdo token drží, je v otvoru; ostatní
## čekají za ním. Uvolní ho držitel (prošel, vyhodili ho ven, chytil hráče), smrt, nebo zánik držitele.

## Rozhodnutí zombie u otvoru: projde bez tokenu, drží token, čeká za držitelem.
enum Gate { FREE, HOLD, WAIT }

var _holder: WeakRef = null


## Vezme token pro `who`. Vrací true, když ho `who` drží (i když už ho držel).
func take(who: Object) -> bool:
	if not is_free_for(who):
		return false
	_holder = weakref(who)
	return true


## Je token volný pro `who` (nikdo ho nedrží, nebo ho drží `who`)?
func is_free_for(who: Object) -> bool:
	var h := holder()
	return h == null or h == who


## Držitel tokenu, nebo null (nikdo, nebo držitel zanikl).
func holder() -> Object:
	if _holder == null:
		return null
	var h: Object = _holder.get_ref()
	if h == null:
		_holder = null
	return h


## Uvolní token, drží-li ho `who` (cizí uvolnění nic nedělá).
func release(who: Object) -> void:
	if holder() == who:
		_holder = null


# --- Geometrie otvoru (čistá logika) --------------------------------------------

## Je `pos` v otvoru se středem `center` a normálou `n`: do `depth` od roviny (obě strany) a do
## `half_width` od osy? Výška se nepočítá.
static func in_zone(pos: Vector3, center: Vector3, n: Vector3, half_width: float, depth: float) -> bool:
	var rel := Vector2(pos.x - center.x, pos.z - center.z)
	var nn := Vector2(n.x, n.z).normalized()
	var across := rel.dot(nn)
	var along := rel.dot(Vector2(-nn.y, nn.x))
	return absf(across) <= depth and absf(along) <= half_width


## Protne lomená čára `points` (poloha zombie a další body cesty) rovinu otvoru do `half_width` od osy?
## Dotyk roviny bez přechodu na druhou stranu se nepočítá.
static func crosses(points: Array, center: Vector3, n: Vector3, half_width: float) -> bool:
	var nn := Vector2(n.x, n.z).normalized()
	var tt := Vector2(-nn.y, nn.x)
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var ra := Vector2(a.x - center.x, a.z - center.z)
		var rb := Vector2(b.x - center.x, b.z - center.z)
		var da := ra.dot(nn)
		var db := rb.dot(nn)
		if da * db >= 0.0:
			continue
		var k := da / (da - db)
		if absf(ra.lerp(rb, k).dot(tt)) <= half_width:
			return true
	return false


## Potřebuje zombie token? V otvoru (`in_zone`), nebo do `approach` od roviny (`plane_dist`) s cestou skrz
## (`crosses_path`). Zombie, která drží hráče (`holding_player`), otvor opouští (pravidlo 29): nepotřebuje.
static func needs(in_zone: bool, plane_dist: float, approach: float, crosses_path: bool,
		holding_player: bool) -> bool:
	if holding_player:
		return false
	return in_zone or (plane_dist <= approach and crosses_path)


## Co zombie udělá (`Gate`): token nepotřebuje → FREE, má ho → HOLD, nemá → WAIT za držitelem; jen uprostřed
## otvoru (`in_zone`) se nezastaví (zastavení ve dveřích by je ucpalo), jde dál bez tokenu.
static func gate(need: bool, got: bool, in_zone: bool) -> int:
	if not need:
		return Gate.FREE
	if got:
		return Gate.HOLD
	return Gate.FREE if in_zone else Gate.WAIT
