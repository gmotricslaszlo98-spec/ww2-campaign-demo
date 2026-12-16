extends Node3D
## The player's own body, so you see arms on the weapon and your legs when
## looking down. Uses the rigged WW2 soldier (Mixamo skeleton) re-tinted to
## olive drab, with the head hidden and two-bone IK putting the hands on the
## current weapon's grips. Walk/crouch animations come with Step 2.

const MODEL := "res://assets/sketchfab/panzergrenadier/panzergrenadier.glb"
const HEIGHT := 1.8
const BACK_OFFSET := 0.1  # body sits a little behind the eyes
const FINGER_CURL := 70.0
const LOOK_DOWN_SHIFT := 0.12
const HAND_TWIST_LEFT := 90.0
const HAND_TWIST_RIGHT := -90.0
const UNIFORM_TINT := Color(0.78, 0.8, 0.58)  # field grey -> olive drab

@export var weapon_holder_path: NodePath
@export var head_path: NodePath

var _skel: Skeleton3D
var _ik: TwoBoneIK3D
var _right_target := Node3D.new()
var _left_target := Node3D.new()
var _right_pole := Node3D.new()
var _left_pole := Node3D.new()
var _holder: Node3D
var _head: Node3D


func _ready() -> void:
	_holder = get_node_or_null(weapon_holder_path)
	_head = get_node_or_null(head_path)
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	add_child(model)
	_fit(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		_tint(mi as MeshInstance3D)
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	_skel = found[0]
	var head := _bone("Head")
	if head >= 0:
		_skel.set_bone_pose_scale(head, Vector3.ONE * 0.001)  # we look out through it
	# Hand targets follow the weapon; elbow poles sit low and to the sides.
	for n in [_right_target, _left_target]:
		add_child(n)
	for n in [_right_pole, _left_pole]:
		add_child(n)
	_right_pole.position = Vector3(0.6, 0.9, 0.2)
	_left_pole.position = Vector3(-0.6, 0.9, -0.3)
	_ik = TwoBoneIK3D.new()
	_skel.add_child(_ik)
	_ik.setting_count = 2
	var sides := [["Right", _right_target, _right_pole], ["Left", _left_target, _left_pole]]
	for i in 2:
		var s: Array = sides[i]
		_ik.set_root_bone(i, _bone(s[0] + "Arm"))
		_ik.set_middle_bone(i, _bone(s[0] + "ForeArm"))
		_ik.set_end_bone(i, _bone(s[0] + "Hand"))
		_ik.set_target_node(i, _ik.get_path_to(s[1]))
		_ik.set_pole_node(i, _ik.get_path_to(s[2]))
	_curl_fingers()
	_twist_hands()


## Turn each hand about the forearm so the palm faces the weapon.
func _twist_hands() -> void:
	for side in [["Left", HAND_TWIST_LEFT], ["Right", HAND_TWIST_RIGHT]]:
		var h := _bone(side[0] + "Hand")
		if h >= 0:
			var rest := _skel.get_bone_rest(h).basis.get_rotation_quaternion()
			_skel.set_bone_pose_rotation(h, rest * Quaternion(Vector3.UP, deg_to_rad(side[1])))


## Bend the fingers from the T-pose's flat hand into a grip.
func _curl_fingers() -> void:
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		if not n.contains("Hand") or n.contains("Thumb"):
			continue
		var side := 1.0 if n.contains("Left") else -1.0
		for f in ["Index", "Middle", "Ring", "Pinky"]:
			if n.contains(f):
				var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
				_skel.set_bone_pose_rotation(i, rest * Quaternion(Vector3.FORWARD, side * deg_to_rad(FINGER_CURL)))


func _process(_delta: float) -> void:
	if _head:
		position.y = _head.position.y - 1.65
		# Looking down, slide the body back so you see your chest and legs
		# rather than the inside of your collar.
		var down := clampf(-_head.rotation.x / deg_to_rad(80.0), 0.0, 1.0)
		position.z = down * LOOK_DOWN_SHIFT
	if _holder == null:
		return
	var grips: Node3D = _holder.current_grips()
	if grips == null:
		return
	_right_target.global_position = grips.get_node("RightHand").global_position
	_left_target.global_position = grips.get_node("LeftHand").global_position


func _fit(model: Node3D) -> void:
	var aabb := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n != model:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var a: AABB = t * m.get_aabb()
		aabb = a if first else aabb.merge(a)
		first = false
	var s := HEIGHT / aabb.size.y
	model.scale = Vector3.ONE * s
	var c := aabb.get_center() * s
	model.position = Vector3(-c.x, -aabb.position.y * s, -c.z + BACK_OFFSET)


func _tint(mi: MeshInstance3D) -> void:
	for i in mi.get_surface_override_material_count():
		var mat := mi.get_active_material(i)
		if mat is StandardMaterial3D:
			var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = m.albedo_color * UNIFORM_TINT
			mi.set_surface_override_material(i, m)


func _bone(suffix: String) -> int:
	for i in _skel.get_bone_count():
		var n := _skel.get_bone_name(i)
		if n.begins_with("mixamorig_" + suffix + "_"):
			return i
	return -1
