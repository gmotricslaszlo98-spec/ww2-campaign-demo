extends Node3D
## Authored first-person view model, built the way shipped shooters do it:
## an arms rig whose idle, walk and reload clips were made by an animator
## (Sketchfab, by Cransh, CC-BY) holds the weapon on its weapon bone. Our WW2
## weapon replaces the rig's own gun on that bone, so the hands stay exactly
## where the animator put them and follow every clip. Reloads
## and working a bolt are led by our own hand paths (clip_reload.gd,
## magazine_reload.gd).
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
		"bolt_travel": 0.072,
		"anims": {
			"idle": "Rig|SRifle_Idle",
			"walk": "Rig|SRifle_Walk",
			"fire": "Rig|SRifle_Shot_nosight",
		},
	},
	"smg": {
		"glb": "res://assets/sketchfab/fps_smg_rig/fps_smg_rig.glb",
		"scale": 0.505,  # its skeleton is 1.98 times life size
		"weapon_bone": "PBody_058",
		"hide": ["Object_93", "Object_94", "Object_96"],
		"arms_mesh": "Object_9",
		"eye": Vector3(0.125, 0.250, 0.10),
		"view_turn": Vector2(-1.0, 7.0),
		"trigger": Vector3(0.060, 0.098, 0.0),
		"forward": Vector3(0, 0, 1),
		"up": Vector3(0, 1, 0),
		"magazine_bone": "Pmag_061",
		# Centre of the foot of the rig gun's magazine, along the same axes as
		# "trigger". The left hand and the magazine it carries are moved by the
		# distance from here to our weapon's magazine foot.
		"magazine_foot": Vector3(0.0, -0.200, 0.0),
		"anims": {
			"idle": "Rig|KDW_DPose_Idle",
			"walk": "Rig|KDW_Walk",
			"reload_magazine": "Rig|KDW_Reload_fast",
		},
		"magazine_cues": [[0.66, "mag_out"], [2.50, "mag_in"]],
		"magazine_grip_time": 0.6,  # the left hand is on the magazine here
		"reload_end": 3.45,  # the rest of the clip only settles
	},
}

## The right hand on the bolt handle: where its fingers point and the index
## finger's side faces, and where the tips of index, middle, ring, little finger
## and thumb go, seen from the knob.
const HANDLE_HAND := [Vector3(-0.62, 0.05, -0.78), Vector3(0.1, 1.0, 0.1)]
const HANDLE_TIPS := [Vector3(-0.004, 0.006, -0.017), Vector3(-0.004, -0.010, -0.017),
	Vector3(0.002, -0.026, -0.012), Vector3(0.012, -0.040, -0.004), Vector3(-0.004, 0.004, 0.018)]
## The same for the left hand (mirrored for the right) on a submachine gun's cocking handle.
const COCKING_HAND := [Vector3(0.38, 0.55, -0.74), Vector3(-0.1, 0.75, 0.6)]
const COCKING_TIPS := [Vector3(0.000, 0.004, -0.017), Vector3(-0.002, -0.012, -0.017),
	Vector3(-0.010, -0.028, -0.014), Vector3(-0.022, -0.042, -0.008), Vector3(-0.002, 0.004, 0.018)]
const BOLT_TURN := 40.0  # degrees the rig's bolt, and so ours, turns to open

