class_name ClipReload
extends Node3D
## Loads a rifle from the top with a clip of cartridges: the right hand opens
## the bolt, fetches a clip from the pouch, presses the rounds in with the thumb
## and closes the bolt. All in weapon space (see weapon_stats.gd).
##
## The hand follows one HandPath from the grip and back to it. Whatever it holds
## goes where the hand goes, so the two can't come apart. While it works the
## bolt or presses, the hand instead goes where the bolt or the rounds let it.
## view_model.gd steps through the time and passes the hand on.

const ROUND_GAP := 0.0125   # between cartridge centres
const BULLET_LENGTH := 0.024
## How the hand holds the clip: where its fingers point and where the index
## finger's side faces. Like a handshake, thumb on top.
const CLIP_HAND := [Vector3(-0.60, -0.15, -0.75), Vector3(0.25, 1.0, -0.1)]
const THUMB_REACH := 0.024  # how much of the push the thumb does itself
const IN_GUIDE := 0.010     # how high the clip stands in the guide at first

## Poses of the clip on its way, from the breech: [offset (m), turn (degrees)].
const POUCH := [Vector3(0.17, -0.36, 0.20), Vector3(-35.0, -20.0, -30.0)]
const ON_THE_WAY := [Vector3(0.11, -0.10, 0.10), Vector3(-22.0, -14.0, -24.0)]
const ABOVE := [Vector3(0.012, 0.042, 0.014), Vector3(-9.0, -3.0, -6.0)]
## The hand just off something, from where it touched it.
const OFF_HANDLE := Vector3(0.045, -0.020, 0.030)
const OFF_GRIP := Vector3(0.045, 0.005, -0.010)
const BELOW_GRIP := Vector3(0.035, -0.095, -0.050)  # after a shot, to pass below the sights
const OFF_CLIP := Vector3(0.045, 0.040, 0.030)

## When each thing happens, in seconds. The bolt is turned up and drawn back
## between "handle" and "opened", and the other way from "handle2" to "closed".
const BOLT_ACTION := {
	"handle": 0.34, "opened": 0.68, "pouch": 1.10, "picked": 1.18, "way": 1.38, "above": 1.58,
	"guide": 1.74, "press": 1.84, "pressed": 2.10, "lifted": 2.24, "handle2": 2.42, "closed": 2.72, "end": 3.14,
}
## Self-loading rifles shut their own bolt.
const SELF_LOADING := {
	"handle": 0.34, "opened": 0.60, "pouch": 1.00, "picked": 1.08, "way": 1.28, "above": 1.46,
	"guide": 1.62, "press": 1.70, "pressed": 1.98, "lifted": 2.10, "end": 2.56,
}
## And stand open already when empty.
const SELF_LOADING_OPEN := {
	"pouch": 0.50, "picked": 0.58, "way": 0.78, "above": 0.96,
	"guide": 1.12, "press": 1.20, "pressed": 1.48, "lifted": 1.60, "end": 2.06,
}

## Only working the bolt, after a shot.
const BOLT_CYCLE := {"start": 0.14, "handle": 0.44, "opened": 0.72, "handle2": 0.79, "closed": 1.06, "end": 1.42}

var hand := Transform3D.IDENTITY  # where the right hand is now
var fingers := {}                 # and its finger rotations by bone
var bolt_turn := 0.0              # the bolt now, 0 to 1
var bolt_back := 0.0
var length := 0.0                 # of the whole reload in seconds
## [time, what] of everything others react to.
var events: Array = []

var _breech: Vector3
var _height := 0.0          # of the stacked cartridges
var _en_bloc := false       # the clip goes in with the rounds
var _cartridges := Node3D.new()
var _strip: MeshInstance3D
var _held: LedHand
var _pressing: LedHand
var _on_handle: LedHand
var _handle: Callable
var _when: Dictionary
var _path: HandPath


## The skeleton must be showing the clip LedHand.fit() wants. `weapon` is the
## weapon pivot in skeleton space. `handle` gives the bolt handle's place for a
## bolt turned and drawn back by 0 to 1.
func setup(stats: Dictionary, skel: Skeleton3D, arm: Dictionary, weapon: Transform3D, on_handle: LedHand, handle: Callable) -> void:
	var layout: Vector2i = stats["clip_rounds"]
	_breech = stats["breech"]
	_height = ROUND_GAP * layout.y
	_en_bloc = layout.x > 1
	_on_handle = on_handle
	_handle = handle
	_make_clip(layout)
	visible = false

	# The thumb lies on the clip and the fingertips on its right side: index,
	# middle, ring, little, thumb.
	var top := Vector3(0.0, _height + LedHand.FINGER_RADIUS, 0.014)
	var side := ROUND_GAP * layout.x / 2.0 + LedHand.FINGER_RADIUS
	_held = LedHand.fit(skel, arm, weapon, CLIP_HAND, top, 0.0, [
		Vector3(side, _height * 0.66, -0.022), Vector3(side, _height * 0.36, -0.016),
		Vector3(side + 0.006, _height * 0.06, -0.010), Vector3(side + 0.016, -_height * 0.2, 0.0), top])
	# Pressing: the thumb reaches down, the others swing clear of the receiver.
	_pressing = LedHand.fit(skel, arm, weapon, CLIP_HAND, top, 0.0, [
		Vector3(side + 0.022, _height * 0.80, -0.034), Vector3(side + 0.026, _height * 0.50, -0.030),
		Vector3(side + 0.030, _height * 0.20, -0.022), Vector3(side + 0.036, -_height * 0.05, -0.010),
		top + Vector3(0, -THUMB_REACH, 0)])


