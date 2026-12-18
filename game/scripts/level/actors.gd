class_name Actors
extends RefCounted
## Jediné místo, kde se hledají hráči a zombie (docs/architektura.md §6). Bez autoloadu a bez stavu:
## jen statické funkce nad skupinami `player` a `zombie`. Počítá s více hráči (co-op, ADR 0006):
## „toho hráče“ nebere nikdo potichu, buď nejbližší k místu, nebo výslovně `first_player` (dočasné).
##
## Výkon: `players` a `zombies` vrací přímo pole z `SceneTree.get_nodes_in_group` (stejné pořadí,
## žádná kopie navíc), takže je jde volat i v AI každý snímek.

const PLAYER_GROUP: StringName = &"player"
const ZOMBIE_GROUP: StringName = &"zombie"


## Všichni hráči v pořadí skupiny.
static func players(tree: SceneTree) -> Array[Node]:
	return tree.get_nodes_in_group(PLAYER_GROUP)


## Všechny zombie v pořadí skupiny, včetně neaktivních a mrtvých z poolu (filtr je věc volajícího).
static func zombies(tree: SceneTree) -> Array[Node]:
	return tree.get_nodes_in_group(ZOMBIE_GROUP)


## DOČASNÉ do co-opu (ADR 0006): „místní hráč“ pro kameru, UI a ladění = první ve skupině.
## Až bude víc hráčů, nahradí ho hráč daného viewportu. Kde jde o místo ve světě, ber `nearest_player`.
static func first_player(tree: SceneTree) -> Node3D:
	return tree.get_first_node_in_group(PLAYER_GROUP) as Node3D


## Hráč nejblíž k `from` po zemi (shoda: dřívější ve skupině), null = žádný.
static func nearest_player(tree: SceneTree, from: Vector3) -> Node3D:
	var nodes := players(tree)
	var i := nearest_index(positions_of(nodes), from)
	return nodes[i] as Node3D if i >= 0 else null


## Vzdálenost po zemi k nejbližšímu hráči, INF = žádný hráč.
static func nearest_player_distance(tree: SceneTree, from: Vector3) -> float:
	return nearest_distance(positions_of(players(tree)), from)


## Pozice uzlů pro výběr nejbližšího. Uzel, který není Node3D, dostane Vector3.INF (nikdy nevyhraje).
static func positions_of(nodes: Array[Node]) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(nodes.size())
	for i in nodes.size():
		var n := nodes[i] as Node3D
		out[i] = n.global_position if n != null else Vector3.INF
	return out


## Vzdálenost po zemi (XZ), výška se nepočítá.
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Index nejbližší pozice k `from` po zemi, −1 = žádná. Shoda: dřívější index (pořadí skupiny).
static func nearest_index(positions: PackedVector3Array, from: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in positions.size():
		var d := flat_distance(from, positions[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Vzdálenost po zemi k nejbližší pozici, INF = žádná.
static func nearest_distance(positions: PackedVector3Array, from: Vector3) -> float:
	var i := nearest_index(positions, from)
	return flat_distance(from, positions[i]) if i >= 0 else INF
