extends Node3D
## Authored first-person view model, built the way shipped shooters do it:
## an arms rig whose idle, walk and reload clips were made by an animator
## (Sketchfab, by Cransh, CC-BY) holds the weapon on its weapon bone. Our WW2
## weapon replaces the rig's own gun on that bone, so the hands stay exactly
## where the animator put them and follow every clip.
##
## WeaponHolder creates one of these per weapon that has a rig and hands it
## the weapon's fitted pivot (see weapon_holder.gd: barrel along -Z, butt at
## +length/4).

const RIGS := {
	"bolt_rifle": {
		"glb": "res://assets/sketchfab/fps_rifle_rig/fps_rifle_rig.glb",
		"weapon_bone": "Body_057",
		"hide": ["Object_89", "Object_90"],  # the rig's own rifle and sling
		# Where the eye sits in rig space (the rig looks down +Z).
		"eye": Vector3(0.08, 0.19, 0.06),
		# Turns the whole rig (pitch, yaw in degrees) so the barrel comes in
		# from the bottom right and points toward the screen centre.
		"view_turn": Vector2(-1.0, 10.0),
		# The animator's left hand grips from above; turn it this far around
		# the barrel so it cradles the handguard from below.
		"support_roll": -55.0,
		# Then lower it (down, out to the left; metres) so the palm rests on
		# the wood instead of sinking into it.
		"support_drop": Vector2(0.025, 0.012),
		# The rig gun's barrel and top directions in the weapon bone's space,
		# measured from its mesh.
		"forward": Vector3(-0.02, 0.78, 0.625),
		"up": Vector3(-0.10, 0.62, -0.778),
		# Left-arm bones that SupportGrip turns under the handguard.
		"support": {
			"hand": "Hand_L_015",
			"upper": "UpArm_L_03",
			"fore": "Forearm_L_04",
			"wrist_end": "BoneTwist_01.L_end_061",
			"twist": ["BoneTwist_03.L_05", "BoneTwist_02.L_06", "BoneTwist_01.L_07"],
		},
		"anims": {
			"idle": "Rig|SRifle_Idle",
			"walk": "Rig|SRifle_Walk",
			"reload": "Rig|SRifle_Reload_Full",
		},
	},
}

var _anim: AnimationPlayer
var _anims: Dictionary
var _mount: Node3D
var _body: CharacterBody3D
var _busy := false


## `offset` places our weapon's pivot along the rig gun's forward, up and right
## axes so that its grip and handguard land in the animator's hands (measured
## per weapon from both meshes).
func setup(rig_id: String, weapon: Node3D, offset: Vector3) -> void:
	var rig: Dictionary = RIGS[rig_id]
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
	var attach := BoneAttachment3D.new()
	skel.add_child(attach)
	attach.bone_name = rig["weapon_bone"]
	_mount = Node3D.new()
	attach.add_child(_mount)
	var f: Vector3 = (rig["forward"] as Vector3).normalized()
	var r: Vector3 = (rig["up"] as Vector3).cross(f).normalized()
	var u := f.cross(r).normalized()
	# Weapon pivot axes: -Z barrel, +Y top, +X right.
	_mount.transform = Transform3D(Basis(-r, u, -f), f * offset.x + u * offset.y + r * offset.z)
	weapon.get_parent().remove_child(weapon)
	_mount.add_child(weapon)
	weapon.transform = Transform3D.IDENTITY
	weapon.visible = true

	var sup: Dictionary = rig["support"]
	var grip := preload("res://scripts/player/support_grip_modifier.gd").new()
	grip.weapon_bone = skel.find_bone(rig["weapon_bone"])
	grip.hand = skel.find_bone(sup["hand"])
	grip.upper = skel.find_bone(sup["upper"])
	grip.fore = skel.find_bone(sup["fore"])
	grip.wrist_end = skel.find_bone(sup["wrist_end"])
	for t in sup["twist"]:
		grip.twist.append(skel.find_bone(t))
	grip.axis_forward = rig["forward"]
	grip.axis_up = rig["up"]
	grip.roll_degrees = rig["support_roll"]
	grip.hand_drop = rig["support_drop"]
	skel.add_child(grip)

	_anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for key in ["idle", "walk"]:
		_anim.get_animation(_anims[key]).loop_mode = Animation.LOOP_LINEAR
	_anim.animation_finished.connect(func(_n: StringName) -> void: _busy = false)
	_anim.play(_anims["idle"])
	var n: Node = self
	while n != null and not n is CharacterBody3D:
		n = n.get_parent()
	_body = n


func _process(_delta: float) -> void:
	if not visible or _anim == null or _busy:
		return
	var moving := _body != null and Vector2(_body.velocity.x, _body.velocity.z).length() > 1.0 \
			and _body.is_on_floor()
	var want: String = _anims["walk"] if moving else _anims["idle"]
	if _anim.current_animation != want:
		_anim.play(want, 0.25)


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _busy and event.is_action_pressed("reload") and _anims.has("reload"):
		_busy = true
		_anim.play(_anims["reload"], 0.15)

