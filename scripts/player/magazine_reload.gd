class_name MagazineReload
extends RefCounted
## Changes a box magazine: the left hand leaves the fore-end, draws the magazine
## straight down, drops out of view with it and comes back up with a full one.
## All in weapon space (see weapon_stats.gd). The gun's own movement comes from
## the arms rig's reload clip, so times are seconds in that clip.

## The magazine on its way, from where it sits: [time, offset (m), turn (degrees),
## whether it stops there]. It turns around its top end.
const WAY := [
	[0.62, Vector3.ZERO, Vector3.ZERO, true],
	[0.80, Vector3(0.0, -0.075, 0.004), Vector3.ZERO, false],
	[0.96, Vector3(-0.030, -0.160, 0.030), Vector3(-8.0, 6.0, -12.0), false],
	[1.28, Vector3(-0.120, -0.590, 0.240), Vector3(-25.0, 15.0, -30.0), true],
	[1.40, Vector3(-0.120, -0.590, 0.240), Vector3(-25.0, 15.0, -30.0), true],
	[1.84, Vector3(-0.045, -0.205, 0.050), Vector3(-14.0, 8.0, -16.0), false],
	[2.14, Vector3(-0.003, -0.118, 0.006), Vector3(-4.0, 1.0, -3.0), false],
	[2.34, Vector3(0.0, -0.072, 0.0), Vector3.ZERO, false],
	[2.56, Vector3.ZERO, Vector3.ZERO, true],
]
const ON_MAGAZINE := 0.46   # when the hand has closed on it
const OFF_MAGAZINE := 2.66  # and when it lets go again
const BACK := 3.28          # holding the fore-end again
## The hand between fore-end and magazine, passing below the gun.
const BELOW_FORE_END := Vector3(-0.020, -0.050, 0.020)
const BESIDE_MAGAZINE := Vector3(-0.045, -0.012, -0.015)
## An empty gun whose bolt went forward must be cocked: the same hand then draws
## the handle back. The gun waits PULL_TIME for it.
const PULL_TIME := 0.74
const ON_HANDLE := 3.04
const PULL := [3.08, 3.27]   # the handle moves between these
const OFF_HANDLE := 3.31
const BESIDE_HANDLE := Vector3(-0.045, -0.015, 0.0)
## With the handle on the right, the left hand goes back to the fore-end first
## and the gun down, where its right side shows. Then the right hand leaves the
## grip and does the same, this much later.
const RIGHT_LATER := 0.32
const RIGHT_LEAVES := 3.04
const RIGHT_BACK := 4.06
const BESIDE_GRIP := Vector3(0.045, 0.010, -0.010)

var hand := Transform3D.IDENTITY      # where the left hand is now
var fingers := {}                     # and its finger rotations by bone
var magazine := Transform3D.IDENTITY  # where the magazine is, from its seat
var pulled := 0.0                     # how far the handle is drawn back, 0 to 1
var cocking := 0.0                    # how far that is under way, 0 to 1
var right_hand := Transform3D.IDENTITY  # the right hand, if that one cocks
var right_fingers := {}
var later := 0.0                      # than the times above, for the handle
var waits_from := OFF_MAGAZINE        # when the gun starts waiting for it
var back := BACK                      # when the hand is back on the fore-end

var _path := HandPath.new()
var _grip: Transform3D
var _on_handle: LedHand
var _handle := Vector3.ZERO
var _travel := Vector3.ZERO
var _right_path: HandPath


