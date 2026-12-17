extends Node3D
## First-person weapon view models. Keys 1-4 or the mouse wheel switch weapons.
## The Sketchfab models come in different units and orientations, so each is
## fitted at load time: its longest axis becomes the barrel (pointing forward),
## the next longest becomes "up", and it is scaled to the real-world length.
## Shooting arrives in Step 2.

const WEAPONS := [
	# name, Sketchfab folder, real length (m), barrel_flip, upside_down,
	# meshes to hide, animated arms rig (view_model.gd), weapon offset on the
	# rig's weapon bone (forward, up, right; metres) that puts the grip and
	# handguard in the animator's hands
	["Karabiner 98k", "kar98k", 1.11, false, false, [], "bolt_rifle", Vector3(0.0195, -0.02, -0.006)],
	["M1 Garand", "m1_garand", 1.10, false, false, ["Object_4"], "bolt_rifle", Vector3(0.027, 0.0, 0.0)],  # loose ammo clip
	["Thompson M1A1", "thompson_m1a1", 0.81, true, false, [], "bolt_rifle", Vector3(0.02, -0.055, -0.024)],
	["MP 40", "mp40", 0.83, false, false, [], "bolt_rifle", Vector3(-0.081, -0.03, 0.004)],
]

signal weapon_changed(name: String)

var current := -1
var _models: Array[Node3D] = []
var _views: Array[Node3D] = []  # animated arms holding each weapon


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
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.visible = false
		_models.append(pivot)
		var view: Node3D = preload("res://scripts/player/view_model.gd").new()
		add_child(view)
		# Camera-relative, undoing this holder's own offset.
		view.transform = transform.affine_inverse()
		view.setup(w[6], pivot, w[7], w[1])
		view.visible = false
		_views.append(view)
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


func select(i: int) -> void:
	if i == current:
		return
	for j in _views.size():
		_views[j].visible = j == i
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
