extends SkeletonModifier3D
## Runs after the arm IK and sets each hand's orientation (the IK only places
## the wrist). fp_arms.gd fills `hands` every frame with the basis each hand
## bone should have, in skeleton space.

var hands := {}  # bone index -> Basis


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	for bone in hands:
		var pose := skel.get_bone_global_pose(bone)
		skel.set_bone_global_pose(bone, Transform3D(hands[bone], pose.origin))
