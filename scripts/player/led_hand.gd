class_name LedHand
extends RefCounted
## A hand fitted to something it holds: where the hand is, seen from that
## thing, and how its fingers are bent so the tips rest on it.

const FINGER_RADIUS := 0.008
## The fire clip's time whose open hand the fits start from: just off the bolt.
const CLIP_TIME := 0.82

var hand := Transform3D.IDENTITY
var fingers := {}  # bone -> rotation


## The skeleton must be showing an open hand, for the right one the fire clip at
## CLIP_TIME; `weapon` is the
## weapon pivot in skeleton space. The hand is turned so that its fingers point
## along `facing`[0] and the index finger's side faces `facing`[1] (weapon
## space), and moved so that `grip`, a point on the held thing, is at its thumb tip
## (`between` = 0) or toward its index finger's tip (1). Then the fingertips go
## to `tips` (index, middle, ring, little, thumb; relative to the thing).
static func fit(skel: Skeleton3D, arm: Dictionary, weapon: Transform3D, facing: Array, grip: Vector3,
		between: float, tips: Array) -> LedHand:
	var chains: Array = arm["fingers"].duplicate(true)
	chains[4].push_front(arm["palm"][-1])  # the thumb also moves at its base
	var ends: Array = arm["ends"]
	var before := {}
	for bone in skel.get_bone_count():
		before[bone] = skel.get_bone_pose(bone)

	var to_weapon := weapon.affine_inverse()
	var h := to_weapon * skel.get_bone_global_pose(arm["hand"])
	var thumb := to_weapon * skel.get_bone_global_pose(ends[4]).origin
	var index := to_weapon * skel.get_bone_global_pose(ends[0]).origin
	var pivot := thumb.lerp(index, between)
	var knuckles: Array = arm["knuckles"]  # index .. little, in hand space
	var own := frame((knuckles[1] + knuckles[2]) / 2.0, knuckles[0] - knuckles[3])
	var basis := frame(facing[0], facing[1]) * own.inverse() * h.basis.orthonormalized().inverse()
	h = Transform3D(basis * h.basis, pivot + basis * (h.origin - pivot))
	var thing := Transform3D(Basis.IDENTITY, pivot - grip)
	skel.set_bone_global_pose(arm["hand"], weapon * h)
	for f in chains.size():
		_reach(skel, chains[f], ends[f], weapon * thing * (tips[f] as Vector3))

	var out := LedHand.new()
	out.hand = thing.affine_inverse() * h
	for chain in chains:
		for bone in chain:
			out.fingers[bone] = skel.get_bone_pose_rotation(bone)
	for bone in before:
		skel.set_bone_pose(bone, before[bone])
	return out


## Right-handed frame with X along `along` and Z near `index_side`.
static func frame(along: Vector3, index_side: Vector3) -> Basis:
	var x := along.normalized()
	var y := index_side.cross(x).normalized()
	return Basis(x, y, x.cross(y))


## Bends a finger until its tip is at `target` (skeleton space).
static func _reach(skel: Skeleton3D, chain: Array, end: int, target: Vector3) -> void:
	for _i in 14:
		for k in range(chain.size() - 1, -1, -1):
			var g := skel.get_bone_global_pose(chain[k])
			var tip := skel.get_bone_global_pose(end).origin - g.origin
			var want := target - g.origin
			var axis := tip.cross(want)
			if axis.length() < 0.0000001:
				continue
			# Small steps share the bend between the joints.
			var angle := minf(tip.angle_to(want) * 0.5, 0.12)
			g.basis = Basis(axis.normalized(), angle) * g.basis
			skel.set_bone_global_pose(chain[k], g)
