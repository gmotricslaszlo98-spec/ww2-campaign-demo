class_name HandPath
extends RefCounted
## A hand's way through a reload: poses it passes at set times, joined by one
## smooth curve, so it sweeps through the poses in between and only comes to rest
## where it is told to.

var _times := PackedFloat32Array()
var _points: Array[Vector3] = []
var _turns: Array[Vector4] = []    # quaternions, neighbours on the same side
var _fingers: Array[Dictionary] = []  # bone -> rotation
var _rests: Array[bool] = []


## Passes `pose` at `time`, or stops there if `rest`.
func add(time: float, pose: Transform3D, fingers: Dictionary, rest := false) -> void:
	var q := pose.basis.get_rotation_quaternion()
	var turn := Vector4(q.x, q.y, q.z, q.w)
	if not _turns.is_empty() and turn.dot(_turns[-1]) < 0.0:
		turn = -turn
	_times.append(time)
	_points.append(pose.origin)
	_turns.append(turn)
	_fingers.append(fingers)
	_rests.append(rest)


func pose_at(time: float) -> Transform3D:
	var i := _segment(time)
	var span := _times[i + 1] - _times[i]
	var x := clampf((time - _times[i]) / span, 0.0, 1.0)
	var point: Vector3 = _curve(_points, i, x, span)
	var turn: Vector4 = _curve(_turns, i, x, span).normalized()
	return Transform3D(Basis(Quaternion(turn.x, turn.y, turn.z, turn.w)), point)


func fingers_at(time: float) -> Dictionary:
	var i := _segment(time)
	var share := smoothstep(_times[i], _times[i + 1], time)
	return blend(_fingers[i], _fingers[i + 1], share)


static func blend(from: Dictionary, to: Dictionary, share: float) -> Dictionary:
	var out := {}
	for bone in from:
		out[bone] = (from[bone] as Quaternion).slerp(to[bone], share)
	return out


func _segment(time: float) -> int:
	var i := 0
	while i < _times.size() - 2 and time >= _times[i + 1]:
		i += 1
	return i


## Cubic curve through the values, with the speed at each from its neighbours.
func _curve(values: Array, i: int, x: float, span: float) -> Variant:
	var x2 := x * x
	var x3 := x2 * x
	return values[i] * (2.0 * x3 - 3.0 * x2 + 1.0) + values[i + 1] * (3.0 * x2 - 2.0 * x3) \
			+ _speed(values, i) * ((x3 - 2.0 * x2 + x) * span) + _speed(values, i + 1) * ((x3 - x2) * span)


func _speed(values: Array, i: int) -> Variant:
	if _rests[i] or i == 0 or i == values.size() - 1:
		return values[i] * 0.0
	var before := _times[i] - _times[i - 1]
	var after := _times[i + 1] - _times[i]
	# The nearer neighbour counts more, so the curve doesn't overshoot.
	return ((values[i] - values[i - 1]) * (after / before) + (values[i + 1] - values[i]) * (before / after)) / (before + after)