const BOLT_CYCLE := 0.09  # seconds a self-loading bolt takes back and forth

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
var _grip := Transform3D.IDENTITY  # the right hand at rest, in weapon space
var _grip_fingers := {}
var _bolt: Node3D        # our weapon's own moving parts, in pivot space
var _bolt_axis := Vector3.ZERO
var _handle := Vector3.ZERO      # its handle, in pivot space
var _on_handle: LedHand
var _magazine: Node3D
var _clip_reload: ClipReload  # rifles loaded from the top
var _slide := 0.0        # how far back a self-loading bolt is, 0 to 1
var _slide_travel := 0.0
var _slide_bolt: AABB
var _rod: Node3D
var _cycle := 0.0        # > 0 while that bolt cycles after a shot
var _locked_back := false
var _was_locked_back := false  # when the reload began
var _cues: Array = []
var _clip_reloading := false
var _cycling := false      # the bolt by hand, after a shot
var _reload_at := 0.0     # seconds into a reload from the top
var _reload_speed := 1.0
var _magazine_reload: MagazineReload  # weapons with a box magazine
var _cocking_reload: MagazineReload   # the same for an empty gun to be cocked
var _magazine_reloading: MagazineReload  # the one going on, if any
var _waited := 0.0        # how long the clip has stood still for cocking
var _open_bolt: Node3D    # of guns that fire from an open bolt
var _open_bolt_travel := 0.0
var _open_bolt_modelled := 0.0  # where the model has it: 0 forward, 1 back
var _uncocked := false    # that bolt is forward: the gun ran empty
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
	model.scale = Vector3.ONE * float(rig.get("scale", 1.0))
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name in rig["hide"]:
			m.visible = false
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	_skel = skel
	_weapon_bone = skel.find_bone(rig["weapon_bone"])
	_bolt_bone = skel.find_bone(rig.get("bolt_bone", ""))
	_magazine_bone = skel.find_bone(rig.get("magazine_bone", ""))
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
	if _bolt_bone >= 0:
		_bolt_rest = from_weapon_bone * skel.get_bone_global_pose(_bolt_bone)
		_handle = stats.get("bolt_handle", Vector3.ZERO)
	var to_weapon := (skel.get_bone_global_pose(_weapon_bone) * _mount.transform).affine_inverse()
	for arm in [hold.left, hold.right]:
		arm["rest"] = to_weapon * skel.get_bone_global_pose(arm["hand"]).origin
	_grip = to_weapon * skel.get_bone_global_pose(hold.right["hand"])
	_grip.basis = _grip.basis.orthonormalized()
	_grip_fingers = _finger_pose(hold.right)
	if _bolt_bone >= 0:  # the fire clip swings the whole arm
		for part in ["upper", "fore"]:
			hold.right_kept[hold.right[part]] = to_weapon * skel.get_bone_global_pose(hold.right[part])
	hold.right_kept[hold.right["hand"]] = _grip
	hold.right_kept_fingers = _grip_fingers
	if _magazine_bone >= 0:
		_plan_magazine_reload(stats, f, u, r)

	_split_moving_parts(weapon, stats)
	var n: Node = self
	while n != null and not n is CharacterBody3D:
		n = n.get_parent()
	_body = n


func _process(delta: float) -> void:
	if _anim == null:
		return
	if _clip_reloading:
		_step_clip_reload(delta)
	elif not busy:
		var moving := _body != null and Vector2(_body.velocity.x, _body.velocity.z).length() > 1.0 \
				and _body.is_on_floor()
		var want: String = _anims["walk"] if moving else _anims["idle"]
		if _anim.current_animation != want:
			_anim.play(want, 0.25)
		_anim.speed_scale = walk_speed_scale if moving else 1.0
	if busy:
		var now := _reload_at
		if not _clip_reloading:
			now = _anim.current_animation_position if _anim.current_animation != "" else INF
			if _magazine_reloading == _cocking_reload and _cocking_reload:
				now = _wait_for_cocking(now, delta)
		while not _cues.is_empty() and now >= _cues[0][0]:
			cue.emit(_cues.pop_front()[1])
		if _cycling:
			_clip_reload.step(minf(now, _clip_reload.length))  # the clip ends a little later
		if _magazine_reloading:
			_magazine_reloading.step(now)
			hold.left_led = _magazine_reloading.hand
			hold.left_fingers = _magazine_reloading.fingers
			if _magazine_reloading.cocks_right():
				hold.right_led = _magazine_reloading.right_hand
				hold.right_fingers = _magazine_reloading.right_fingers
				var since := now - MagazineReload.RIGHT_LEAVES
				var until := MagazineReload.RIGHT_BACK - MagazineReload.RIGHT_LEAVES
				hold.right_led_weight = _led_weight(since, until, 0.12)
				hold.right_arm_weight = _led_weight(since, until, 0.30)
				hold.right_cocking = _magazine_reloading.cocking
			else:
				hold.left_cocking = _magazine_reloading.cocking
			hold.left_led_weight = _led_weight(now, _magazine_reloading.back, 0.12)
			hold.left_arm_weight = _led_weight(now, _magazine_reloading.back, 0.40)
			if now >= _rig["reload_end"] + _waited:
				_finish_action()
	else:
		_reference_weight = move_toward(_reference_weight, 0.0, delta * 6.0)
	_move_parts(delta)
	if _on_handle:
		_lead_right_hand()


