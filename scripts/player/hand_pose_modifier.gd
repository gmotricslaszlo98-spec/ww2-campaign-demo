extends SkeletonModifier3D
## Runs after the arm IK and turns each hand so it holds the weapon: the IK
## only places the wrist, so without this the hands keep their T-pose angle.
## Directions are in the arms rig's skeleton space (+Z forward, +X = player's
## left): `fingers` is where the fingers point, the index side faces forward.

var hands := {}  # bone index -> Vector3 finger direction


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	for bone in hands:
		var y: Vector3 = (hands[bone] as Vector3).normalized()
		var z := Vector3.BACK.slide(y).normalized() * -1.0  # index side forward
		var x := y.cross(z).normalized()
		var pose := skel.get_bone_global_pose(bone)
		skel.set_bone_global_pose(bone, Transform3D(Basis(x, y, z), pose.origin))
