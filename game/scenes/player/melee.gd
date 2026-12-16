extends Node
## Boj zblízka hráče (0.0.3d Obrana, docs/design/obrana.md): drží konstanty vzorců (`tune_*`,
## panel F1). Uzel `Melee` je dítě hráče, každý hráč má svůj (co-op).

@export_range(60.0, 250.0, 1.0) var tune_swing_energy: float = 120.0
@export_range(12.0, 30.0, 0.5) var tune_max_angular_speed: float = 20.0
@export_range(0.4, 0.8, 0.01) var tune_arm_length: float = 0.6
@export_range(0.1, 0.8, 0.01) var tune_arm_inertia: float = 0.35
@export_range(1.0, 2.5, 0.05) var tune_swing_arc: float = 1.6
@export_range(0.05, 0.5, 0.01) var tune_windup: float = 0.2
@export_range(0.0, 0.5, 0.01) var tune_recovery_per_inertia: float = 0.2
@export_range(0.1, 0.6, 0.01) var tune_damage_scale: float = 0.3
@export_range(0.0, 4.0, 0.1) var tune_sharp_bonus: float = 2.0
@export_range(0.0, 0.9, 0.05) var tune_face_spread: float = 0.6
@export_range(0.5, 1.0, 0.01) var tune_reach_base: float = 0.7
@export_range(45.0, 150.0, 1.0) var tune_hit_arc: float = 90.0
@export_range(0.2, 1.0, 0.05) var tune_swing_move_slow: float = 0.5
@export_range(0.0, 10.0, 0.5) var tune_stamina_base: float = 3.0
@export_range(2.0, 15.0, 0.5) var tune_stamina_per_inertia: float = 6.0
@export_range(0.2, 1.0, 0.05) var tune_tired_damage: float = 0.5
@export_range(1.0, 2.5, 0.05) var tune_tired_slowdown: float = 1.5
@export_range(1.0, 4.0, 0.1) var tune_unaware_damage: float = 2.0
@export_range(0.01, 0.08, 0.005) var tune_stagger_per_impulse: float = 0.03
@export_range(0.0, 0.05, 0.005) var tune_stun_per_joule: float = 0.02
@export_range(1.0, 4.0, 0.1) var tune_stagger_max: float = 2.5
@export_range(0.0, 0.08, 0.005) var tune_knockback_per_impulse: float = 0.03
@export_range(0.0, 8.0, 0.5) var tune_hit_noise_base: float = 3.0
@export_range(0.05, 0.3, 0.01) var tune_hit_noise_per_joule: float = 0.15
@export_range(0.0, 20.0, 0.5) var tune_break_noise: float = 10.0
@export_range(0.0, 4.0, 0.1) var tune_drop_noise_per_kg: float = 1.5
@export_range(1000.0, 10000.0, 100.0) var tune_durability_energy: float = 4000.0
@export_range(0.9, 1.5, 0.05) var tune_shove_reach: float = 1.1
@export_range(0.2, 1.5, 0.05) var tune_shove_stagger: float = 0.6
@export_range(0.3, 2.0, 0.05) var tune_shove_knockback: float = 1.2
@export_range(0.0, 25.0, 0.5) var tune_shove_stamina: float = 10.0
@export_range(0.4, 1.5, 0.05) var tune_shove_cycle: float = 0.8
@export_range(0.8, 3.0, 0.05) var tune_pickup_radius: float = 1.5
@export_range(0.0, 1.5, 0.05) var tune_pickup_time: float = 0.4


## Konstanty vzorců pro `WeaponStats` (klíče = jména `tune_*` bez prefixu).
func params() -> Dictionary:
	var result := {}
	for prop: Dictionary in get_property_list():
		var name: String = prop["name"]
		if name.begins_with("tune_"):
			result[name.trim_prefix("tune_")] = get(name)
	return result
