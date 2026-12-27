extends Node3D
## Authored first-person view model, built the way shipped shooters do it:
## an arms rig whose idle, walk and reload clips were made by an animator
## (Sketchfab, by Cransh, CC-BY) holds the weapon on its weapon bone. Our WW2
## weapon replaces the rig's own gun on that bone, so the hands stay exactly
## where the animator put them and follow every clip.
##
## WeaponHolder creates one of these per weapon that has a rig and hands it
## the weapon's fitted pivot (see weapon_holder.gd: barrel along -Z, butt at
## +length/4). WeaponHolder also moves this node around for aiming, sway and
## recoil; this script plays the clips and drives the weapon's moving parts.

## A moment in a clip that others react to: "bolt_open", "bolt_close",
## "eject", "mag_out", "mag_in" or "round_in".
signal cue(what: String)
signal action_finished

const RIGS := {
	"bolt_rifle": {
		"glb": "res://assets/sketchfab/fps_rifle_rig/fps_rifle_rig.glb",
		"weapon_bone": "Body_057",
		"hide": ["Object_89", "Object_90"],  # the rig's own rifle and sling
		"arms_mesh": "Object_9",
		# Where the eye sits in rig space (the rig looks down +Z).
		"eye": Vector3(0.115, 0.245, 0.03),
		# Turns the whole rig (pitch, yaw in degrees) so the barrel comes in
		# from the bottom right and points toward the screen centre.
		"view_turn": Vector2(-1.0, 10.0),
		# Where the animator's trigger finger rests, along the rig gun's
		# forward, up and right axes from the weapon bone. Each weapon is
		# mounted so that its own trigger is there.
		"trigger": Vector3(0.174, 0.040, -0.016),
		# The rig gun's barrel and top directions in the weapon bone's space,
		# measured from its mesh.
		"forward": Vector3(-0.02, 0.78, 0.625),
		"up": Vector3(-0.10, 0.62, -0.778),
		"bolt_bone": "Bolt_059",
		"magazine_bone": "Mag_060",
		"anims": {
			"idle": "Rig|SRifle_Idle",
			"walk": "Rig|SRifle_Walk",
			"fire": "Rig|SRifle_Shot_nosight",
			"reload_magazine": "Rig|SRifle_Reload",
		},
		# Clip times (seconds) of what happens in the clips above.
		"fire_cues": [[0.56, "bolt_open"], [0.66, "eject"], [0.96, "bolt_close"]],
		"magazine_cues": [[0.72, "mag_out"], [2.2, "mag_in"]],
	},
}

## Reloading a rifle from the top reuses the bolt-working clip: open the
## action, hold it open while the hand presses the rounds in, close it.
## [share of the reload time, clip time]
const CLIP_RELOAD_KEYS := [[0.0, 0.12], [0.24, 0.72], [0.30, 0.80], [0.74, 0.80], [0.80, 0.84], [1.0, 1.5]]
const PRESS_FROM := 0.32
const PRESS_TO := 0.72
const PRESSES := 3

var hold: SkeletonModifier3D
var contact: SkeletonModifier3D
## True while a fire or reload clip plays (instead of idle and walk).
var busy := false
var walk_speed_scale := 1.0

var _anim: AnimationPlayer
var _anims: Dictionary
var _rig: Dictionary
var _mount: Node3D
var _skel: Skeleton3D
var _body: CharacterBody3D
var _weapon_bone := -1
var _bolt_bone := -1
var _magazine_bone := -1
var _bolt_rest := Transform3D.IDENTITY      # in the weapon bone's space
var _magazine_rest := Transform3D.IDENTITY
var _bolt: Node3D        # our weapon's own moving parts, in pivot space
var _bolt_axis := Vector3.ZERO
var _magazine: Node3D
var _rounds: Node3D      # the clip of cartridges pressed in while reloading
var _rounds_rest := Vector3.ZERO
var _cues: Array = []
var _clip_reload_time := 0.0  # > 0 while reloading from the top
var _clip_reload_at := 0.0
var _pose_reference := Transform3D.IDENTITY
var _reference_weight := 0.0


