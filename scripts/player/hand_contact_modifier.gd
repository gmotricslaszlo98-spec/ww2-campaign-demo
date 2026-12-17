extends SkeletonModifier3D
## Runs last, after the animation and the support-grip turn. Keeps both hands
## on the weapon's surface instead of inside it:
##  - if the palm sinks into the weapon, the hand is moved straight out by the
##    depth it went in, and the arm is re-bent to follow;
##  - each finger joint, from the knuckle out, is opened just enough that the
##    finger rests on the surface.
## Penetration is measured on points of the hands' actual skin (sampled from
## the arms mesh) against the weapon's solid volume (weapon_volume.gd).

## How deep skin may sit inside the weapon before it is corrected (metres):
## about one grid cell, so skin resting on the surface counts as contact.
const TOLERANCE := 0.004
const ITERATIONS := 6

var volume: WeaponVolume
var weapon_bone := -1
## The weapon pivot relative to the weapon bone.
var mount := Transform3D.IDENTITY
## One entry per hand: {"hand": bone, "upper": bone, "fore": bone,
## "wrist_end": bone, "palm": [bones], "fingers": [[bones knuckle..tip]]}.
var hands: Array[Dictionary] = []
## bone -> PackedVector3Array of skin points in that bone's space.
var probes := {}
## Deepest penetration seen in the last frame, before and after correction.
var last_before := 0.0
var last_after := 0.0
var debug := false
var report := ""


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or volume == null or weapon_bone < 0:
		return
	var to_weapon := (sk.get_bone_global_pose(weapon_bone) * mount).affine_inverse()
	last_before = 0.0
	for h in hands:
		last_before = maxf(last_before, _deepest(sk, to_weapon, _all_bones(h))[0])
		_fix_palm(sk, to_weapon, h)
		for _pass in 2:
			for chain in h["fingers"]:
				_fix_finger(sk, to_weapon, chain)
	last_after = 0.0
	for h in hands:
		last_after = maxf(last_after, _deepest(sk, to_weapon, _all_bones(h))[0])
	if debug:
		report = ""
		for h in hands:
			for b in _all_bones(h):
				var r := _deepest(sk, to_weapon, [b])
				if r[0] > TOLERANCE:
					report += "%s:%.0f " % [sk.get_bone_name(b), r[0] * 1000]


func _fix_palm(sk: Skeleton3D, to_weapon: Transform3D, h: Dictionary) -> void:
	var hand: int = h["hand"]
	var from_weapon := to_weapon.affine_inverse()
	for _i in ITERATIONS:
		# Sum the push needed at every palm point inside the weapon, so a hand
		# wrapped around a grip is centred on it rather than shoved through
		# the far side.
		var push := Vector3.ZERO
		var worst := 0.0
		for b in h["palm"]:
			if not probes.has(b):
				continue
			var t := to_weapon * sk.get_bone_global_pose(b)
			for local in probes[b]:
				var p: Vector3 = t * local
				var d := volume.depth_at(p)
				if d > TOLERANCE:
					push += volume.outward(p) * d
					worst = maxf(worst, d)
		if worst <= TOLERANCE or push.length() < 0.0001:
			return
		var step := from_weapon.basis * (push.normalized() * worst * 0.5)
		var g := sk.get_bone_global_pose(hand)
		g.origin += step
		sk.set_bone_global_pose(hand, g)
		_reach(sk, h, g.origin)
		sk.set_bone_global_pose(hand, g)


func _fix_finger(sk: Skeleton3D, to_weapon: Transform3D, chain: Array) -> void:
	for k in chain.size():
		var joint: int = chain[k]
		for _i in ITERATIONS:
			var r := _deepest(sk, to_weapon, chain.slice(k))
			var d: float = r[0]
			if d <= TOLERANCE:
				break
			var p: Vector3 = to_weapon.affine_inverse() * (r[1] as Vector3)
			var out: Vector3 = (to_weapon.basis.inverse() * (r[2] as Vector3)).normalized()
			var g := sk.get_bone_global_pose(joint)
			var lever := p - g.origin
			var axis := lever.cross(out)
			if axis.length() < 0.000001 or lever.length() < 0.002:
				break
			var angle := atan2(d - TOLERANCE * 0.5, lever.length())
			g.basis = Basis(axis.normalized(), angle) * g.basis
			sk.set_bone_global_pose(joint, g)


## [depth, point in weapon space, outward direction in weapon space] of the
## deepest skin point on these bones.
func _deepest(sk: Skeleton3D, to_weapon: Transform3D, bones: Array) -> Array:
	var best := [0.0, Vector3.ZERO, Vector3.ZERO]
	for b in bones:
		if not probes.has(b):
			continue
		var t := to_weapon * sk.get_bone_global_pose(b)
		for local in probes[b]:
			var p: Vector3 = t * local
			var d := volume.depth_at(p)
			if d > best[0]:
				best = [d, p, Vector3.ZERO]
	if best[0] > 0.0:
		best[2] = volume.outward(best[1])
	return best


func _all_bones(h: Dictionary) -> Array:
	var out: Array = (h["palm"] as Array).duplicate()
	for chain in h["fingers"]:
		out.append_array(chain)
	return out


## Bends upper arm and forearm so the wrist lands on `target`.
func _reach(sk: Skeleton3D, h: Dictionary, target: Vector3) -> void:
	var upper: int = h["upper"]
	var fore: int = h["fore"]
	var s := sk.get_bone_global_pose(upper).origin
	var e := sk.get_bone_global_pose(fore).origin
	var w := sk.get_bone_global_pose(h["wrist_end"]).origin
	var a := s.distance_to(e)
	var b := e.distance_to(w)
	var to_t := target - s
	var dist := clampf(to_t.length(), absf(a - b) + 0.001, a + b - 0.001)
	var t_dir := to_t.normalized()
	var side := (e - s) - t_dir * (e - s).dot(t_dir)
	if side.length() < 0.0001:
		return
	side = side.normalized()
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var elbow := s + t_dir * a * cos_a + side * a * sqrt(1.0 - cos_a * cos_a)
	_aim(sk, upper, e - s, elbow - s)
	var e2 := sk.get_bone_global_pose(fore).origin
	var w2 := sk.get_bone_global_pose(h["wrist_end"]).origin
	_aim(sk, fore, w2 - e2, target - e2)


func _aim(sk: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 0.0001 or to.length() < 0.0001:
		return
	var g := sk.get_bone_global_pose(bone)
	g.basis = Basis(Quaternion(from.normalized(), to.normalized())) * g.basis
	sk.set_bone_global_pose(bone, g)
