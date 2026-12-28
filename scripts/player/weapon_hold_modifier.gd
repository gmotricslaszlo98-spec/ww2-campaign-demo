extends SkeletonModifier3D
## Runs after the arms clip and puts both hands where each weapon is really
## held. The clips were made for another rifle, whose trigger ours is mounted
## on (see view_model.gd), so:
##  - the right hand keeps the animator's grip, turned around the trigger to
##    suit a straight stock or a pistol grip;
##  - the left hand, a fist around a vertical grip in the clips, is laid palm
##    up under the fore-end with the fingers wrapping up the far side;
##  - when a clip takes the left hand to the magazine, the hand follows the clip,
##    shifted to where our weapon has its magazine; the right hand is led to our
##    bolt handle and cartridge clip instead of the rig gun's;
##  - the shoulders drop while aiming so the sleeves stay out of the sights.
## hand_contact_modifier.gd then settles the fingers on the surface.

var weapon_bone := -1
## The weapon pivot relative to the weapon bone.
var mount := Transform3D.IDENTITY
## Bones of each arm: see view_model.gd _hand_bones(), plus "twist".
var left: Dictionary
var right: Dictionary
## The weapon's "hold" entry in WeaponStats.
var hold_stats: Dictionary
## 0 from the hip, 1 aiming.
var aim := 0.0
## 1 while that hand holds the weapon, 0 when a clip has moved it away.
var left_hold := 1.0
var right_hold := 1.0
## Set by the view model while a clip takes the left hand to the magazine:
## 1 = fully off the fore-end. The hand is then moved by `left_shift` (weapon
## space), from the rig gun's magazine to ours.
var left_away := 0.0
var left_shift := Vector3.ZERO
## Set by the view model while it leads the right hand to the bolt handle or a
## cartridge clip: where the hand goes (weapon space), its fingers' rotations by
## bone, and how much that counts over the clip being played.
var right_led := Transform3D.IDENTITY
var right_led_weight := 0.0
var right_fingers := {}

## Where the right elbow points while led: down and out, clear of the view.
const LED_ELBOW := Vector3(0.7, -1.0, 0.1)
## How far the shoulders move while aiming, in weapon space (metres).
const AIM_SHOULDER_LEFT := Vector3(-0.08, -0.24, 0.0)
const AIM_SHOULDER_RIGHT := Vector3(0.10, -0.32, 0.04)
## And the left one while that hand changes the magazine.
const MAGAZINE_SHOULDER := Vector3(-0.03, -0.13, 0.04)
## Palm skin to the middle of the hand (metres).
const PALM_THICKNESS := 0.024


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weapon_bone < 0:
		return
	var weapon := sk.get_bone_global_pose(weapon_bone) * mount
	left_hold = 1.0 - left_away
	right_hold = _holding(sk, weapon, right, 0.015, 0.06)
	var grip := right_hold
	_place(sk, weapon, right, _right_target(sk, weapon, grip), AIM_SHOULDER_RIGHT * aim)
	if right_led_weight > 0.0:
		for bone in right_fingers:
			sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(right_fingers[bone], right_led_weight))
	right_hold = grip * (1.0 - right_led_weight)
	_place(sk, weapon, left, _left_target(sk, weapon), AIM_SHOULDER_LEFT * aim + MAGAZINE_SHOULDER * left_away)


func _holding(sk: Skeleton3D, weapon: Transform3D, arm: Dictionary, near: float, far: float) -> float:
	var at := weapon.affine_inverse() * sk.get_bone_global_pose(arm["hand"]).origin
	return 1.0 - smoothstep(near, far, at.distance_to(arm["rest"]))


func _right_target(sk: Skeleton3D, weapon: Transform3D, grip: float) -> Transform3D:
	var h := weapon.affine_inverse() * sk.get_bone_global_pose(right["hand"])
	var trigger: Vector3 = hold_stats["trigger"]
	var turn := Basis(Vector3.RIGHT, deg_to_rad(hold_stats["right_pitch"]))
	var held := Transform3D(turn * h.basis, trigger + turn * (h.origin - trigger) + (hold_stats["right_shift"] as Vector3))
	return weapon * h.interpolate_with(held, grip).interpolate_with(right_led, right_led_weight)