## `volume_name` names the weapon's baked solid volume (assets/volumes/).
## `stats` is the weapon's entry in WeaponStats.
func setup(rig_id: String, weapon: Node3D, volume_name: String, stats: Dictionary) -> void:
	var rig: Dictionary = RIGS[rig_id]
	_rig = rig
	_anims = rig["anims"]
	var turn := Node3D.new()
	add_child(turn)
	turn.rotation_degrees = Vector3(rig["view_turn"].x, rig["view_turn"].y, 0.0)
	var model := (load(rig["glb"]) as PackedScene).instantiate() as Node3D
	turn.add_child(model)
	# The rig faces +Z and the camera looks down -Z.
	model.rotation.y = PI
	var eye: Vector3 = rig["eye"]
	model.position = Vector3(eye.x, -eye.y, eye.z)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name in rig["hide"]:
			m.visible = false
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_skel = skel
	_weapon_bone = skel.find_bone(rig["weapon_bone"])
	_bolt_bone = skel.find_bone(rig["bolt_bone"])
	_magazine_bone = skel.find_bone(rig["magazine_bone"])
	var attach := BoneAttachment3D.new()
	skel.add_child(attach)
	attach.bone_name = rig["weapon_bone"]
	_mount = Node3D.new()
	attach.add_child(_mount)
	var f: Vector3 = (rig["forward"] as Vector3).normalized()
	var r: Vector3 = (rig["up"] as Vector3).cross(f).normalized()
	var u := f.cross(r).normalized()
	var trigger: Vector3 = stats["hold"]["trigger"]
	var offset: Vector3 = (rig["trigger"] as Vector3) - Vector3(-trigger.z, trigger.y, trigger.x)
	# Weapon pivot axes: -Z barrel, +Y top, +X right.
	_mount.transform = Transform3D(Basis(-r, u, -f), f * offset.x + u * offset.y + r * offset.z)
	weapon.get_parent().remove_child(weapon)
	_mount.add_child(weapon)
	weapon.transform = Transform3D.IDENTITY
	weapon.visible = true

	hold = preload("res://scripts/player/weapon_hold_modifier.gd").new()
	hold.weapon_bone = _weapon_bone
	hold.mount = _mount.transform
	hold.left = _hand_bones(skel, "L")
	hold.right = _hand_bones(skel, "R")
	hold.hold_stats = stats["hold"]
	skel.add_child(hold)

	contact = preload("res://scripts/player/hand_contact_modifier.gd").new()
	contact.volume = WeaponVolume.load_baked("res://assets/volumes/%s.vol" % volume_name)
	contact.weapon_hold = hold
	contact.weapon_bone = _weapon_bone
	contact.mount = _mount.transform
	contact.hands.assign([hold.left, hold.right])
	contact.probes = _skin_probes(model.find_child(rig["arms_mesh"], true, false), skel)
	skel.add_child(contact)  # added last, so it runs after the hold

	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for key in ["idle", "walk"]:
		_anim.get_animation(_anims[key]).loop_mode = Animation.LOOP_LINEAR
	_anim.animation_finished.connect(func(_n: StringName) -> void: _finish_action())
	_anim.play(_anims["idle"])
	_anim.seek(0.0, true)

	# Where everything rests while the weapon is simply held.
	var from_weapon_bone := skel.get_bone_global_pose(_weapon_bone).affine_inverse()
	_bolt_rest = from_weapon_bone * skel.get_bone_global_pose(_bolt_bone)
	_magazine_rest = from_weapon_bone * skel.get_bone_global_pose(_magazine_bone)
	var to_weapon := (skel.get_bone_global_pose(_weapon_bone) * _mount.transform).affine_inverse()
	for arm in [hold.left, hold.right]:
		arm["rest"] = to_weapon * skel.get_bone_global_pose(arm["hand"]).origin

	_split_moving_parts(weapon, stats)
	var n: Node = self
	while n != null and not n is CharacterBody3D:
		n = n.get_parent()
	_body = n