## `held` and `held_fingers` are the hand on the fore-end, `grip` and
## `grip_fingers` on the seated magazine, whose top end is at `top`. With
## `on_handle`, a hand fitted to the cocking handle, that is drawn from `handle`
## back by `travel` metres: by the left hand, or by the right one if its grip on
## the gun is given as `right` ([hand, fingers, open fingers]).
func _init(held: Transform3D, held_fingers: Dictionary, grip: Transform3D, grip_fingers: Dictionary,
		open_fingers: Dictionary, top: Vector3, on_handle: LedHand = null,
		handle := Vector3.ZERO, travel := 0.0, right := []) -> void:
	_grip = grip
	_path.add(0.0, held, held_fingers, true)
	_path.add(0.15, _between(held, grip, 0.3, BELOW_FORE_END), open_fingers)
	_path.add(0.33, _between(grip, held, 0.2, BESIDE_MAGAZINE), open_fingers)
	_path.add(ON_MAGAZINE, grip, grip_fingers, true)
	for at in WAY:
		var turn := Basis.from_euler((at[2] as Vector3) * (PI / 180.0))
		_path.add(at[0], Transform3D(turn, top - turn * top + (at[1] as Vector3)) * grip, grip_fingers, at[3])
	_path.add(OFF_MAGAZINE, grip, grip_fingers, true)
	_path.add(OFF_MAGAZINE + 0.16, _between(grip, held, 0.2, BESIDE_MAGAZINE), open_fingers)
	if on_handle:
		_on_handle = on_handle
		_handle = handle
		_travel = Vector3(0, 0, travel)
	if on_handle and not right.is_empty():
		later = RIGHT_LATER
		waits_from = BACK
		_right_path = HandPath.new()
		_right_path.add(RIGHT_LEAVES, right[0], right[1], true)
		_right_path.add(RIGHT_LEAVES + 0.11, _off(right[0], BESIDE_GRIP), right[2])
		_right_path.add(ON_HANDLE + later, _at_handle(0.0), on_handle.fingers, true)
		_right_path.add(OFF_HANDLE + later, _at_handle(1.0), on_handle.fingers, true)
		_right_path.add(OFF_HANDLE + later + 0.13, _off(_at_handle(1.0), BESIDE_HANDLE * Vector3(-1, 1, 1)), right[2])
		_right_path.add(RIGHT_BACK - 0.14, _off(right[0], BESIDE_GRIP), right[2])
		_right_path.add(RIGHT_BACK, right[0], right[1], true)
	elif on_handle:
		back += PULL_TIME
		_path.add(ON_HANDLE - 0.11, _off(_at_handle(0.0), BESIDE_HANDLE), open_fingers)
		_path.add(ON_HANDLE, _at_handle(0.0), on_handle.fingers, true)
		_path.add(OFF_HANDLE, _at_handle(1.0), on_handle.fingers, true)
		_path.add(OFF_HANDLE + 0.12, _off(_at_handle(1.0), BESIDE_HANDLE), open_fingers)
	_path.add(back - 0.20, _between(held, grip, 0.3, BELOW_FORE_END), open_fingers)
	_path.add(back, held, held_fingers, true)


func step(now: float) -> void:
	hand = _path.pose_at(now)
	fingers = _path.fingers_at(now)
	var carried: bool = now > WAY[0][0] and now < WAY[-1][0]
	if _on_handle:
		var done := RIGHT_BACK if _right_path else back
		cocking = smoothstep(OFF_MAGAZINE - 0.1 + later, ON_HANDLE + later, now) * (1.0 - smoothstep(OFF_HANDLE + later, done - 0.1, now))
		pulled = smoothstep(PULL[0], PULL[1], now - later)
		var on_it := now >= ON_HANDLE + later and now < OFF_HANDLE + later
		if _right_path:
			right_hand = _at_handle(pulled) if on_it else _right_path.pose_at(now)
			right_fingers = _right_path.fingers_at(now)
		elif on_it:
			hand = _at_handle(pulled)
	magazine = hand * _grip.affine_inverse() if carried else Transform3D.IDENTITY


func cocks_right() -> bool:
	return _right_path != null


func _at_handle(share: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, _handle + _travel * share) * _on_handle.hand


static func _off(pose: Transform3D, by: Vector3) -> Transform3D:
	return Transform3D(pose.basis, pose.origin + by)


## `by` away from `pose`, turned some of the way to `other`.
static func _between(pose: Transform3D, other: Transform3D, share: float, by: Vector3) -> Transform3D:
	return Transform3D(pose.basis.orthonormalized().slerp(other.basis.orthonormalized(), share), pose.origin + by)
