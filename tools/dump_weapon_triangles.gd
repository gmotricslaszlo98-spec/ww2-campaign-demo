extends SceneTree
## Dev helper for tools/bake_weapon_volumes.py: writes each weapon's
## triangles, in the same pivot space the game uses, to /tmp/<folder>.tris
## (float32 x, y, z per corner).
## godot --headless -s res://tools/dump_weapon_triangles.gd

func _init() -> void:
	var holder: Node3D = load("res://scripts/player/weapon_holder.gd").new()
	for w in holder.WEAPONS:
		var pivot := Node3D.new()
		root.add_child(pivot)
		var inst := (load("res://assets/sketchfab/%s/%s.glb" % [w[1], w[1]]) as PackedScene).instantiate() as Node3D
		for hidden in w[5]:
			for n in inst.find_children(hidden, "MeshInstance3D", true, false):
				n.free()
		pivot.add_child(inst)
		holder._fit(inst, w[2], w[3], w[4])
		var tris := PackedVector3Array()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var t := Transform3D.IDENTITY
			var n: Node = m
			while n != pivot:
				t = (n as Node3D).transform * t
				n = n.get_parent()
			for s in m.mesh.get_surface_count():
				var arr := m.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx = arr[Mesh.ARRAY_INDEX]
				if idx == null or (idx as PackedInt32Array).is_empty():
					for p in v:
						tris.append(t * p)
				else:
					for i in idx:
						tris.append(t * v[i])
		var f := FileAccess.open("/tmp/%s.tris" % w[1], FileAccess.WRITE)
		f.store_buffer(tris.to_byte_array())
		f.close()
		print(w[1], " ", tris.size() / 3, " triangles")
	holder.free()
	quit()
