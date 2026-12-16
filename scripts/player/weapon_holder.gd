extends Node3D
## First-person weapon view models. Keys 1-4 or the mouse wheel switch weapons.
## The Sketchfab models come in different units and orientations, so each is
## fitted at load time: its longest axis becomes the barrel (pointing forward),
## the next longest becomes "up", and it is scaled to the real-world length.
## Shooting arrives in Step 2.

const WEAPONS := [
	# name, Sketchfab folder, real length (m), barrel_flip, upside_down, meshes to hide
	["Karabiner 98k", "kar98k", 1.11, false, false, []],
	["M1 Garand", "m1_garand", 1.10, false, false, ["Object_4"]],  # loose ammo clip
	["Thompson M1A1", "thompson_m1a1", 0.81, true, false, []],
	["MP 40", "mp40", 0.83, false, false, []],
]

signal weapon_changed(name: String)

var current := -1
const PALM_GAP := 0.008  # glove thickness between palm and weapon
var _models: Array[Node3D] = []


func _ready() -> void:
	for w in WEAPONS:
		var scene: PackedScene = load("res://assets/sketchfab/%s/%s.glb" % [w[1], w[1]])
		var pivot := Node3D.new()
		add_child(pivot)
		var inst := scene.instantiate() as Node3D
		for hidden in w[5]:
			for n in inst.find_children(hidden, "MeshInstance3D", true, false):
				n.free()
		pivot.add_child(inst)
		_fit(inst, w[2], w[3], w[4])
		_add_grips(pivot, inst, w[2])
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.visible = false
		_models.append(pivot)
	select(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode - KEY_1
		if k >= 0 and k < WEAPONS.size():
			select(k)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select((current + 1) % WEAPONS.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select((current - 1 + WEAPONS.size()) % WEAPONS.size())


## Where the player's hands go on this weapon (used by the arms rig).
func current_grips() -> Node3D:
	return _models[current] if current >= 0 else null


## Adds "LeftPalm" and "RightPalm" markers that sit on the weapon's actual
## surface, measured from its vertices: the support palm under the handguard,
## the firing palm against the right side of the grip/stock wrist. Each
## marker's +Y is the palm normal (pointing into the weapon) and its -Z is the
## direction the fingers point before they curl.
func _add_grips(pivot: Node3D, inst: Node3D, length: float) -> void:
	var pts := _vertices(pivot, inst)
	var centre_z := -length * 0.25
	# Support hand: underside of the handguard, ahead of the receiver.
	var lz := centre_z - length * 0.12
	var lslice := _slice(pts, lz, 0.03)
	var lpos := Vector3(0.0, -0.06, lz)
	if not lslice.is_empty():
		var ymin := INF
		var xsum := 0.0
		for v in lslice:
			ymin = minf(ymin, v.y)
			xsum += v.x
		lpos = Vector3(xsum / lslice.size(), ymin - PALM_GAP, lz)
	_marker(pivot, "LeftPalm", lpos, Vector3.UP, Vector3(1.0, 0.0, -0.35))
	# Firing hand: right side of the pistol grip / stock wrist.
	var rz := centre_z + length * 0.17
	var rslice := _slice(pts, rz, 0.02)
	var rpos := Vector3(0.04, -0.04, rz)
	if not rslice.is_empty():
		var xmax := -INF
		var ymin := INF
		var ymax := -INF
		for v in rslice:
			xmax = maxf(xmax, v.x)
			ymin = minf(ymin, v.y)
			ymax = maxf(ymax, v.y)
		rpos = Vector3(xmax + PALM_GAP, lerpf(ymin, ymax, 0.4), rz)
	# (Fingers listed pointing up: the rig's right hand is mirrored, so this
	# wraps them over the stock wrist from the right side.)
	_marker(pivot, "RightPalm", rpos, Vector3.LEFT, Vector3(-0.15, 1.0, -0.35))


func _marker(pivot: Node3D, n: String, pos: Vector3, palm_normal: Vector3, fingers: Vector3) -> void:
	var m := Marker3D.new()
	m.name = n
	m.transform = Transform3D(Basis.looking_at(fingers.normalized(), palm_normal), pos)
	pivot.add_child(m)


## All vertices of the weapon's meshes, in the pivot's space.
func _vertices(pivot: Node3D, inst: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n != pivot:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		for s in m.mesh.get_surface_count():
			for v in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(t * v)
	return out


## Vertices near the weapon's centre line within a thin slice at depth z.
func _slice(pts: PackedVector3Array, z: float, half_width: float) -> Array:
	var out := []
	for v in pts:
		if absf(v.z - z) < 0.012 and absf(v.x) < half_width:
			out.append(v)
	return out


func select(i: int) -> void:
	if i == current:
		return
	for j in _models.size():
		_models[j].visible = j == i
	current = i
	weapon_changed.emit(WEAPONS[i][0])


func _fit(inst: Node3D, length: float, flip: bool, upside_down: bool) -> void:
	var aabb := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n != inst:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var a: AABB = t * m.get_aabb()
		aabb = a if first else aabb.merge(a)
		first = false
	var size := aabb.size
	var axes := [0, 1, 2]
	axes.sort_custom(func(a: int, b: int) -> bool: return size[a] > size[b])
	var cols := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	cols[axes[0]] = Vector3(0, 0, 1 if flip else -1)
	cols[axes[1]] = Vector3(0, -1 if upside_down else 1, 0)
	cols[axes[2]] = Vector3.RIGHT
	var b := Basis(cols[0], cols[1], cols[2])
	if b.determinant() < 0:
		cols[axes[2]] = Vector3.LEFT
		b = Basis(cols[0], cols[1], cols[2])
	var s := length / size[axes[0]]
	inst.transform = Transform3D(b.scaled(Vector3.ONE * s), Vector3.ZERO)
	# Centre the model on the holder, nudged forward so the stock meets the shoulder.
	inst.position = -(inst.basis * aabb.get_center()) + Vector3(0, 0, -length * 0.25)
