extends Node3D
## First-person arms in uniform sleeves (Sketchfab "FP arms", rigged), drawn
## with the weapon instead of the full body's arms. Each palm is placed flat
## on the weapon at the palm markers measured from the weapon's surface: the
## hand is turned to match the marker, the wrist position that puts the palm
## there is worked out, and two-bone IK bends the arm to reach it. Fingers
## curl around the weapon; elbows point down and out.

const MODEL := "res://assets/sketchfab/fp_arms/fp_arms.glb"
const SLEEVE_TINT := Color(0.82, 0.86, 0.66)  # olive drab
## Where the chest bone of the rig sits, relative to the camera.
const CHEST_OFFSET := Vector3(0.0, -0.42, -0.18)
## How far each finger joint bends to wrap the weapon (degrees).
const FINGER_CURL_LEFT := 38.0
const FINGER_CURL_RIGHT := 42.0
const THUMB_CURL := 15.0


@export var weapon_holder_path: NodePath

var _skel: Skeleton3D
var _holder: Node3D
var _targets := {}
var _hand_pose: SkeletonModifier3D
var _palm_local := {}  # side -> palm surface centre in hand-bone space


func _ready() -> void:
	_holder = get_node_or_null(weapon_holder_path)
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	model.rotation.y = PI  # the rig faces +Z; the camera looks down -Z
	model.position = CHEST_OFFSET
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tint(m)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	var ik := TwoBoneIK3D.new()
	_skel.add_child(ik)
	ik.setting_count = 2
	var i := 0
	for side in ["L", "R"]:
		var target := Node3D.new()
		var pole := Node3D.new()
		add_child(target)
		add_child(pole)
		# Elbows: down, out to the side and a little back.
		pole.position = Vector3(-0.55 if side == "L" else 0.55, -0.7, 0.1)
		_targets[side] = target
		ik.set_root_bone(i, _bone("arm." + side))
		ik.set_middle_bone(i, _bone("elbow." + side))
		ik.set_end_bone(i, _bone("hand." + side))
		ik.set_target_node(i, ik.get_path_to(target))
		ik.set_pole_node(i, ik.get_path_to(pole))
		i += 1
	_hand_pose = preload("res://scripts/player/hand_pose_modifier.gd").new()
	_skel.add_child(_hand_pose)  # after the IK, so it runs second
	for side in ["L", "R"]:
		_palm_local[side] = _palm_centre(side)
	_pose_fingers()


func _process(_delta: float) -> void:
	if _holder == null:
		return
	var grips: Node3D = _holder.current_grips()
	if grips == null:
		return
	var skel_basis_inv := _skel.global_basis.inverse()
	var poses := {}
	for side in ["L", "R"]:
		var marker := grips.get_node("LeftPalm" if side == "L" else "RightPalm") as Node3D
		var g := marker.global_transform
		var fingers := -g.basis.z.normalized()
		var palm_n := g.basis.y.normalized()
		# Hand bone axes: +Y along the fingers; the palm faces -X on the left
		# hand and +X on the right one.
		var x := -palm_n if side == "L" else palm_n
		var z := x.cross(fingers).normalized()
		x = fingers.cross(z).normalized()
		var hand_basis := Basis(x, fingers, z)
		# Wrist = palm point minus the palm's offset from the wrist.
		_targets[side].global_position = g.origin - hand_basis * (_palm_local[side] as Vector3)
		poses[_bone("hand." + side)] = (skel_basis_inv * hand_basis).orthonormalized()
	_hand_pose.hands = poses


## Palm surface centre relative to the hand bone: between the palm bone and
## the knuckles, offset out to the skin on the palm side.
func _palm_centre(side: String) -> Vector3:
	var hand := _bone("hand." + side)
	var inv := _skel.get_bone_global_rest(hand).affine_inverse()
	var palm := inv * _skel.get_bone_global_rest(_bone("palm." + side)).origin
	var knuckle := inv * _skel.get_bone_global_rest(_bone("middle1." + side)).origin
	var centre := palm.lerp(knuckle, 0.5)
	# Measured on the rig: the left palm's skin sits ~8 cm from the bone line
	# along the palm normal, the right one ~2 cm.
	var out := Vector3(0.08 if side == "L" else 0.018, 0, 0)
	return centre + out


## Fingers wrap around the weapon; the thumb rests lightly against it.
func _pose_fingers() -> void:
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		if n.contains("_end"):
			continue
		var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var curl := FINGER_CURL_LEFT if n.contains(".L") else FINGER_CURL_RIGHT
		if n.begins_with("thumb"):
			curl = THUMB_CURL
		elif not (n.begins_with("point") or n.begins_with("mid") or n.begins_with("ring") or n.begins_with("pink")):
			continue
		_skel.set_bone_pose_rotation(i, rest * Quaternion(Vector3.RIGHT, deg_to_rad(curl)))


func _tint(mi: MeshInstance3D) -> void:
	for s in mi.get_surface_override_material_count():
		var mat := mi.get_active_material(s)
		if mat is StandardMaterial3D:
			var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = m.albedo_color * SLEEVE_TINT
			mi.set_surface_override_material(s, m)


func _bone(prefix: String) -> int:
	for i in _skel.get_bone_count():
		if _skel.get_bone_name(i).begins_with(prefix + "_"):
			return i
	return -1