func _process(delta: float) -> void:
	if _anim == null:
		return
	if _clip_reload_time > 0.0:
		_step_clip_reload(delta)
	elif not busy:
		var moving := _body != null and Vector2(_body.velocity.x, _body.velocity.z).length() > 1.0 \
				and _body.is_on_floor()
		var want: String = _anims["walk"] if moving else _anims["idle"]
		if _anim.current_animation != want:
			_anim.play(want, 0.25)
		_anim.speed_scale = walk_speed_scale if moving else 1.0
	if busy:
		var now := _anim.current_animation_position if _anim.current_animation != "" else INF
		while not _cues.is_empty() and now >= _cues[0][0]:
			cue.emit(_cues.pop_front()[1])
	else:
		_reference_weight = move_toward(_reference_weight, 0.0, delta * 6.0)
	_move_parts()


## Kicks and works the bolt (bolt-action rifles).
func play_fire() -> void:
	_start(_anims["fire"], 1.0, _rig["fire_cues"], 0.0)
	_reference_weight = 0.6  # keep the clip's kick from filling the view when aiming


## Swaps the box magazine in `seconds`.
func play_magazine_reload(seconds: float) -> void:
	var clip: String = _anims["reload_magazine"]
	_start(clip, _anim.get_animation(clip).length / seconds, _rig["magazine_cues"], 0.12)


## Opens the action and presses cartridges in from the top, in `seconds`.
func play_clip_reload(seconds: float) -> void:
	_start(_anims["fire"], 1.0, _rig["fire_cues"].filter(func(c: Array) -> bool: return c[1] != "eject"), 0.0)
	_clip_reload_time = seconds
	_clip_reload_at = 0.0
	_anim.pause()


## Drops whatever clip is playing and goes back to holding the weapon.
func cancel() -> void:
	_clip_reload_time = 0.0
	busy = false
	_cues = []
	_reference_weight = 0.0
	_anim.speed_scale = 1.0
	_anim.play(_anims["idle"])
	if _rounds:
		_rounds.visible = false


## The weapon pivot's pose in this node's space, as the current clip has it.
func weapon_pose() -> Transform3D:
	var to_skel := Transform3D.IDENTITY
	var n: Node = _skel
	while n != self:
		to_skel = (n as Node3D).transform * to_skel
		n = n.get_parent()
	return to_skel * _skel.get_bone_global_pose(_weapon_bone) * _mount.transform


## The pose to line the sights up from. Idle and walk motion is cancelled out
## so the sights stay steady, but a fire clip still moves the gun: during one,
## this stays at the pose the clip started from.
func aim_reference() -> Transform3D:
	return weapon_pose().interpolate_with(_pose_reference, _reference_weight)


func _start(clip: String, speed: float, cues: Array, blend: float) -> void:
	busy = true
	_cues = cues.duplicate()
	_clip_reload_time = 0.0
	_anim.speed_scale = speed
	_anim.stop(true)
	_anim.play(clip, blend)
	if blend == 0.0:
		_anim.seek(0.0, true)
	_pose_reference = weapon_pose()
	_reference_weight = 1.0


func _finish_action() -> void:
	if not busy:
		return
	for c in _cues:  # a slow frame may have skipped the last ones
		cue.emit(c[1])
	_cues = []
	_clip_reload_time = 0.0
	busy = false
	_anim.speed_scale = 1.0
	_anim.play(_anims["idle"], 0.15)
	action_finished.emit()


func _step_clip_reload(delta: float) -> void:
	var before := _clip_reload_at / _clip_reload_time
	_clip_reload_at += delta
	var share := _clip_reload_at / _clip_reload_time
	if share >= 1.0:
		_finish_action()
		return
	var at := 0.0
	for i in range(1, CLIP_RELOAD_KEYS.size()):
		var a: Array = CLIP_RELOAD_KEYS[i - 1]
		var b: Array = CLIP_RELOAD_KEYS[i]
		if share <= b[0]:
			at = lerpf(a[1], b[1], (share - a[0]) / (b[0] - a[0]))
			break
	var press := clampf((share - PRESS_FROM) / (PRESS_TO - PRESS_FROM), 0.0, 1.0)
	if press > 0.0 and press < 1.0:
		at -= 0.07 * (0.5 - 0.5 * cos(press * TAU * PRESSES))
	_anim.play(_anims["fire"])
	_anim.seek(at, true)
	_anim.pause()
	var press_before := clampf((before - PRESS_FROM) / (PRESS_TO - PRESS_FROM), 0.0, 1.0)
	if floori(press * PRESSES - 0.5) > floori(press_before * PRESSES - 0.5):
		cue.emit("round_in")
	if _rounds:
		_rounds.visible = share > PRESS_FROM - 0.06 and press < 1.0
		_rounds.position = _rounds_rest + Vector3(0, lerpf(0.045, -0.02, press), 0)


