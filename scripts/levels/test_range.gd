extends Node3D
## Greybox test range: a small village street built from code so we can try
## movement, materials and the Windows build before real level design starts.

const TEX := "res://assets/polyhaven/textures/%s/%s_%s_1k.jpg"
const MODELS := "res://assets/polyhaven/models/%s/%s_1k.gltf"

var _materials := {}


func _ready() -> void:
	_build_ground()
	_build_houses()
	_build_walls()
	_scatter_props()


func material(tex_id: String, uv_scale := 1.0) -> StandardMaterial3D:
	var key := "%s@%s" % [tex_id, uv_scale]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX % [tex_id, tex_id, "diff"])
	m.normal_enabled = true
	m.normal_texture = load(TEX % [tex_id, tex_id, "nor_gl"])
	# ARM = ambient occlusion (R), roughness (G), metallic (B)
	var arm: Texture2D = load(TEX % [tex_id, tex_id, "arm"])
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture = arm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * (0.5 / uv_scale)
	_materials[key] = m
	return m


func add_block(size: Vector3, pos: Vector3, tex_id: String, rot_y := 0.0, uv_scale := 1.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material(tex_id, uv_scale)
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body


func _build_ground() -> void:
	add_block(Vector3(120, 1, 120), Vector3(0, -0.5, 0), "brown_mud", 0, 2.0)
	# Cobbled street running north-south through the village.
	add_block(Vector3(8, 1, 90), Vector3(0, -0.49, 0), "cobblestone_floor_08", 0, 1.5)


func _build_houses() -> void:
	var spots := [
		Vector3(-10, 0, -20), Vector3(-10, 0, 0), Vector3(-11, 0, 22),
		Vector3(10, 0, -18), Vector3(11, 0, 4), Vector3(10, 0, 24),
	]
	for i in spots.size():
		var p: Vector3 = spots[i]
		var w := 8.0 + (i % 3)
		var d := 7.0 + (i % 2) * 2
		var h := 5.5 + (i % 2) * 2.5
		_house(p, Vector3(w, h, d))


func _house(pos: Vector3, size: Vector3) -> void:
	add_block(size, pos + Vector3(0, size.y / 2.0, 0), "plastered_wall_03", 0, 0.6)
	var pitch := deg_to_rad(35)
	var half := size.x / 2.0
	var rise := half * tan(pitch)
	# Gable: a triangular prism filling the space under the roof.
	var gable := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(size.x, rise, size.z)
	gable.mesh = prism
	gable.material_override = material("plastered_wall_03", 0.6)
	gable.position = pos + Vector3(0, size.y + rise / 2.0, 0)
	add_child(gable)
	# Two roof slabs that overhang the walls and meet at the ridge.
	var overhang := 0.5
	var slab_len := (half + overhang) / cos(pitch)
	var slab := Vector3(slab_len, 0.2, size.z + 0.8)
	for side in [-1, 1]:
		var run := (half + overhang) / 2.0
		var mid_x: float = side * run
		var mid_y: float = size.y + rise - run * tan(pitch) + 0.12
		var roof := add_block(slab, pos + Vector3(mid_x, mid_y, 0), "clay_roof_tiles")
		roof.rotation.z = -side * pitch
	# Door facing the street.
	var door_x := -signf(pos.x) * (size.x / 2.0 + 0.02)
	add_block(Vector3(0.1, 2.2, 1.2), pos + Vector3(door_x, 1.1, 0), "weathered_brown_planks")


func _build_walls() -> void:
	# Low garden walls to practise moving between cover.
	add_block(Vector3(6, 1.1, 0.5), Vector3(-6, 0.55, -32), "old_stone_wall")
	add_block(Vector3(6, 1.1, 0.5), Vector3(6, 0.55, -36), "old_stone_wall")
	add_block(Vector3(0.5, 1.1, 8), Vector3(-17, 0.55, 12), "old_stone_wall")
	add_block(Vector3(0.5, 1.1, 8), Vector3(17, 0.55, -6), "old_stone_wall")


func _scatter_props() -> void:
	var props := [
		["wooden_military_crate", Vector3(-3, 0, -10), 0.3],
		["old_military_crate", Vector3(-2.6, 0, -11.2), 1.2],
		["ammo_box", Vector3(-3.2, 0, -12.2), 0.0],
		["wooden_barrels_01", Vector3(3, 0, 8), 0.0],
		["wooden_crate_01", Vector3(2.8, 0, 14), 0.6],
		["wooden_crate_01", Vector3(3.4, 0, 15.2), 1.4],
	]
	for p in props:
		var scene: PackedScene = load(MODELS % [p[0], p[0]])
		if scene == null:
			push_warning("Missing model %s" % p[0])
			continue
		var inst := scene.instantiate() as Node3D
		inst.position = p[1]
		inst.rotation.y = p[2]
		add_child(inst)
		_add_box_collider(inst)


func _add_box_collider(root: Node3D) -> void:
	# Wrap the model's visual bounds in a static box so the player can't walk through it.
	var aabb := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var local: AABB = root.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		aabb = local if first else aabb.merge(local)
		first = false
	if first:
		return
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = aabb.size
	col.shape = shape
	col.position = aabb.get_center()
	body.add_child(col)
	root.add_child(body)
