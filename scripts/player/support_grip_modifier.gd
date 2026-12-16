extends SkeletonModifier3D
## Runs after the arms animation. Turns the support (left) hand around the
## weapon's barrel line so it cradles the handguard from below, palm up, the
## way classic WW2 shooters hold a rifle. The animator's finger curl is kept;
## the forearm and upper arm are re-bent (two-bone solve, elbow kept on the
## same side) so the arm still meets the wrist.

var weapon_bone := -1
var hand := -1
var upper := -1
var fore := -1
var wrist_end := -1
var twist: Array[int] = []  # forearm twist bones, elbow to wrist
## Barrel direction and "up" in the weapon bone's space.
var axis_forward := Vector3.FORWARD
var axis_up := Vector3.UP
## Height of the handguard's centre line above the weapon bone (metres).
var centre_up := 0.04
## How far the hand is turned around the barrel line (degrees).
var roll_degrees := 70.0
## Extra drop of the hand below the weapon and out to its left (metres), so
## the palm rests on the wood instead of sinking into it.
var hand_drop := Vector2.ZERO


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or hand < 0:
		return
	var wb := sk.get_bone_global_pose(weapon_bone)
	var dir := (wb.basis * axis_forward).normalized()
	var pivot := wb * (axis_up.normalized() * centre_up)
	var h := sk.get_bone_global_pose(hand)
	var turn := Basis(dir, deg_to_rad(roll_degrees))
	var new_hand := Transform3D(turn * h.basis, pivot + turn * (h.origin - pivot))
	var up := (wb.basis * axis_up).normalized()
	var left := up.cross(dir).normalized()
	new_hand.origin += -up * hand_drop.x + left * hand_drop.y
	sk.set_bone_global_pose(hand, new_hand)
	_reach(sk, new_hand.origin)
	_twist_forearm(sk, new_hand.basis, h.basis, dir)


## Bends upper arm and forearm so the wrist lands on `target`.
func _reach(sk: Skeleton3D, target: Vector3) -> void:
	var s := sk.get_bone_global_pose(upper).origin
	var e := sk.get_bone_global_pose(fore).origin
	var w := sk.get_bone_global_pose(wrist_end).origin
	var a := s.distance_to(e)
	var b := e.distance_to(w)
	var to_t := target - s
	var d := clampf(to_t.length(), absf(a - b) + 0.001, a + b - 0.001)
	var t_dir := to_t.normalized()
	var side := (e - s) - t_dir * (e - s).dot(t_dir)
	if side.length() < 0.0001:
		side = (w - s).cross(t_dir).cross(t_dir)
	side = side.normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var elbow := s + t_dir * a * cos_a + side * a * sqrt(1.0 - cos_a * cos_a)
	_aim(sk, upper, e - s, elbow - s)
	var e2 := sk.get_bone_global_pose(fore).origin
	var w2 := sk.get_bone_global_pose(wrist_end).origin
	_aim(sk, fore, w2 - e2, target - e2)


## Spreads the hand's extra roll along the forearm twist bones so the sleeve
## and wrist turn with the hand instead of pinching.
func _twist_forearm(sk: Skeleton3D, new_basis: Basis, old_basis: Basis, _dir: Vector3) -> void:
	if twist.is_empty():
		return
	var e := sk.get_bone_global_pose(fore).origin
	var w := sk.get_bone_global_pose(wrist_end).origin
	var axis := (w - e).normalized()
	# Roll of the hand around the forearm axis caused by the turn.
	var q := (new_basis * old_basis.inverse()).get_rotation_quaternion()
	var angle := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w)
	for i in twist.size():
		var bone := twist[i]
		var g := sk.get_bone_global_pose(bone)
		var step := angle / float(twist.size())
		sk.set_bone_global_pose(bone, Transform3D(Basis(axis, step) * g.basis, g.origin))


func _aim(sk: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.0001 or to.length() < 0.0001:
		return
	var g := sk.get_bone_global_pose(bone)
	var q := Quaternion(from.normalized(), to.normalized())
	sk.set_bone_global_pose(bone, Transform3D(Basis(q) * g.basis, g.origin))