## Slides our weapon's bolt and magazine the way the clip moves the rig's own.
func _move_parts() -> void:
	var from_weapon_bone := _skel.get_bone_global_pose(_weapon_bone).affine_inverse()
	if _bolt:
		var at := from_weapon_bone * _skel.get_bone_global_pose(_bolt_bone)
		var back := (_bolt_rest.origin - at.origin).dot((_rig["forward"] as Vector3).normalized())
		var turn := _bolt_rest.basis.get_rotation_quaternion().angle_to(at.basis.get_rotation_quaternion())
		var basis := Basis(Vector3.BACK, turn)
		_bolt.transform = Transform3D(basis, _bolt_axis - basis * _bolt_axis + Vector3(0, 0, back))
	if _magazine:
		var moved := from_weapon_bone * _skel.get_bone_global_pose(_magazine_bone) * _magazine_rest.affine_inverse()
		_magazine.transform = _mount.transform.affine_inverse() * moved * _mount.transform


# --- moving parts of the weapon models -----------------------------------------

func _split_moving_parts(weapon: Node3D, stats: Dictionary) -> void:
	if stats.has("bolt_parts"):
		_bolt = _gather(weapon, stats["bolt_parts"])
		_bolt_axis = stats["bolt_axis"]
	if stats.has("magazine_parts"):
		_magazine = _gather(weapon, stats["magazine_parts"])
	elif stats.has("magazine_box"):
		_magazine = _cut_out(weapon, stats["magazine_box"])
	if stats.has("clip_rounds"):
		_rounds = _make_clip(stats["clip_rounds"])
		_rounds_rest = stats["breech"]
		_rounds.visible = false
		weapon.add_child(_rounds)


## Moves the named meshes under one new node so they can move together.
func _gather(weapon: Node3D, names: Array) -> Node3D:
	var part := Node3D.new()
	weapon.add_child(part)
	for part_name in names:
		var mi := weapon.find_child(part_name, true, false) as MeshInstance3D
		if mi == null:
			push_warning("Weapon part %s not found" % part_name)
			continue
		var t := _pivot_transform(mi, weapon)
		mi.get_parent().remove_child(mi)
		part.add_child(mi)
		mi.transform = t
	return part


## Cuts the triangles inside `box` (pivot space) out of the weapon's meshes.
func _cut_out(weapon: Node3D, box: AABB) -> Node3D:
	var part := Node3D.new()
	for node in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var t := _pivot_transform(mi, weapon)
		var stay := ArrayMesh.new()
		var move := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var inside := PackedInt32Array()
			var outside := PackedInt32Array()
			for i in range(0, index.size(), 3):
				var tri := index.slice(i, i + 3)
				var all_in := true
				for v in tri:
					all_in = all_in and box.has_point(t * verts[v])
				if all_in:
					inside.append_array(tri)
				else:
					outside.append_array(tri)
			for target in [[stay, outside], [move, inside]]:
				if (target[1] as PackedInt32Array).is_empty():
					continue
				arrays[Mesh.ARRAY_INDEX] = target[1]
				var mesh: ArrayMesh = target[0]
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh.surface_set_material(mesh.get_surface_count() - 1, mi.get_active_material(s))
		if move.get_surface_count() == 0:
			continue
		mi.mesh = stay
		var cut := MeshInstance3D.new()
		cut.mesh = move
		cut.transform = t
		cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(cut)
	weapon.add_child(part)
	return part


