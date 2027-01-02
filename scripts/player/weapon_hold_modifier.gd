extends SkeletonModifier3D
## Runs after the arms clip and puts both hands where each weapon is really
## held. The clips were made for another rifle, whose trigger ours is mounted
## on (see view_model.gd), so:
##  - the right hand keeps the animator's grip, turned around the trigger to
##    suit a straight stock or a pistol grip;
##  - the left hand, a fist around a vertical grip in the clips, is laid palm
##    up under the fore-end with the fingers wrapping up the far side;
##  - while reloading, either hand is led along its own path instead
##    (clip_reload.gd, magazine_reload.gd), with the elbow where it lets the
##    wrist stay straightest;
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
## 1 while that hand holds the weapon, 0 when it has been moved away.
var left_hold := 1.0
var right_hold := 1.0
## Set by the view model while it leads a hand: where the hand goes (weapon
## space), its fingers' rotations by bone, and how much that counts over holding
## the weapon or the clip being played.
var left_led := Transform3D.IDENTITY
var left_led_weight := 0.0
var left_fingers := {}
var right_led := Transform3D.IDENTITY
var right_led_weight := 0.0
## The same for elbow and shoulder, which take longer to get there.
var left_arm_weight := 0.0
var right_arm_weight := 0.0
## 1 while that hand works a cocking handle, which needs the arm lower.
var left_cocking := 0.0
var right_cocking := 0.0
var right_fingers := {}
## The right hand keeps its grip whatever the clip does with it: the bones of
## that arm to hold still (bone -> weapon space, shoulder first) and its fingers.
var right_kept := {}
var right_kept_fingers := {}

## Where the elbows point while led, if the wrist doesn't ask for more: down and
## out, clear of the view (mirrored for the left).
const LED_ELBOW := Vector3(0.8, -1.0, 0.2)
## How far the shoulders move while aiming, in weapon space (metres).
const AIM_SHOULDER_LEFT := Vector3(-0.08, -0.24, 0.0)
const AIM_SHOULDER_RIGHT := Vector3(0.10, -0.32, 0.04)
## And while that hand is led.
const LED_SHOULDER_LEFT := Vector3(-0.03, -0.13, 0.04)
const COCKING_SHOULDER := Vector3(0.02, -0.22, 0.02)  # on top of that
const LED_SHOULDER_RIGHT := Vector3(0.10, -0.13, 0.08)
const LED_AIM_DROP := Vector3(0.0, -0.19, 0.0)  # lower still while aiming
## Palm skin to the middle of the hand (metres).
const PALM_THICKNESS := 0.024


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weapon_bone < 0:
		return
	var weapon := sk.get_bone_global_pose(weapon_bone) * mount
	for bone in right_kept:
		sk.set_bone_global_pose(bone, weapon * right_kept[bone])
	for bone in right_kept_fingers:
		sk.set_bone_pose_rotation(bone, right_kept_fingers[bone])
	var grip := _holding(sk, weapon, right, 0.015, 0.06)
	_place(sk, weapon, right, _right_target(sk, weapon, grip), AIM_SHOULDER_RIGHT * aim * (1.0 - right_arm_weight) \
			+ (LED_SHOULDER_RIGHT + LED_AIM_DROP * aim) * right_arm_weight \
			+ COCKING_SHOULDER * right_cocking, right_arm_weight)
	_bend_fingers(sk, right_fingers, right_led_weight)
	right_hold = grip * (1.0 - right_led_weight)
	_place(sk, weapon, left, weapon * left_held().interpolate_with(left_led, left_led_weight), \
			AIM_SHOULDER_LEFT * aim + LED_SHOULDER_LEFT * left_arm_weight + COCKING_SHOULDER * left_cocking, left_arm_weight)
	_bend_fingers(sk, left_fingers, left_led_weight)
	left_hold = 1.0 - left_led_weight


func _bend_fingers(sk: Skeleton3D, fingers: Dictionary, weight: float) -> void:
	if weight > 0.0:
		for bone in fingers:
			sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(fingers[bone], weight))


func _holding(sk: Skeleton3D, weapon: Transform3D, arm: Dictionary, near: float, far: float) -> float:
	var at := weapon.affine_inverse() * sk.get_bone_global_pose(arm["hand"]).origin
	return 1.0 - smoothstep(near, far, at.distance_to(arm["rest"]))


func _right_target(sk: Skeleton3D, weapon: Transform3D, grip: float) -> Transform3D:
	var h := weapon.affine_inverse() * sk.get_bone_global_pose(right["hand"])
	return weapon * h.interpolate_with(right_held(h), grip).interpolate_with(right_led, right_led_weight)


