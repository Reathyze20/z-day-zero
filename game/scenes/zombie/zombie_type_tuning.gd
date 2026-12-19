extends Node
## Laditelné rychlosti jednoho typu zombie (rozhodnutí 2026-12-19). Zombie si uzel vytvoří v `_ready`
## podle `zombie_type` a pojmenuje ho `Type_<typ>`. Panel F1 klíčuje podle jména uzlu, takže
## posuvník `Type_stavbar.tune_chase_speed` ladí všechny stavbaře naráz a ostatní typy nechá být.
## Výchozí hodnoty bere z `ZombieTypes` (exporty níže jsou hodnoty základní zombie).

const Types := preload("res://scripts/zombie/zombie_types.gd")

const NAME_PREFIX := "Type_"

@export_range(2.0, 6.5, 0.05) var tune_chase_speed: float = 4.5
@export_range(2.5, 6.5, 0.05) var tune_burst_speed: float = 6.0

var type_id: StringName = Types.DEFAULT


## Jméno uzlu (a tím klíč v panelu F1) pro typ.
static func node_name_for(id: StringName) -> String:
	return NAME_PREFIX + String(id)


## Uzel ladění daného typu mezi `nodes` (typicky skupina `tunable`), jinak null.
static func find_peer(nodes: Array, id: StringName) -> Node:
	var wanted := node_name_for(id)
	for node: Variant in nodes:
		if node is Node and String((node as Node).name) == wanted and "tune_chase_speed" in node:
			return node as Node
	return null


## Nastaví typ: jméno, výchozí rychlosti typu a skupinu `tunable`. Když už ve hře je zombie stejného
## typu (`peer`), převezme její aktuální naladěné hodnoty (např. ladicí zombie F5 po ladění v F1).
func setup(id: StringName, peer: Node) -> void:
	type_id = id
	name = node_name_for(id)
	var p := Types.profile(id)
	tune_chase_speed = float(p["chase_speed"])
	tune_burst_speed = float(p["burst_speed"])
	if peer != null:
		tune_chase_speed = float(peer.get("tune_chase_speed"))
		tune_burst_speed = float(peer.get("tune_burst_speed"))
	add_to_group("tunable")
