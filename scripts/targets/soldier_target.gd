class_name SoldierTarget
extends Node3D
## A German soldier you can shoot. He stands guard, flinches when hit, falls
## away from the shot when killed, and is replaced after a while so there is
## always something to practise on. He does not shoot back yet.

const HEALTH := 100.0
const COME_BACK_AFTER := 12.0

## name, zone, bottom, top, radius, sideways: rough body shapes for bullets.
const ZONES := [
	["head", 1.52, 1.80, 0.12, 0.0],
	["body", 0.90, 1.52, 0.20, 0.0],
	["limb", 0.02, 0.95, 0.10, 0.11],
	["limb", 0.02, 0.95, 0.10, -0.11],
	["limb", 0.80, 1.45, 0.07, 0.25],
	["limb", 0.80, 1.45, 0.07, -0.25],
]

var health := HEALTH
var alive := true

var _pivot := Node3D.new()   # at the feet: tips over when he falls
var _model: Node3D
var _skel: Skeleton3D
var _bodies: Array[StaticBody3D] = []
var _idle := {}              # bone -> standing rotation
var _limp := 0.0
var _limp_pose := {}         # bone -> added rotation when dead
var _flinch := 0.0
var _flinch_dir := Vector3.ZERO
var _time := randf() * 10.0


## Takes over a posed soldier model whose origin is at its feet.
func setup(model: Node3D) -> void:
	_model = model
	add_child(_pivot)
	model.get_parent().remove_child(model)
	_pivot.add_child(model)
	model.position = Vector3(0, model.position.y, 0)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skel.get_bone_count():
		_idle[i] = _skel.get_bone_pose_rotation(i)
	for z in ZONES:
		_add_zone(z)
	# What the player bumps into.
	var solid := StaticBody3D.new()
	solid.collision_layer = 1
	solid.add_child(_capsule(0.0, 1.8, 0.3, 0.0))
	add_child(solid)
	_bodies.append(solid)


## Returns 0 = no effect, 1 = wounded, 2 = killed.
func take_hit(damage: float, _at: Vector3, dir: Vector3) -> int:
	if not alive:
		return 0
	health -= damage
	_flinch = 1.0
	_flinch_dir = global_basis.inverse() * dir
	if health > 0.0:
		return 1
	_die(dir)
	return 2


func _process(delta: float) -> void:
	_time += delta
	if alive:
		_flinch = move_toward(_flinch, 0.0, delta * 3.5)
		var jolt := sin(_flinch * PI) * 0.22
		_pose("Spine", Vector3(-_flinch_dir.z * jolt - 0.01 * sin(_time * 1.6), 0, -_flinch_dir.x * jolt))
		_pose("Neck", Vector3(0, 0.25 * sin(_time * 0.37), 0))


func _die(dir: Vector3) -> void:
	alive = false
	for b in _bodies:
		b.process_mode = Node.PROCESS_MODE_DISABLED
		for c in b.get_children():
			if c is CollisionShape3D:
				c.set_deferred("disabled", true)
	# Fall away from the shot, turned a little at random.
	var flat := (global_basis.inverse() * dir) * Vector3(1, 0, 1)
	flat = (flat.normalized() if flat.length() > 0.05 else Vector3.BACK).rotated(Vector3.UP, randf_range(-0.5, 0.5))
	var axis := Vector3.UP.cross(flat).normalized()
	var forward := flat.z > 0.0  # shot from behind: he drops on his face
	var bend := randf_range(0.5, 0.9)
	_limp_pose = {
		"LeftUpLeg": Vector3(randf_range(0.1, 0.5) * (1.0 if forward else -1.0), 0, 0.12),
		"RightUpLeg": Vector3(randf_range(0.0, 0.3) * (1.0 if forward else -1.0), 0, -0.15),
		"LeftLeg": Vector3(-bend, 0, 0), "RightLeg": Vector3(-bend * 0.4, 0, 0),
		"Spine": Vector3(randf_range(-0.15, 0.15), randf_range(-0.25, 0.25), 0),
		"Neck": Vector3(0.2 * (1.0 if forward else -1.0), randf_range(-0.7, 0.7), 0),
		"LeftArm": Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.9, -0.3)),
		"RightArm": Vector3(randf_range(-0.4, 0.4), 0, randf_range(0.3, 0.9)),
	}
	var fall := create_tween()
	# Knees give way first, then the body tips faster and faster.
	fall.tween_method(_fall_to.bind(axis), 0.0, 1.0, 0.75)
	fall.tween_callback(_landed)
	fall.tween_method(_fall_to.bind(axis), 1.0, 0.965, 0.09)
	fall.tween_method(_fall_to.bind(axis), 0.965, 1.0, 0.09)
	fall.tween_interval(COME_BACK_AFTER)
	fall.tween_callback(_come_back)


func _fall_to(t: float, axis: Vector3) -> void:
	var tip := pow(t, 2.4)
	_pivot.basis = Basis(axis, tip * deg_to_rad(87.0))
	# Sink a little as the knees fold, and rest on the body's own thickness.
	_pivot.position.y = 0.13 * tip - 0.12 * sin(minf(t, 1.0) * PI)
	_limp = smoothstep(0.0, 0.8, t)
	for part in _limp_pose:
		_pose(part, _limp_pose[part] * _limp)


func _landed() -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load("res://assets/audio/body_fall.wav")
	p.unit_size = 5.0
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


func _come_back() -> void:
	health = HEALTH
	alive = true
	_pivot.transform = Transform3D.IDENTITY
	for i in _idle:
		_skel.set_bone_pose_rotation(i, _idle[i])
	for b in _bodies:
		b.process_mode = Node.PROCESS_MODE_INHERIT
		for c in b.get_children():
			if c is CollisionShape3D:
				c.set_deferred("disabled", false)


func _pose(part: String, turn: Vector3) -> void:
	var bone := _bone(part)
	if bone >= 0:
		_skel.set_bone_pose_rotation(bone, _idle[bone] * Quaternion.from_euler(turn))


var _bones := {}

func _bone(part: String) -> int:
	if not _bones.has(part):
		_bones[part] = -1
		for i in _skel.get_bone_count():
			if _skel.get_bone_name(i).begins_with("mixamorig_%s_" % part):
				_bones[part] = i
				break
	return _bones[part]


func _add_zone(z: Array) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 2
	body.collision_mask = 0
	body.set_meta("target", self)
	body.set_meta("zone", z[0])
	body.set_meta("surface", "flesh")
	body.add_child(_capsule(z[1], z[2], z[3], z[4]))
	add_child(body)
	_bodies.append(body)


func _capsule(bottom: float, top: float, radius: float, side: float) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = radius
	c.height = maxf(top - bottom, radius * 2.0)
	col.shape = c
	col.position = Vector3(side, (top + bottom) / 2.0, 0)
	return col