func _left_target(sk: Skeleton3D, weapon: Transform3D) -> Transform3D:
	var h := weapon.affine_inverse() * sk.get_bone_global_pose(left["hand"])
	var away := Transform3D(h.basis, h.origin + left_shift)
	if left_hold <= 0.0:
		return weapon * away
	# The hand's own axes: wrist to knuckles, little finger to index, palm.
	var knuckles: Array = left["knuckles"]  # index .. little, in hand space
	var middle: Vector3 = (knuckles[1] + knuckles[2]) / 2.0
	var own := _frame(middle, knuckles[0] - knuckles[3])
	# Under the fore-end: palm up, fingers across to the right and forward.
	var across := deg_to_rad(hold_stats["support_yaw"])
	var fingers := Vector3(cos(across), 0.0, -sin(across))
	var toward_index := Vector3(-sin(across), 0.0, -cos(across))
	var tilt := Basis(Vector3.FORWARD, deg_to_rad(hold_stats["support_roll"]))
	var wanted := _frame(tilt * fingers, tilt * toward_index)
	var basis := wanted * own.inverse()
	var palm := (hold_stats["support"] as Vector3) + tilt * Vector3(0, -PALM_THICKNESS, 0)
	var held := Transform3D(basis, palm - basis * (middle * 0.72))
	return weapon * away.interpolate_with(held, left_hold)


## Right-handed frame with X along `fingers` and Z near `index_side`.
func _frame(fingers: Vector3, index_side: Vector3) -> Basis:
	var x := fingers.normalized()
	var y := index_side.cross(x).normalized()
	return Basis(x, y, x.cross(y))


func _place(sk: Skeleton3D, weapon: Transform3D, arm: Dictionary, target: Transform3D, shoulder: Vector3) -> void:
	var before := sk.get_bone_global_pose(arm["hand"])
	if shoulder != Vector3.ZERO:
		var g := sk.get_bone_global_pose(arm["upper"])
		g.origin += weapon.basis.orthonormalized() * shoulder
		sk.set_bone_global_pose(arm["upper"], g)
	sk.set_bone_global_pose(arm["hand"], target)
	var elbow := Vector3.ZERO
	if arm == right and right_led_weight > 0.0:
		elbow = weapon.basis.orthonormalized() * LED_ELBOW.normalized() * right_led_weight
	reach(sk, arm, target.origin, elbow)
	_twist_forearm(sk, arm, target.basis, before.basis)


## Bends upper arm and forearm so the wrist lands on `target`, keeping the
## elbow on the side it is on, or drawn toward `elbow_to` as far as that is long
## (0 to 1).
static func reach(sk: Skeleton3D, arm: Dictionary, target: Vector3, elbow_to := Vector3.ZERO) -> void:
	var upper: int = arm["upper"]
	var fore: int = arm["fore"]
	var s := sk.get_bone_global_pose(upper).origin
	var e := sk.get_bone_global_pose(fore).origin
	var w := sk.get_bone_global_pose(arm["wrist_end"]).origin
	var a := s.distance_to(e)
	var b := e.distance_to(w)
	var to_t := target - s
	var d := clampf(to_t.length(), absf(a - b) + 0.001, a + b - 0.001)
	var t_dir := to_t.normalized()
	var side := (e - s) - t_dir * (e - s).dot(t_dir)
	if side.length() < 0.0001:
		return
	side = side.normalized()
	if elbow_to != Vector3.ZERO:
		var pull := elbow_to - t_dir * elbow_to.dot(t_dir)
		side = (side * (1.0 - elbow_to.length()) + pull).normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var elbow := s + t_dir * a * cos_a + side * a * sqrt(1.0 - cos_a * cos_a)
	_aim(sk, upper, e - s, elbow - s)
	var e2 := sk.get_bone_global_pose(fore).origin
	var w2 := sk.get_bone_global_pose(arm["wrist_end"]).origin
	_aim(sk, fore, w2 - e2, target - e2)


## Spreads the hand's extra roll along the forearm twist bones so the sleeve
## and wrist turn with the hand instead of pinching.
func _twist_forearm(sk: Skeleton3D, arm: Dictionary, new_basis: Basis, old_basis: Basis) -> void:
	var twist: Array = arm["twist"]
	if twist.is_empty():
		return
	var e := sk.get_bone_global_pose(arm["fore"]).origin
	var w := sk.get_bone_global_pose(arm["wrist_end"]).origin
	var axis := (w - e).normalized()
	var q := (new_basis.orthonormalized() * old_basis.orthonormalized().inverse()).get_rotation_quaternion()
	var angle := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
	for bone in twist:
		var g := sk.get_bone_global_pose(bone)
		sk.set_bone_global_pose(bone, Transform3D(Basis(axis, angle / twist.size()) * g.basis, g.origin))


static func _aim(sk: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.0001 or to.length() < 0.0001:
		return
	var g := sk.get_bone_global_pose(bone)
	var q := Quaternion(from.normalized(), to.normalized())
	sk.set_bone_global_pose(bone, Transform3D(Basis(q) * g.basis, g.origin))
