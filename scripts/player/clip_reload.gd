class_name ClipReload
extends Node3D
## Loads a rifle from the top with a clip of cartridges. The clip is what gets
## animated, in weapon space (see weapon_stats.gd); the right hand is placed
## from it, holding it between the thumb on top and the fingers on its right
## side, so the two can't come apart. The thumb then presses the rounds down.
##
## view_model.gd steps through the phases and passes the hand on.

const ROUND_GAP := 0.0125   # between cartridge centres
## Turns that hand (degrees) so it reaches down from the right.
const HAND_TURN := Vector3(-32.0, 24.0, -10.0)
const THUMB_REACH := 0.024  # how much of the push the thumb does itself

## Where the clip is on its way, from the breech: [offset (m), turn (degrees)].
const POUCH := [Vector3(0.20, -0.42, 0.16), Vector3(-30.0, -10.0, 40.0)]
const ABOVE := [Vector3(0.015, 0.075, 0.015), Vector3(-10.0, -4.0, 8.0)]
const IN_GUIDE := 0.010     # how high the clip stands in the guide at first

var _breech: Vector3
var _height := 0.0          # of the stacked cartridges
var _en_bloc := false       # the clip goes in with the rounds
var _cartridges := Node3D.new()
var _strip: MeshInstance3D
var _held: LedHand
var _pressing: LedHand


## The skeleton must be showing the clip LedHand.fit() wants. `weapon` is the
## weapon pivot in skeleton space.
func setup(stats: Dictionary, skel: Skeleton3D, hand: Dictionary, weapon: Transform3D) -> void:
	var layout: Vector2i = stats["clip_rounds"]
	_breech = stats["breech"]
	_height = ROUND_GAP * layout.y
	_en_bloc = layout.x > 1
	_make_clip(layout)
	visible = false

	# Lay the clip under the thumb of the turned hand, then put the fingertips
	# on it: index, middle, ring, little, thumb.
	var top := Vector3(0.0, _height + LedHand.FINGER_RADIUS, 0.018)
	var side := ROUND_GAP * layout.x / 2.0 + LedHand.FINGER_RADIUS
	_held = LedHand.fit(skel, hand, weapon, HAND_TURN, top, 0.0, [
		Vector3(side, _height * 0.62, -0.026), Vector3(side, _height * 0.42, -0.006),
		Vector3(side + 0.004, _height * 0.26, 0.012), Vector3(side + 0.014, _height * 0.16, 0.030), top])
	# Pressing: the thumb reaches down, the others swing clear of the receiver.
	_pressing = LedHand.fit(skel, hand, weapon, HAND_TURN, top, 0.0, [
		Vector3(side + 0.030, _height * 0.95, -0.040), Vector3(side + 0.034, _height * 0.85, -0.022),
		Vector3(side + 0.036, _height * 0.80, -0.002), Vector3(side + 0.038, _height * 0.80, 0.018),
		top + Vector3(0, -THUMB_REACH, 0)])


## Shows `share` (0 to 1) of a phase; see CLIP_RELOAD_PHASES in view_model.gd.
## Returns the hand in weapon space, its finger rotations by bone, and how
## much the hand follows the clip (0 to 1).
func pose(phase: String, share: float) -> Array:
	var s := smoothstep(0.0, 1.0, share)
	var guide := Transform3D(Basis.IDENTITY, _breech + Vector3(0, IN_GUIDE, 0))
	var clip := guide
	var lift := 0.0     # the hand above where it holds the clip
	var led := 1.0      # how much the hand follows the clip
	var press := 0.0    # from holding fingers to pressing ones
	var sunk := 0.0     # how far down the rounds are
	visible = true
	_strip.visible = true
	_strip.transform = Transform3D.IDENTITY
	match phase:
		"open":
			visible = false
			led = 0.0
		"fetch":
			# Down to the pouch, empty-handed.
			visible = false
			clip = _at(POUCH)
			led = s
		"bring":
			var above := _at(ABOVE)
			var up := smoothstep(0.0, 0.72, share)
			clip = _at(POUCH).interpolate_with(above, up)
			clip.origin += Vector3(0.05, 0.0, 0.03) * sin(up * PI)  # around the stock
			clip = clip.interpolate_with(guide, smoothstep(0.66, 1.0, share))
		"press":
			# A short set of the thumb, then one firm push.
			var push := smoothstep(0.18, 0.85, share)
			press = smoothstep(0.0, 0.35, share)
			sunk = push * (_height + IN_GUIDE - 0.006)
			# The thumb's own reach does part of the way, the hand the rest.
			lift = THUMB_REACH * press - sunk
		"back", "rest":
			press = 1.0 - s
			sunk = _height + IN_GUIDE - 0.006
			lift = THUMB_REACH - sunk + 0.045 * sin(minf(share * 1.6, 1.0) * PI)
			led = 1.0 - smoothstep(0.15, 1.0, share)
			if _en_bloc:
				visible = false
			else:
				# The empty strip is flicked out to the right.
				_strip.position = Vector3(0.20 * share, 0.10 * share - 0.30 * share * share, 0.05 * share)
				_strip.rotation = Vector3(3.0, 1.0, -7.0) * share
		"close":
			visible = false
			led = 0.0
	transform = clip
	_cartridges.position.y = -sunk
	if _en_bloc:
		_strip.position.y = -sunk
	var fingers := {}
	for bone in _held.fingers:
		fingers[bone] = _held.fingers[bone].slerp(_pressing.fingers[bone], press)
	return [clip * Transform3D(Basis.IDENTITY, Vector3(0, lift, 0)) * _held.hand, fingers, led]


func _at(at: Array) -> Transform3D:
	return Transform3D(Basis.from_euler((at[1] as Vector3) * (PI / 180.0)), _breech + (at[0] as Vector3))


## Cartridges side by side and stacked upwards from the origin, pointing along
## -Z, with the steel that holds them together.
func _make_clip(layout: Vector2i) -> void:
	add_child(_cartridges)
	var brass := _metal(Color(0.72, 0.53, 0.25))
	var copper := _metal(Color(0.62, 0.36, 0.24))
	var case := _cone(0.0055, 0.006, 0.057)
	var bullet := _cone(0.0008, 0.0041, THUMB_REACH)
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