## Kicks and works the bolt (bolt-action rifles).
func play_fire() -> void:
	_clip_reload.start_cycle(hold.right_held(_grip), _grip_fingers)
	_start(_anims["fire"], 1.0, _clip_reload.events, 0.0)
	_cycling = true
	_reference_weight = 0.6  # keep the clip's kick from filling the view when aiming


## Swaps the box magazine in `seconds`. An `empty` gun that fires from an open
## bolt is then cocked, which takes longer.
func play_magazine_reload(seconds: float, empty: bool) -> void:
	var clip: String = _anims["reload_magazine"]
	_start(clip, float(_rig["reload_end"]) / seconds, _rig["magazine_cues"], 0.0)
	_magazine_reloading = _magazine_reload
	if empty and _cocking_reload:
		_magazine_reloading = _cocking_reload
		_uncocked = true
		_cues.append([MagazineReload.PULL[1] + _cocking_reload.later - 0.04, "bolt_open"])


## Opens the action (unless it is already locked open) and presses cartridges
## in from the top. `seconds` is the time with opening it.
func play_clip_reload(seconds: float) -> void:
	_was_locked_back = _locked_back
	_clip_reload.start(hold.right_held(_grip), _grip_fingers, false)
	_reload_speed = _clip_reload.length / seconds
	if _locked_back:
		_clip_reload.start(hold.right_held(_grip), _grip_fingers, true)
	_start(_anims["idle"], 1.0, _clip_reload.events, 0.15)
	_clip_reloading = true
	_reload_at = 0.0


## Moves a self-loading rifle's bolt for one shot; after the last round it
## stays open.
func cycle_bolt(last_round: bool) -> void:
	if _slide_travel > 0.0:
		_cycle = BOLT_CYCLE
		_locked_back = last_round
	elif _open_bolt:
		_cycle = BOLT_CYCLE
		_uncocked = last_round


## Drops whatever clip is playing and goes back to holding the weapon.
func cancel() -> void:
	if _clip_reloading:
		_locked_back = _was_locked_back
	_end_reload()
	busy = false
	_cues = []
	_reference_weight = 0.0
	_anim.speed_scale = 1.0
	_anim.play(_anims["idle"])


## True once a reload from the top is over but for the hand's way back.
func reload_is_settling() -> bool:
	return _clip_reloading and _clip_reload.is_settling(_reload_at)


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
	_end_reload()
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
	if _magazine_reloading:
		_uncocked = false
	for c in _cues:  # a slow frame may have skipped the last ones
		cue.emit(c[1])
	_cues = []
	_end_reload()
	busy = false
	_anim.speed_scale = 1.0
	_anim.play(_anims["idle"], 0.15)
	action_finished.emit()


func _end_reload() -> void:
	_magazine_reloading = null
	_waited = 0.0
	hold.left_led_weight = 0.0
	hold.left_arm_weight = 0.0
	hold.left_cocking = 0.0
	hold.right_cocking = 0.0
	hold.right_led_weight = 0.0
	hold.right_arm_weight = 0.0
	if _magazine:
		_magazine.transform = Transform3D.IDENTITY
	_clip_reloading = false
	_cycling = false
	if _clip_reload:
		_clip_reload.visible = false