## Plans a reload that starts and ends with the hand at `grip`.
func start(grip: Transform3D, grip_fingers: Dictionary, bolt_is_open: bool) -> void:
	_when = BOLT_ACTION
	if _en_bloc:
		_when = SELF_LOADING_OPEN if bolt_is_open else SELF_LOADING
	_plan(grip, grip_fingers)
	if _when.has("handle"):
		events.append([_when["opened"] - 0.03, "bolt_open"])
	events.append([_when["guide"] - 0.02, "clip_set"])
	events.append([_when["press"] + 0.08, "round_in"])
	if _when.has("handle2"):
		events.append([_when["closed"] - 0.12, "bolt_close"])
	else:
		events.append([_when["pressed"] + 0.05, "bolt_close"])


## The same for working the bolt after a shot.
func start_cycle(grip: Transform3D, grip_fingers: Dictionary) -> void:
	_when = BOLT_CYCLE
	_plan(grip, grip_fingers)
	events = [[_when["handle"] + 0.10, "bolt_open"], [_when["opened"] - 0.04, "eject"], [_when["closed"] - 0.12, "bolt_close"]]


func _plan(grip: Transform3D, grip_fingers: Dictionary) -> void:
	events = []
	length = _when["end"]
	var open := HandPath.blend(grip_fingers, _pressing.fingers, 0.7)
	_path = HandPath.new()
	_path.add(0.0, grip, grip_fingers, true)
	if _when.has("start"):
		_path.add(_when["start"], grip, grip_fingers, true)
	if _when.has("handle"):
		_path.add(_when["handle"] - 0.11, _off(_at_handle(0.0, 0.0), OFF_HANDLE), open)
		_path.add(_when["handle"], _at_handle(0.0, 0.0), _on_handle.fingers, true)
		_path.add(_when["opened"], _at_handle(1.0, 1.0), _on_handle.fingers, true)
	if _when.has("pouch"):
		if _when.has("handle"):
			_path.add(_when["opened"] + 0.13, _off(_at_handle(1.0, 1.0), OFF_HANDLE), open)
		_path.add(_when["pouch"], _from_breech(POUCH) * _held.hand, open, true)
		_path.add(_when["picked"], _from_breech(POUCH) * _held.hand, _held.fingers, true)
		_path.add(_when["way"], _from_breech(ON_THE_WAY) * _held.hand, _held.fingers)
		_path.add(_when["above"], _from_breech(ABOVE) * _held.hand, _held.fingers)
		_path.add(_when["guide"], _pressed_hand(0.0, 0.0), _held.fingers, true)
		_path.add(_when["press"], _pressed_hand(1.0, 0.0), _pressing.fingers, true)
		_path.add(_when["pressed"], _pressed_hand(1.0, 1.0), _pressing.fingers, true)
		_path.add(_when["lifted"], _off(_pressed_hand(1.0, 1.0), OFF_CLIP), open)
	if _when.has("handle2"):
		_path.add(_when["handle2"], _at_handle(1.0, 1.0), _on_handle.fingers, true)
		_path.add(_when["closed"], _at_handle(0.0, 0.0), _on_handle.fingers, true)
		_path.add(_when["closed"] + 0.12, _off(_at_handle(0.0, 0.0), OFF_HANDLE), open)
	_path.add(length - 0.13, _off(grip, OFF_GRIP if _when.has("pouch") else BELOW_GRIP), HandPath.blend(grip_fingers, open, 0.6))
	_path.add(length, grip, grip_fingers, true)


## True once only the hand still has to go back to the grip.
func is_settling(now: float) -> bool:
	return now > _when["closed" if _when.has("closed") else "pressed"] + 0.06


