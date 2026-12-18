class_name MinimapLogic
extends RefCounted
## Čistá logika minimapy (start_a_finale.md D, pravidlo 18a). Svět je (x, z), kamera má yaw `yaw_rad`
## (rotation.y rigu). „Nahoru“ na minimapě je směr pohledu kamery po zemi, tedy nahoru na obrazovce.


## Svět (x, z) -> bod minimapy v px (levý horní roh čtverce `size_px`, hráč ve středu, `radius_m` m = půl strany).
static func to_minimap(world: Vector2, center: Vector2, yaw_rad: float, radius_m: float, size_px: float) -> Vector2:
	var d := world - center
	var c := cos(yaw_rad)
	var s := sin(yaw_rad)
	var screen := Vector2(d.x * c - d.y * s, d.x * s + d.y * c)
	return Vector2(size_px, size_px) * 0.5 + screen * (size_px * 0.5 / maxf(radius_m, 0.001))


## Je bod minimapy uvnitř kruhu vepsaného do čtverce `size_px`?
static func in_circle(p: Vector2, size_px: float) -> bool:
	return p.distance_to(Vector2(size_px, size_px) * 0.5) <= size_px * 0.5


## Značka cíle mimo dosah: bod na okraji kruhu (odsazený o `inset_px`) ve směru k cíli.
static func edge_point(world: Vector2, center: Vector2, yaw_rad: float, size_px: float, inset_px: float) -> Vector2:
	var half := Vector2(size_px, size_px) * 0.5
	var p := to_minimap(world, center, yaw_rad, 1.0, size_px) - half
	var dir := p.normalized() if p.length() > 0.0001 else Vector2(0, -1)
	return half + dir * (size_px * 0.5 - inset_px)


## Směr pohledu hráče na minimapě (jednotkový vektor, y dolů). `facing_yaw` je yaw těla (-z při 0).
static func heading(facing_yaw: float, camera_yaw: float) -> Vector2:
	var f := Vector2(-sin(facing_yaw), -cos(facing_yaw))
	var c := cos(camera_yaw)
	var s := sin(camera_yaw)
	return Vector2(f.x * c - f.y * s, f.x * s + f.y * c)


## Překreslit podklad? Při posunu o `step_m` m nebo natočení kamery o `step_rad`.
static func needs_redraw(last_pos: Vector2, last_yaw: float, pos: Vector2, yaw: float, step_m: float, step_rad: float) -> bool:
	return last_pos.distance_to(pos) >= step_m or absf(angle_difference(last_yaw, yaw)) >= step_rad