## Holds the reload clip still while the handle is drawn back. Returns the time
## in the whole reload for the time `at` in the clip.
func _wait_for_cocking(at: float, delta: float) -> float:
	if at >= _cocking_reload.waits_from and _waited < MagazineReload.PULL_TIME:
		if _anim.speed_scale > 0.0:
			_reload_speed = _anim.speed_scale
			_anim.speed_scale = 0.0
		_waited = minf(_waited + delta * _reload_speed, MagazineReload.PULL_TIME)
		if _waited >= MagazineReload.PULL_TIME:
			_anim.speed_scale = _reload_speed
	return at + _waited


func _step_clip_reload(delta: float) -> void:
	_reload_at += delta * _reload_speed
	if _reload_at >= _clip_reload.length:
		_finish_action()
		return
	_clip_reload.step(_reload_at)
	if _slide_travel > 0.0:
		_locked_back = _clip_reload.bolt_back >= 1.0


## How much a hand is led, `now` seconds into a path that ends at `end`. It
## starts and ends where the hand is anyway, so this only hands over the details.
func _led_weight(now: float, end: float, over: float) -> float:
	return smoothstep(0.0, over, now) * (1.0 - smoothstep(end - over, end, now))


## Puts the right hand on the bolt handle or the cartridge clip.
func _lead_right_hand() -> void:
	var weight := 0.0
	var arm_weight := 0.0
	if _clip_reloading or _cycling:
		var now := _reload_at if _clip_reloading else _anim.current_animation_position
		hold.right_led = _clip_reload.hand
		hold.right_fingers = _clip_reload.fingers
		weight = _led_weight(now, _clip_reload.length, 0.12)
		arm_weight = _led_weight(now, _clip_reload.length, 0.40)
		if _cycling:
			# The elbow only swings back once the hand is home: when aiming it
			# would cross the sights.
			arm_weight = smoothstep(0.0, 0.3, now) * (1.0 - smoothstep(_clip_reload.length - 0.06, _clip_reload.length + 0.2, now))
	hold.right_led_weight = weight
	hold.right_arm_weight = arm_weight


## Where the bolt handle is with the bolt turned up and drawn back by 0 to 1.
func _handle_at(turn: float, back: float) -> Vector3:
	if _slide_travel > 0.0:
		return _handle + Vector3(0, 0, back * _slide_travel)
	return _bolt_pose(turn * deg_to_rad(BOLT_TURN), back * float(_rig["bolt_travel"])) * _handle


func _bolt_pose(turn: float, back: float) -> Transform3D:
	var basis := Basis(Vector3.BACK, turn)
	return Transform3D(basis, _bolt_axis - basis * _bolt_axis + Vector3(0, 0, back))


func _mirrored(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)


func _finger_pose(arm: Dictionary) -> Dictionary:
	var out := {arm["palm"][-1]: _skel.get_bone_pose_rotation(arm["palm"][-1])}  # the thumb's base
	for chain in arm["fingers"]:
		for bone in chain:
			out[bone] = _skel.get_bone_pose_rotation(bone)
	return out