## Moves everything to `now` seconds into the reload.
func step(now: float) -> void:
	hand = _path.pose_at(now)
	fingers = _path.fingers_at(now)
	bolt_turn = 0.0
	bolt_back = 0.0 if _when.has("handle") else 1.0
	if _when.has("handle") and now >= _when["handle"]:
		bolt_turn = _share(now, "handle", "opened", 0.05, 0.50)
		bolt_back = _share(now, "handle", "opened", 0.36, 0.97)
	if _when.has("handle2") and now >= _when["handle2"]:
		bolt_back = 1.0 - _share(now, "handle2", "closed", 0.03, 0.62)
		bolt_turn = 1.0 - _share(now, "handle2", "closed", 0.52, 0.95)
	if _during(now, "handle", "opened") or _during(now, "handle2", "closed"):
		hand = _at_handle(bolt_turn, bolt_back)
	if _en_bloc and not _when.has("handle"):
		bolt_back = 1.0

	visible = _when.has("pouch") and now >= _when["picked"]
	if not _when.has("pouch"):
		return

	# The cartridges: in the hand, then going down into the magazine.
	var push := _share(now, "press", "pressed", 0.0, 0.9)
	var sunk := push * _depth()
	_strip.visible = true
	_strip.transform = Transform3D.IDENTITY
	if now < _when["guide"]:
		transform = hand * _held.hand.affine_inverse()
	else:
		transform = _guide()
		if now < _when["press"]:
			hand = _pressed_hand(smoothstep(_when["guide"], _when["press"], now), 0.0)
		elif now < _when["pressed"]:
			hand = _pressed_hand(1.0, push)
	_cartridges.position.y = -sunk
	if _en_bloc:
		_strip.position.y = -sunk
		visible = visible and now < _when["pressed"] + 0.05
	elif now > _when["pressed"]:
		# The thumb flicks the empty strip out to the right.
		var t: float = now - _when["pressed"]
		_strip.position = Vector3(0.9 * t, 1.1 * t - 4.9 * t * t, 0.2 * t)
		_strip.rotation = Vector3(9.0, 3.0, -20.0) * t
		_strip.visible = t < 0.6
		_cartridges.visible = bolt_back > 0.5
	if now < _when["pressed"]:
		_cartridges.visible = true


func _during(now: float, from: String, to: String) -> bool:
	return _when.has(from) and now >= _when[from] and now < _when[to]


## How far `now` is between two moments, of which only the part from `start` to
## `end` (0 to 1) counts; eased.
func _share(now: float, from: String, to: String, start_at: float, end_at: float) -> float:
	return smoothstep(lerpf(_when[from], _when[to], start_at), lerpf(_when[from], _when[to], end_at), now)


func _depth() -> float:
	return _height + IN_GUIDE - 0.006


func _guide() -> Transform3D:
	return Transform3D(Basis.IDENTITY, _breech + Vector3(0, IN_GUIDE, 0))


## The hand over the clip in the guide. Its own thumb goes down first (`reach`),
## so the hand rises by that much; then hand and rounds go down together.
func _pressed_hand(reach: float, push: float) -> Transform3D:
	return _off(_guide() * _held.hand, Vector3(0, THUMB_REACH * reach - _depth() * push, 0))


func _at_handle(turn: float, back: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, _handle.call(turn, back)) * _on_handle.hand


static func _off(pose: Transform3D, by: Vector3) -> Transform3D:
	return Transform3D(pose.basis, pose.origin + by)


func _from_breech(at: Array) -> Transform3D:
	return Transform3D(Basis.from_euler((at[1] as Vector3) * (PI / 180.0)), _breech + (at[0] as Vector3))


## Cartridges side by side and stacked upwards from the origin, pointing along
## -Z, with the steel that holds them together.
func _make_clip(layout: Vector2i) -> void:
	add_child(_cartridges)
	var brass := _metal(Color(0.72, 0.53, 0.25))
	var copper := _metal(Color(0.62, 0.36, 0.24))
	var case := _cone(0.0055, 0.006, 0.057)
	var bullet := _cone(0.0008, 0.0041, BULLET_LENGTH)
	for x in layout.x:
		for y in layout.y:
			var at := Vector3((x - (layout.x - 1) / 2.0) * ROUND_GAP, (y + 0.5) * ROUND_GAP, 0.0)
			_add(_cartridges, case, at + Vector3(0, 0, 0.012), brass)
			_add(_cartridges, bullet, at + Vector3(0, 0, -0.0285), copper)
	var steel := BoxMesh.new()
	if _en_bloc:  # a sheet around the back half of the block
		steel.size = Vector3(ROUND_GAP * layout.x + 0.0016, _height * 0.8, 0.030)
		_strip = _add(self, steel, Vector3.ZERO, _metal(Color(0.20, 0.20, 0.21)))
	else:         # a strip gripping the rims
		steel.size = Vector3(0.010, _height + 0.006, 0.0035)
		_strip = _add(self, steel, Vector3.ZERO, _metal(Color(0.25, 0.25, 0.26)))
	# Keep the strip's own position free for moving it.
	var mesh := ArrayMesh.new()
	var arrays := steel.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var shift := Vector3(0, _height / 2.0, 0.0265 if _en_bloc else 0.0400)
	for i in verts.size():
		verts[i] += shift
	arrays[Mesh.ARRAY_VERTEX] = verts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_strip.mesh = mesh


static func _metal(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.9
	m.roughness = 0.35
	return m


static func _cone(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 12
	return c


static func _add(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	if mesh is CylinderMesh:
		mi.rotation.x = -PI / 2.0  # cylinders stand on Y; lay them along the barrel
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
