extends Node3D
## First-person arms in uniform sleeves (Sketchfab "FP arms", rigged), drawn
## with the weapon instead of the full body's arms. Two-bone IK puts each
## hand on the current weapon's grip markers; elbows point down and out.

const MODEL := "res://assets/sketchfab/fp_arms/fp_arms.glb"
const SLEEVE_TINT := Color(0.82, 0.86, 0.66)  # olive drab
## Where the chest bone of the rig sits, relative to the camera.
const CHEST_OFFSET := Vector3(0.0, -0.42, -0.08)
const FINGER_CURL := 75.0
## Finger directions in rig space (+X is the player's left, +Z forward).
## Support hand: palm up under the handguard, fingers wrapping to the right.
const LEFT_FINGERS := Vector3(-1.0, 0.35, 0.3)
## Firing hand: around the pistol grip, fingers wrapping to the left.
const RIGHT_FINGERS := Vector3(1.0, -0.45, 0.2)


@export var weapon_holder_path: NodePath

var _skel: Skeleton3D
var _holder: Node3D
var _targets := {}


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
	var hand_pose := preload("res://scripts/player/hand_pose_modifier.gd").new()
	_skel.add_child(hand_pose)  # after the IK, so it runs second
	hand_pose.hands = {
		_bone("hand.L"): LEFT_FINGERS,
		_bone("hand.R"): RIGHT_FINGERS,
	}
	_pose_hands()


func _process(_delta: float) -> void:
	if _holder == null:
		return
	var grips: Node3D = _holder.current_grips()
	if grips == null:
		return
	# The rig's left hand (L) supports the handguard, the right holds the grip.
	_targets["R"].global_position = grips.get_node("RightHand").global_position
	_targets["L"].global_position = grips.get_node("LeftHand").global_position


## Curl the fingers (each joint bends half of FINGER_CURL) into a grip.
func _pose_hands() -> void:
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		if n.begins_with("point") or n.begins_with("mid") or n.begins_with("ring") or n.begins_with("pink"):
			if not n.contains("_end"):
				_skel.set_bone_pose_rotation(i, rest * Quaternion(Vector3.RIGHT, deg_to_rad(FINGER_CURL / 2.0)))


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