func _pivot_transform(node: Node3D, pivot: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != pivot:
		t = n.transform * t
		n = n.get_parent()
	return t


## A clip of rifle cartridges: columns side by side, rows stacked upwards.
func _make_clip(layout: Vector2i) -> Node3D:
	var clip := Node3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.53, 0.25)
	brass.metallic = 0.9
	brass.roughness = 0.35
	var copper := brass.duplicate() as StandardMaterial3D
	copper.albedo_color = Color(0.62, 0.36, 0.24)
	var steel := brass.duplicate() as StandardMaterial3D
	steel.albedo_color = Color(0.25, 0.25, 0.26)
	var case := CylinderMesh.new()
	case.top_radius = 0.0055
	case.bottom_radius = 0.006
	case.height = 0.057
	case.radial_segments = 12
	var bullet := CylinderMesh.new()
	bullet.top_radius = 0.0008
	bullet.bottom_radius = 0.0041
	bullet.height = 0.024
	bullet.radial_segments = 12
	var strip := BoxMesh.new()
	strip.size = Vector3(0.0125 * layout.x - 0.006, 0.0125 * layout.y + 0.004, 0.0015)
	for x in layout.x:
		for y in layout.y:
			var at := Vector3((x - (layout.x - 1) / 2.0) * 0.0125, (y + 0.5) * 0.0125, 0.0)
			_clip_mesh(clip, case, at + Vector3(0, 0, 0.012), brass)
			_clip_mesh(clip, bullet, at + Vector3(0, 0, -0.0285), copper)
	var strip_mi := _clip_mesh(clip, strip, Vector3(0, 0.00625 * layout.y, 0.0415), steel)
	strip_mi.rotation = Vector3.ZERO
	return clip


func _clip_mesh(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation.x = -PI / 2.0  # cylinders stand on Y; lay them along the barrel
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# --- the arms rig --------------------------------------------------------------

## Bones of one hand of this rig ("L" or "R"): the arm chain, the palm and
## the finger chains from knuckle to tip (thumb last).
func _hand_bones(skel: Skeleton3D, side: String) -> Dictionary:
	var b := func(prefix: String) -> int:
		for i in skel.get_bone_count():
			if skel.get_bone_name(i).begins_with(prefix):
				return i
		return -1
	var bone := func(num: int) -> int: return b.call("Bone_%s.%03d_" % [side, num])
	var fingers := []
	var palm := [b.call("Hand_%s_" % side)]
	for base in [4, 8, 12, 16]:
		palm.append(bone.call(base))
		fingers.append([bone.call(base + 1), bone.call(base + 2), bone.call(base + 3)])
	palm.append(bone.call(20))
	fingers.append([bone.call(21), bone.call(22)])
	var knuckles := []
	for f in 4:
		knuckles.append(skel.get_bone_global_rest(palm[0]).affine_inverse() * skel.get_bone_global_rest(fingers[f][0]).origin)
	return {
		"side": side,
		"knuckles": knuckles,
		"twist": [b.call("BoneTwist_03.%s_" % side), b.call("BoneTwist_02.%s_" % side), b.call("BoneTwist_01.%s_0" % side)],
		"hand": palm[0],
		"upper": b.call("UpArm_%s_" % side),
		"fore": b.call("Forearm_%s_" % side),
		"wrist_end": b.call("BoneTwist_01.%s_end" % side),
		"palm": palm,
		"fingers": fingers,
	}


## Points on the hands' skin, each in the space of the bone that moves it
## most, at most 24 per bone.
func _skin_probes(arms: MeshInstance3D, skel: Skeleton3D) -> Dictionary:
	var all := {}
	for s in arms.mesh.get_surface_count():
		var arr := arms.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / v.size()
		for i in v.size():
			var best := 0
			for k in per:
				if weights[i * per + k] > weights[i * per + best]:
					best = k
			var bind := bones[i * per + best]
			var bone := skel.find_bone(arms.skin.get_bind_name(bind))
			if not all.has(bone):
				all[bone] = PackedVector3Array()
			all[bone].append(arms.skin.get_bind_pose(bind) * v[i])
	var out := {}
	for bone in all:
		var pts: PackedVector3Array = all[bone]
		var step := maxi(1, pts.size() / 24)
		var keep := PackedVector3Array()
		for i in range(0, pts.size(), step):
			keep.append(pts[i])
		out[bone] = keep
	return out
