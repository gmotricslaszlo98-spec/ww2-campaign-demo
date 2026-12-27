extends SkeletonModifier3D
## Runs last, after the animation and weapon_hold_modifier.gd. Keeps both hands
## on the weapon's surface instead of inside it:
##  - if the supporting palm sinks into the fore-end, it is lowered until it
##    rests against it, and the arm is re-bent to follow;
##  - each finger joint, from the knuckle out, is opened just enough that the
##    finger rests on the surface.
## Penetration is measured on points of the hands' actual skin (sampled from
## the arms mesh) against the weapon's solid volume (weapon_volume.gd).

## How deep skin may sit inside the weapon before it is corrected (metres):
## about one grid cell, so skin resting on the surface counts as contact.
const TOLERANCE := 0.004
const ITERATIONS := 6
const MAX_DROP := 0.025

const WeaponHold := preload("res://scripts/player/weapon_hold_modifier.gd")

var weapon_hold: WeaponHold
var volume: WeaponVolume
var weapon_bone := -1
## The weapon pivot relative to the weapon bone.
var mount := Transform3D.IDENTITY
## One entry per hand: {"hand": bone, "upper": bone, "fore": bone,
## "wrist_end": bone, "palm": [bones], "fingers": [[bones knuckle..tip]]}.
var hands: Array[Dictionary] = []
## bone -> PackedVector3Array of skin points in that bone's space.
var probes := {}
## Deepest penetration in the last frame, before and after correction
## (measured only with debug on).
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
		# A hand that a clip has taken off the weapon (bolt, reload) moves freely.
		var hold: float = weapon_hold.right_hold if h["side"] == "R" else weapon_hold.left_hold
		h["hold"] = hold
		if hold <= 0.0:
			continue
		if debug:
			last_before = maxf(last_before, _deepest(sk, to_weapon, _all_bones(h))[0])
		if _reuse(sk, to_weapon, h, hold):
			continue
		_fix_palm(sk, to_weapon, h)
		for _pass in 2:
			for chain in h["fingers"]:
				_fix_finger(sk, to_weapon, chain, hold)
		_remember(sk, to_weapon, h)
	if debug:
		last_after = 0.0
		for h in hands:
			if h["hold"] >= 1.0:
				last_after = maxf(last_after, _deepest(sk, to_weapon, _all_bones(h))[0])
		report = ""
		for h in hands:
			for b in _all_bones(h):
				var r := _deepest(sk, to_weapon, [b])
				if r[0] > TOLERANCE:
					report += "%s:%.0f " % [sk.get_bone_name(b), r[0] * 1000]


## While a hand simply holds the weapon its pose on it doesn't change, so the
## last result is put back instead of being worked out again every frame.
func _reuse(sk: Skeleton3D, to_weapon: Transform3D, h: Dictionary, hold: float) -> bool:
	var pose := to_weapon * sk.get_bone_global_pose(h["hand"])
	var tip := to_weapon * sk.get_bone_global_pose(h["fingers"][0][-1]).origin
	var same: bool = h.has("result") and absf(hold - h["for_hold"]) < 0.002 \
			and pose.origin.distance_to(h["for_pose"].origin) < 0.0005 \
			and pose.basis.x.distance_to(h["for_pose"].basis.x) < 0.004 \
			and pose.basis.y.distance_to(h["for_pose"].basis.y) < 0.004 \
			and tip.distance_to(h["for_tip"]) < 0.0008
	if not same:
		h["for_hold"] = hold
		h["for_pose"] = pose
		h["for_tip"] = tip
		return false
	var from_weapon := to_weapon.affine_inverse()
	var result: Dictionary = h["result"]
	for bone in result:  # hand first, then each finger from the knuckle out
		sk.set_bone_global_pose(bone, from_weapon * result[bone])
	if h["side"] == "L":
		var hand := sk.get_bone_global_pose(h["hand"])
		WeaponHold.reach(sk, h, hand.origin)
		sk.set_bone_global_pose(h["hand"], hand)
	return true


func _remember(sk: Skeleton3D, to_weapon: Transform3D, h: Dictionary) -> void:
	var result := {h["hand"]: to_weapon * sk.get_bone_global_pose(h["hand"])}
	for chain in h["fingers"]:
		for bone in chain:
			result[bone] = to_weapon * sk.get_bone_global_pose(bone)
	h["result"] = result


## Lowers the supporting palm until it rests against the underside. (The right
## palm wraps the grip and is left where the hold puts it.)
func _fix_palm(sk: Skeleton3D, to_weapon: Transform3D, h: Dictionary) -> void:
	if h["side"] != "L":
		return
	var hand: int = h["hand"]
	var down := (to_weapon.affine_inverse().basis * Vector3.DOWN).normalized()
	var start := sk.get_bone_global_pose(hand).origin
	for _i in ITERATIONS:
		var worst: float = _deepest(sk, to_weapon, h["palm"])[0]
		var g := sk.get_bone_global_pose(hand)
		var moved := g.origin.distance_to(start)
		if worst <= TOLERANCE or moved >= MAX_DROP:
			return
		g.origin += down * minf(worst * 0.7, MAX_DROP - moved) * float(h["hold"])
		sk.set_bone_global_pose(hand, g)
		WeaponHold.reach(sk, h, g.origin)
		sk.set_bone_global_pose(hand, g)


func _fix_finger(sk: Skeleton3D, to_weapon: Transform3D, chain: Array, hold: float) -> void:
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
			var angle := atan2(d - TOLERANCE * 0.5, lever.length()) * hold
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
