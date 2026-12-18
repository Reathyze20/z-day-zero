extends Node3D
## Greybox baterka na zemi (0.0.8): hráč do 1,5 m ji zvedne klávesou E. Loot z 0.0.6 ji později nahradí.

const PICK_RANGE: float = 1.5


func _physics_process(_delta: float) -> void:
	if not Input.is_action_just_pressed("interact"):
		return
	for n in get_tree().get_nodes_in_group("player"):
		var pl := n as Player
		if pl == null or Vector2(pl.global_position.x - global_position.x, pl.global_position.z - global_position.z).length() > PICK_RANGE:
			continue
		if pl.give_flashlight():
			queue_free()
			return