## Takes the left hand's grip on the magazine from the reload clip and moves it
## to our magazine. `f`, `u` and `r` are the rig gun's axes.
func _plan_magazine_reload(stats: Dictionary, f: Vector3, u: Vector3, r: Vector3) -> void:
	var foot: Vector3 = _rig["magazine_foot"]
	var rig_foot := _mount.transform.affine_inverse() * (f * foot.x + u * foot.y + r * foot.z)
	var to_ours := (stats["magazine_foot"] as Vector3) - rig_foot + Vector3(0, -0.015, 0)  # nearer the foot: ours is shorter
	var held_fingers := _finger_pose(hold.left)
	_anim.play(_anims["reload_magazine"])
	_anim.seek(_rig["magazine_grip_time"], true)
	var grip := (_skel.get_bone_global_pose(_weapon_bone) * _mount.transform).affine_inverse() \
			* _skel.get_bone_global_pose(hold.left["hand"])
	grip = Transform3D(grip.basis.orthonormalized(), grip.origin + to_ours)
	var grip_fingers := _finger_pose(hold.left)
	var straight := {}
	for bone in grip_fingers:
		straight[bone] = _skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	var top: Vector3 = (stats["magazine_foot"] as Vector3) + Vector3(0, 0.15, 0)
	var open := HandPath.blend(grip_fingers, straight, 0.6)
	_magazine_reload = MagazineReload.new(hold.left_held(), held_fingers, grip, grip_fingers, open, top)
	if stats.has("cocking_handle"):
		var right := []
		var arm: Dictionary = hold.left
		var facing: Array = COCKING_HAND
		var tips: Array = COCKING_TIPS
		var open_hand := open
		if stats["cocking_hand"] == "right":
			arm = hold.right
			facing = facing.map(_mirrored)
			tips = tips.map(_mirrored)
			open_hand = _grip_fingers.duplicate()
			for bone in open_hand:
				open_hand[bone] = open_hand[bone].slerp(_skel.get_bone_rest(bone).basis.get_rotation_quaternion(), 0.6)
			right = [hold.right_held(_grip), _grip_fingers, open_hand]
		for bone in open_hand:
			_skel.set_bone_pose_rotation(bone, open_hand[bone])
		var on_handle := LedHand.fit(_skel, arm, _skel.get_bone_global_pose(_weapon_bone) * _mount.transform,
				facing, Vector3.ZERO, 0.5, tips)
		_cocking_reload = MagazineReload.new(hold.left_held(), held_fingers, grip, grip_fingers, open, top,
				on_handle, stats["cocking_handle"], stats["open_bolt_travel"], right)
	_anim.play(_anims["idle"])
	_anim.seek(0.0, true)


## Slides our weapon's bolt and magazine the way the clip moves the rig's own.
func _move_parts(delta: float) -> void:
	var from_weapon_bone := _skel.get_bone_global_pose(_weapon_bone).affine_inverse()
	if _slide_travel > 0.0:
		if _cycle > 0.0:
			_cycle = maxf(_cycle - delta, 0.0)
			var back := sin(_cycle / BOLT_CYCLE * PI)
			_slide = maxf(back, _slide) if _locked_back else back
		elif _clip_reloading:
			_slide = _clip_reload.bolt_back
		elif _locked_back:
			_slide = 1.0
		else:
			_slide = move_toward(_slide, 0.0, delta / 0.05)
		_rod.position.z = _slide * _slide_travel
		# The bolt would come out behind the receiver, so it also gets shorter
		# there, out of sight.
		var front: float = _slide_bolt.position.z
		var length := 1.0 - 0.5 * _slide
		_bolt.scale.z = length
		_bolt.position.z = front + _slide * _slide_travel - front * length
	elif _bolt:
		var at := from_weapon_bone * _skel.get_bone_global_pose(_bolt_bone)
		var back := (_bolt_rest.origin - at.origin).dot((_rig["forward"] as Vector3).normalized())
		var turn := _bolt_rest.basis.get_rotation_quaternion().angle_to(at.basis.get_rotation_quaternion())
		if _clip_reloading or _cycling:
			turn = _clip_reload.bolt_turn * deg_to_rad(BOLT_TURN)
			back = _clip_reload.bolt_back * float(_rig["bolt_travel"])
		_bolt.transform = _bolt_pose(turn, back)
	if _magazine and _magazine_reloading:
		_magazine.transform = _magazine_reloading.magazine
	if _open_bolt:
		var back := 0.0 if _uncocked else 1.0
		if _cycle > 0.0:  # forward with the shot, and back unless it was the last
			_cycle = maxf(_cycle - delta, 0.0)
			var share := 1.0 - _cycle / BOLT_CYCLE
			back = maxf(1.0 - share * 3.0, 0.0 if _uncocked else share * 1.5 - 0.5)
		elif _magazine_reloading and _uncocked:
			back = _magazine_reloading.pulled
		_open_bolt.position.z = (back - _open_bolt_modelled) * _open_bolt_travel


# --- moving parts of the weapon models -----------------------------------------

