extends Node3D
## The player's own body: you see your chest and gear when looking down, and
## it casts your shadow. Uses the rigged WW2 soldier (Mixamo skeleton)
## re-tinted to olive drab, with the head and arms hidden (the arms you see
## are the first-person arms rig). Walk/crouch animations come with Step 2.

const MODEL := "res://assets/sketchfab/panzergrenadier/panzergrenadier.glb"
const HEIGHT := 1.8
const BACK_OFFSET := 0.1  # body sits a little behind the eyes
const LOOK_DOWN_SHIFT := 0.12
const UNIFORM_TINT := Color(0.78, 0.8, 0.58)  # field grey -> olive drab

@export var head_path: NodePath

var _skel: Skeleton3D
var _head: Node3D


func _ready() -> void:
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
	# The arms you see come from the first-person arms rig, so hide these.
	for side in ["Left", "Right"]:
		var arm := _bone(side + "Arm")
		if arm >= 0:
			_skel.set_bone_pose_scale(arm, Vector3.ONE * 0.001)

func _process(_delta: float) -> void:
	if _head:
		position.y = _head.position.y - 1.65
		# Looking down, slide the body back so you see your chest and legs
		# rather than the inside of your collar.
		var down := clampf(-_head.rotation.x / deg_to_rad(80.0), 0.0, 1.0)
		position.z = down * LOOK_DOWN_SHIFT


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