## The right hand holding our weapon, in weapon space. `h` is how the clip has it.
func right_held(h: Transform3D) -> Transform3D:
	var trigger: Vector3 = hold_stats["trigger"]
	var turn := Basis(Vector3.RIGHT, deg_to_rad(hold_stats["right_pitch"]))
	return Transform3D(turn * h.basis, trigger + turn * (h.origin - trigger) + (hold_stats["right_shift"] as Vector3))


## The left hand under the fore-end, in weapon space: palm up, fingers across
## to the right and forward.
func left_held() -> Transform3D:
	# The hand's own axes: wrist to knuckles, little finger to index, palm.
	var knuckles: Array = left["knuckles"]  # index .. little, in hand space
	var middle: Vector3 = (knuckles[1] + knuckles[2]) / 2.0
	var own := LedHand.frame(middle, knuckles[0] - knuckles[3])
	var across := deg_to_rad(hold_stats["support_yaw"])
	var fingers := Vector3(cos(across), 0.0, -sin(across))
	var toward_index := Vector3(-sin(across), 0.0, -cos(across))
	var tilt := Basis(Vector3.FORWARD, deg_to_rad(hold_stats["support_roll"]))
	var basis := LedHand.frame(tilt * fingers, tilt * toward_index) * own.inverse()
	var palm := (hold_stats["support"] as Vector3) + tilt * Vector3(0, -PALM_THICKNESS, 0)
	return Transform3D(basis, palm - basis * (middle * 0.72))


func _place(sk: Skeleton3D, weapon: Transform3D, arm: Dictionary, target: Transform3D, shoulder: Vector3, led: float) -> void:
	var before := sk.get_bone_global_pose(arm["hand"])
	if shoulder != Vector3.ZERO:
		var g := sk.get_bone_global_pose(arm["upper"])
		g.origin += weapon.basis.orthonormalized() * shoulder
		sk.set_bone_global_pose(arm["upper"], g)
	sk.set_bone_global_pose(arm["hand"], target)
	var elbow := Vector3.ZERO
	if led > 0.0:
		# Out of reach, below the view: the shoulder goes along.
		var g := sk.get_bone_global_pose(arm["upper"])
		var fore := sk.get_bone_global_pose(arm["fore"]).origin
		var most := (g.origin.distance_to(fore) + fore.distance_to(sk.get_bone_global_pose(arm["wrist_end"]).origin)) * 0.97
		var far := target.origin - g.origin
		if far.length() > most:
			g.origin += far * (1.0 - most / far.length()) * led
			sk.set_bone_global_pose(arm["upper"], g)
		elbow = _easy_elbow(sk, weapon, arm, target) * led
	reach(sk, arm, target.origin, elbow)
	_twist_forearm(sk, arm, target.basis, before.basis)


## The direction (skeleton space) to draw the elbow in so the wrist bends least,
## without lifting the elbow into view.
func _easy_elbow(sk: Skeleton3D, weapon: Transform3D, arm: Dictionary, target: Transform3D) -> Vector3:
	var like := LED_ELBOW.normalized()
	if arm == left:
		like.x = -like.x
	like = weapon.basis.orthonormalized() * like
	var s := sk.get_bone_global_pose(arm["upper"]).origin
	var a := s.distance_to(sk.get_bone_global_pose(arm["fore"]).origin)
	var b := sk.get_bone_global_pose(arm["fore"]).origin.distance_to(sk.get_bone_global_pose(arm["wrist_end"]).origin)
	var to_t := target.origin - s
	var d := clampf(to_t.length(), absf(a - b) + 0.001, a + b - 0.001)
	var t_dir := to_t.normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var out := sqrt(maxf(a * a - along * along, 0.0))
	var start := (like - t_dir * like.dot(t_dir)).normalized()
	var knuckles: Array = arm["knuckles"]
	var hand_dir: Vector3 = (target.basis * ((knuckles[1] + knuckles[2]) / 2.0)).normalized()
	# A weighted mean of the directions around, so the elbow never jumps.
	var sum := Vector3.ZERO
	for i in range(-8, 9):
		var angle := i * deg_to_rad(12.0)
		var side := start.rotated(t_dir, angle)
		var bend := (t_dir * (d - along) - side * out).angle_to(hand_dir)
		sum += side * exp(-4.0 * bend * bend - 0.6 * angle * angle)
	return sum.normalized()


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