func _split_moving_parts(weapon: Node3D, stats: Dictionary) -> void:
	if stats.has("bolt_parts"):
		_bolt = _gather(weapon, stats["bolt_parts"])
		_bolt_axis = stats["bolt_axis"]
	elif stats.has("slide_bolt"):
		_slide_bolt = stats["slide_bolt"]
		_bolt = _cut_out(weapon, _slide_bolt)
		_rod = _cut_out(weapon, stats["slide_rod"], true)
		_slide_travel = stats["slide_travel"]
	if stats.has("magazine_parts"):
		_magazine = _gather(weapon, stats["magazine_parts"])
	if stats.has("open_bolt"):
		_open_bolt = _gather(weapon, stats["open_bolt"])
		_open_bolt_travel = stats["open_bolt_travel"]
		_open_bolt_modelled = stats.get("open_bolt_modelled", 0.0)
	if stats.has("bolt_handle"):
		_anim.play(_anims["fire"])
		_anim.seek(LedHand.CLIP_TIME, true)
		# Thumb behind the handle, fingers in front of it.
		_on_handle = LedHand.fit(_skel, hold.right, _skel.get_bone_global_pose(_weapon_bone) * _mount.transform,
				HANDLE_HAND, Vector3.ZERO, 0.5, HANDLE_TIPS)
	if stats.has("clip_rounds"):
		_clip_reload = ClipReload.new()
		weapon.add_child(_clip_reload)
		_clip_reload.setup(stats, _skel, hold.right,
				_skel.get_bone_global_pose(_weapon_bone) * _mount.transform, _on_handle, _handle_at)
		_anim.play(_anims["idle"])
		_anim.seek(0.0, true)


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


## Cuts the triangles inside `box` (pivot space) out of the weapon's
## meshes, for moving parts that are modelled in one piece with the rest. With
## `rightmost`, only the connected piece reaching furthest right is taken.
func _cut_out(weapon: Node3D, box: AABB, rightmost := false) -> Node3D:
	var part := Node3D.new()
	for node in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var t := _pivot_transform(mi, weapon)
		var stay := ArrayMesh.new()
		var move := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = t * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var inside := PackedInt32Array()
			var outside := PackedInt32Array()
			for i in range(0, index.size(), 3):
				var tri := index.slice(i, i + 3)
				if box.has_point(verts[tri[0]]) and box.has_point(verts[tri[1]]) and box.has_point(verts[tri[2]]):
					inside.append_array(tri)
				else:
					outside.append_array(tri)
			if rightmost and not inside.is_empty():
				var split := _rightmost_piece(verts, inside)
				inside = split[0]
				outside.append_array(split[1])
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


## Splits triangles into the connected piece with the rightmost point, and the
## rest. Corners at the same place count as connected.
func _rightmost_piece(verts: PackedVector3Array, index: PackedInt32Array) -> Array:
	var at := {}  # place -> triangles touching it
	var first := index[0]
	for i in index.size():
		var place := Vector3i((verts[index[i]] * 20000.0).round())
		if not at.has(place):
			at[place] = PackedInt32Array()
		at[place].append(i / 3)
		if verts[index[i]].x > verts[first].x:
			first = index[i]
	var taken := {}
	var open := [Vector3i((verts[first] * 20000.0).round())]
	while not open.is_empty():
		var place: Vector3i = open.pop_back()
		for t in at.get(place, PackedInt32Array()):
			if not taken.has(t):
				taken[t] = true
				for k in 3:
					open.append(Vector3i((verts[index[t * 3 + k]] * 20000.0).round()))
		at.erase(place)
	var piece := PackedInt32Array()
	var rest := PackedInt32Array()
	for t in index.size() / 3:
		(piece if taken.has(t) else rest).append_array(index.slice(t * 3, t * 3 + 3))
	return [piece, rest]


func _pivot_transform(node: Node3D, pivot: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != pivot:
		t = n.transform * t
		n = n.get_parent()
	return t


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
	var ends := []
	for tip in ["007", "011", "015", "019", "022"]:
		ends.append(b.call("Bone_%s.%s_end" % [side, tip]))
	return {
		"side": side,
		"ends": ends,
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
