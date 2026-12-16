extends SkeletonModifier3D
## Natočení kosti hlavy kolem svislé osy vůči tělu (procházení zombie 0.0.3b, pravidlo 18).
## Běží po AnimationPlayeru, takže se přičte k pohybu hlavy z klipu (hrbení, kývání).
## Vkládá ho `CharacterVisual` jako dítě Skeleton3D, jen když model má kost `head`.

## Natočení hlavy (rad, kladně = doleva při pohledu shora, stejně jako `rotation.y`).
var yaw: float = 0.0
var bone_name: String = "head"


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or absf(yaw) < 0.0001:
		return
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var head_basis := skeleton.get_bone_global_pose(bone).basis
	# Svislá osa světa v prostoru kostry (model může být importovaný otočený nebo škálovaný).
	var up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	skeleton.set_bone_pose_rotation(bone, head_pose_rotation(parent_basis, head_basis, up, yaw))


## Lokální rotace kosti hlavy (vůči rodiči), aby se její globální póza otočila o `yaw_rad`
## kolem osy `up`. Báze jsou v prostoru kostry.
static func head_pose_rotation(parent_global: Basis, head_global: Basis, up: Vector3, yaw_rad: float) -> Quaternion:
	var turned := Basis(up.normalized(), yaw_rad) * head_global
	return (parent_global.inverse() * turned).orthonormalized().get_rotation_quaternion()
