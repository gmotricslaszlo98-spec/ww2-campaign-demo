extends Node3D
## Test village: a small Normandy-style street built from code, dressed with
## CC0 Poly Haven scans, used to try movement, materials and the Windows build
## before real level design starts. The north end is a German roadblock; two
## houses are shell-damaged ruins.

const TEX := "res://assets/polyhaven/textures/%s/%s_%s_1k.jpg"
const MODELS := "res://assets/polyhaven/models/%s/%s_1k.gltf"
const SKETCHFAB := "res://assets/sketchfab/%s/%s.glb"  # ids written "sf:<name>"

## Physics layers: 1 = what the player bumps into (simple boxes), 2 = what
## bullets hit (the models' real shape). Soldiers' hit zones are on layer 3.
const WALK := 1
const BULLETS := 2

## What bullets kick up from each texture or model; stone if not listed.
const SURFACES := {
	"sparse_grass": "dirt", "brown_mud": "dirt", "burned_ground_01": "dirt", "weathered_brown_planks": "wood",
	"wooden_military_crate": "wood", "old_military_crate": "wood", "wooden_barrels_01": "wood",
	"wine_barrel_01": "wood", "wooden_crate_01": "wood", "wooden_picnic_table": "wood", "dead_tree_trunk": "wood",
	"sf:old_cart": "wood", "sf:barbed_wire": "wood", "hand_truck": "metal", "ammo_box": "metal",
	"metal_jerrycan_green": "metal", "street_lamp_01": "metal", "rusted_wheel_rim_01": "metal",
	"vintage_radio_transceiver": "metal", "service_pistol": "metal", "stick_grenade": "metal", "binoculars": "metal",
	"sf:czech_hedgehog": "metal", "sf:mg42": "metal", "sf:stahlhelm_m40": "metal", "sf:opel_blitz_damaged": "metal",
	"covered_car": "cloth", "cement_bag": "cloth", "sf:sandbags": "cloth", "old_gas_mask": "cloth",
	"old_tyre": "cloth", "sf:haystack": "dirt",
}
## Bullets pass through leaves; trees get a trunk collider instead.
const NO_BULLET_SHAPE := ["sf:realistic_tree", "sf:linden_tree", "sf:panzergrenadier"]

var _shapes := {}  # mesh -> its bullet shape
var _materials := {}
var _scenes := {}
var _footprints: Array[Rect2] = []  # building areas kept clear of plants
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 1944
	_build_ground()
	_build_houses()
	_build_ruins()
	_build_walls()
	_build_roadblock()
	_scatter_props()
	_scatter_vegetation()
	_build_practice_targets()


# --- helpers -----------------------------------------------------------------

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


func flat_material(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var key := "flat@%s@%s" % [color, roughness]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	_materials[key] = m
	return m


func add_mesh(mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func add_block(size: Vector3, pos: Vector3, tex_id: String, rot_y := 0.0, uv_scale := 1.0, collide := true) -> Node3D:
	var box := BoxMesh.new()
	box.size = size
	if not collide:
		return add_mesh(box, pos, material(tex_id, uv_scale), Vector3(0, rot_y, 0))
	var body := StaticBody3D.new()
	body.collision_layer = WALK | BULLETS
	body.set_meta("surface", SURFACES.get(tex_id, "stone"))
	body.position = pos
	body.rotation.y = rot_y
	add_mesh(box, Vector3.ZERO, material(tex_id, uv_scale), Vector3.ZERO, body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body


func model(id: String) -> PackedScene:
	if not _scenes.has(id):
		if id.begins_with("sf:"):
			var n := id.substr(3)
			_scenes[id] = load(SKETCHFAB % [n, n])
		else:
			_scenes[id] = load(MODELS % [id, id])
		if _scenes[id] == null:
			push_warning("Missing model %s" % id)
	return _scenes[id]


## Places a model so the bottom of its bounds sits at pos.y.
## Sketchfab models come in all sorts of units, so pass fit (metres) to scale
## the model's largest dimension to that size, or its height with fit_height.
func place(id: String, pos: Vector3, rot_y := 0.0, scale := 1.0, collide := true, rot_extra := Vector3.ZERO, fit := 0.0, fit_height := false) -> Node3D:
	var scene := model(id)
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	inst.rotation = Vector3(rot_extra.x, rot_y, rot_extra.z)
	add_child(inst)
	var aabb := _local_aabb(inst)
	if fit > 0.0:
		var dim := aabb.size.y if fit_height else maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		scale *= fit / dim
	inst.scale = Vector3.ONE * scale
	inst.position = pos - Vector3(0, (inst.transform * aabb).position.y, 0)
	if collide:
		_add_box_collider(inst, aabb)
	if not id in NO_BULLET_SHAPE:
		_add_bullet_shape(inst, SURFACES.get(id, "stone"))
	return inst


func _local_aabb(root: Node3D) -> AABB:
	var aabb := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var local: AABB = root.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		aabb = local if first else aabb.merge(local)
		first = false
	return aabb


func _add_box_collider(root: Node3D, aabb: AABB) -> void:
	# Wrap the model's visual bounds in a static box so the player can't walk through it.
	if aabb.size == Vector3.ZERO:
		return
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = aabb.size
	col.shape = shape
	col.position = aabb.get_center()
	body.add_child(col)
	root.add_child(body)


## Gives a placed model its real shape for bullets, so holes land on the wall
## you see rather than on the box around it.
func _add_bullet_shape(root: Node3D, surface: String) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not _shapes.has(mi.mesh):
			_shapes[mi.mesh] = mi.mesh.create_trimesh_shape()
		if _shapes[mi.mesh] == null:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = BULLETS
		body.collision_mask = 0
		body.set_meta("surface", surface)
		var col := CollisionShape3D.new()
		col.shape = _shapes[mi.mesh]
		body.add_child(col)
		mi.add_child(body)


## Draws many copies of a model cheaply: one MultiMesh per sub-mesh and per
## 24 m grid cell, so whole cells fade out beyond fade_at metres.
## With variants, the model's sub-meshes are treated as alternative plants
## (Poly Haven packs several side by side): each instance gets one of them.
func scatter(id: String, xforms: Array[Transform3D], fade_at := 70.0, variants := false) -> void:
	var scene := model(id)
	if scene == null or xforms.is_empty():
		return
	var cells := {}
	for x in xforms:
		var key := Vector2i(floori(x.origin.x / 24.0), floori(x.origin.z / 24.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(x)
	var proto := scene.instantiate() as Node3D
	var meshes := proto.find_children("*", "MeshInstance3D", true, false)
	for vi in meshes.size():
		var m := meshes[vi] as MeshInstance3D
		var local := Transform3D.IDENTITY
		var n: Node = m
		while n != proto:
			local = (n as Node3D).transform * local
			n = n.get_parent()
		if variants:
			local.origin = Vector3.ZERO
		for key in cells:
			var list: Array = cells[key]
			if variants:
				list = list.filter(func(t: Transform3D) -> bool: return absi(hash(t.origin)) % meshes.size() == vi)
				if list.is_empty():
					continue
			var center := Vector3((key.x + 0.5) * 24.0, 0, (key.y + 0.5) * 24.0)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m.mesh
			mm.instance_count = list.size()
			for i in list.size():
				var t: Transform3D = list[i]
				mm.set_instance_transform(i, Transform3D(t.basis, t.origin - center) * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = center
			mmi.visibility_range_end = fade_at
			mmi.visibility_range_end_margin = 6.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			add_child(mmi)
	proto.free()


# --- terrain -----------------------------------------------------------------

func _build_ground() -> void:
	add_block(Vector3(220, 1, 220), Vector3(0, -0.5, 0), "sparse_grass", 0, 3.0)
	# Cobbled street through the village, muddy lanes out into the fields.
	add_block(Vector3(11, 1, 74), Vector3(0, -0.49, 0), "cobblestone_floor_08", 0, 1.5)
	add_block(Vector3(6, 1, 40), Vector3(0, -0.495, -54), "brown_mud", 0, 2.0)
	add_block(Vector3(6, 1, 40), Vector3(0, -0.495, 54), "brown_mud", 0, 2.0)
	add_block(Vector3(40, 1, 5), Vector3(24, -0.495, 13), "brown_mud", 0, 2.0)
	# Shell craters: scorched decals on the ground.
	for c in [Vector3(-2, 0, -6), Vector3(14, 0, -30), Vector3(24, 0, -26), Vector3(6, 0, 30), Vector3(-30, 0, 44)]:
		var d := Decal.new()
		d.size = Vector3(4.5, 2, 4.5)
		d.position = c
		d.rotation.y = rng.randf() * TAU
		d.texture_albedo = _crater_texture()
		d.upper_fade = 0.2
		d.lower_fade = 0.2
		add_child(d)


## Scorched-earth texture with a soft round edge, so craters aren't squares.
func _crater_texture() -> Texture2D:
	if _materials.has("crater_tex"):
		return _materials["crater_tex"]
	var src: Texture2D = load(TEX % ["burned_ground_01", "burned_ground_01", "diff"])
	var img := src.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(256, 256)
	for y in 256:
		for x in 256:
			var r := Vector2(x - 127.5, y - 127.5).length() / 128.0
			var c := img.get_pixel(x, y).darkened(0.25)
			c.a = clampf((1.0 - r) * 2.5, 0.0, 1.0) * (0.85 + 0.15 * sin(atan2(y - 127.5, x - 127.5) * 7.0))
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_materials["crater_tex"] = tex
	return tex


# --- buildings ---------------------------------------------------------------

func _build_houses() -> void:
	# West side: a row of five old-town houses (Sketchfab photo-textured
	# model), facades facing the street. East side: single houses and a
	# ruined cottage, with gaps for gardens.
	_building("sf:rothenburg_houses", Vector3(-16.5, 0, 0), 0.0)
	_building("sf:medieval_house", Vector3(11.5, 0, -20), -PI / 2.0, 11.0)
	_building("sf:old_euro_house", Vector3(11.5, 0, 22), -PI / 2.0, 9.0)
	_building("sf:medieval_house", Vector3(12.5, 0, 36), PI, 10.0)
	_building("sf:stone_cottage_ruin", Vector3(10.5, 0, 6), PI / 2.0, 0.0, 9.0)


## Places a building centred on pos (rather than on its model origin), with a
## box collider, and keeps plants off its footprint. Size it either by height
## or, with fit_len, by its longest side.
func _building(id: String, pos: Vector3, yaw: float, height := 0.0, fit_len := 0.0) -> Node3D:
	var b: Node3D
	if height > 0.0:
		b = place(id, pos, yaw, 1.0, true, Vector3.ZERO, height, true)
	else:
		b = place(id, pos, yaw, 1.0, true, Vector3.ZERO, fit_len)
	if b == null:
		return null
	var world := b.transform * _local_aabb(b)
	b.position += Vector3(pos.x - world.get_center().x, 0, pos.z - world.get_center().z)
	world = b.transform * _local_aabb(b)
	_footprints.append(Rect2(world.position.x - 1.0, world.position.z - 1.0, world.size.x + 2.0, world.size.z + 2.0))
	return b


func _build_ruins() -> void:
	_ruin(Vector3(24, 0, -8), Vector3(8, 5, 7))


func _ruin(pos: Vector3, size: Vector3) -> void:
	# Shell-damaged house: walls broken into columns of uneven height, no roof,
	# a burnt floor, rubble heaps and fallen beams.
	_footprints.append(Rect2(pos.x - size.x / 2.0 - 1.0, pos.z - size.z / 2.0 - 1.0, size.x + 2.0, size.z + 2.0))
	var t := 0.45
	var step := 0.5
	var walls := [
		[Vector3(0, 0, -size.z / 2.0), Vector3(1, 0, 0), size.x],
		[Vector3(0, 0, size.z / 2.0), Vector3(1, 0, 0), size.x],
		[Vector3(-size.x / 2.0, 0, 0), Vector3(0, 0, 1), size.z],
		[Vector3(size.x / 2.0, 0, 0), Vector3(0, 0, 1), size.z],
	]
	var gap_wall := 3 if pos.x < 0 else 2  # breach facing the street
	for wi in walls.size():
		var origin: Vector3 = walls[wi][0]
		var dir: Vector3 = walls[wi][1]
		var length: float = walls[wi][2]
		var n := int(length / step)
		var h := size.y * rng.randf_range(0.5, 1.0)
		for i in n:
			var along := -length / 2.0 + step * (i + 0.5)
			h = clampf(h + rng.randf_range(-0.35, 0.3) - (1.5 if rng.randf() < 0.06 else 0.0), 0.4, size.y)
			if wi == gap_wall and absf(along) < 1.6:
				continue  # blown-out breach
			var bsize := Vector3(step if dir.x > 0 else t, h, t if dir.x > 0 else step)
			var wb := add_block(bsize, pos + origin + dir * along + Vector3(0, h / 2.0, 0), "old_stone_wall", 0, 0.6)
			(wb.get_child(0) as MeshInstance3D).material_override = _ruin_material()
	add_block(Vector3(size.x - 0.2, 0.05, size.z - 0.2), pos + Vector3(0, 0.02, 0), "burned_ground_01", 0, 1.0, false)
	# Rubble heaps (Sketchfab "City Ruins") inside and spilling out of the breach.
	place("sf:city_ruins", pos + Vector3(0, 0.03, 0), rng.randf() * TAU, 1.0, false, Vector3.ZERO, size.x * 0.85)
	# Fallen roof beams.
	for i in 4:
		var beam := add_block(Vector3(0.22, 0.22, size.z * rng.randf_range(0.6, 0.95)),
			pos + Vector3(rng.randf_range(-size.x * 0.3, size.x * 0.3), 0.9, rng.randf_range(-0.5, 0.5)),
			"weathered_brown_planks", rng.randf_range(-0.6, 0.6), 0.5, false)
		beam.rotation.x = rng.randf_range(-0.35, 0.35)
		beam.rotation.z = rng.randf_range(-0.2, 0.2)
	place("dead_tree_trunk", pos + Vector3(0.5, 0.3, -1.0), 0.7, 1.4, false)


func _ruin_material() -> StandardMaterial3D:
	var key := "ruin"
	if not _materials.has(key):
		var m := material("old_stone_wall", 0.8).duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.8, 0.78, 0.76)  # soot-darkened field stone
		_materials[key] = m
	return _materials[key]


func _build_walls() -> void:
	# Low garden walls to practise moving between cover.
	add_block(Vector3(6, 1.1, 0.5), Vector3(-6, 0.55, -32), "old_stone_wall")
	add_block(Vector3(6, 1.1, 0.5), Vector3(6, 0.55, -36), "old_stone_wall")
	add_block(Vector3(0.5, 1.1, 8), Vector3(17, 0.55, -6), "old_stone_wall")
	add_block(Vector3(12, 1.3, 0.5), Vector3(22, 0.65, 14), "old_stone_wall")


# --- German roadblock at the north end ----------------------------------------

func _build_roadblock() -> void:
	# Sandbag emplacement across the street, with a gap to walk through.
	_sandbag_wall(Vector3(-6.5, 0, -40), Vector3(-1.2, 0, -40.5))
	_sandbag_wall(Vector3(1.8, 0, -40.5), Vector3(6.5, 0, -40))
	_sandbag_wall(Vector3(-6.5, 0, -40), Vector3(-7.5, 0, -43.5))
	_sandbag_wall(Vector3(6.5, 0, -40), Vector3(7.5, 0, -43.5))
	# Czech hedgehogs in front of it and out in the field.
	for p in [Vector3(-4, 0, -34), Vector3(0.5, 0, -33), Vector3(4.5, 0, -35), Vector3(-11, 0, -38), Vector3(12, 0, -39)]:
		place("sf:czech_hedgehog", p, rng.randf() * TAU, 1.0, true, Vector3.ZERO, 1.5, true)
	# Barbed wire on the flanks.
	_barbed_wire(Vector3(-24, 0, -37), Vector3(-9, 0, -36))
	_barbed_wire(Vector3(9, 0, -36), Vector3(26, 0, -38))
	# The gun position behind the bags.
	place("wooden_military_crate", Vector3(-4, 0, -42.5), 0.2)
	place("old_military_crate", Vector3(-4.2, 0.4, -42.6), 1.4, 1.0, false)
	place("ammo_box", Vector3(-2.6, 0, -41.8), 0.5)
	place("ammo_box", Vector3(-2.4, 0, -42.3), 1.9)
	place("metal_jerrycan_green", Vector3(4.5, 0, -42.0), 0.3)
	place("metal_jerrycan_green", Vector3(4.9, 0, -42.2), 1.2)
	place("vintage_radio_transceiver", Vector3(3.2, 0, -42.5), -0.4)
	place("wooden_picnic_table", Vector3(10, 0, -44), 1.57)
	place("binoculars", Vector3(9.7, 0.76, -44.2), 0.6, 1.0, false)
	place("stick_grenade", Vector3(10.2, 0.76, -43.8), 1.2, 1.0, false, Vector3(0, 0, PI / 2))
	place("stick_grenade", Vector3(10.3, 0.76, -43.7), 1.3, 1.0, false, Vector3(0, 0, PI / 2))
	place("old_gas_mask", Vector3(-5.2, 0, -41.4), 2.3, 1.0, false)
	place("service_pistol", Vector3(10.0, 0.76, -44.6), 0.3, 1.0, false, Vector3(0, 0, PI / 2))
	place("sf:stahlhelm_m40", Vector3(-5.8, 0, -41.8), 0.8, 1.0, false, Vector3.ZERO, 0.3)
	place("sf:mg42", Vector3(-3.6, 0.53, -40.4), 0.0, 1.0, false, Vector3.ZERO, 1.22)
	place("sf:sandbags", Vector3(-13, 0, -44), 0.4, 1.0, false)
	_guard(Vector3(-5.6, 0, -43.0), 0.0)
	_guard(Vector3(3.8, 0, -43.6), -0.3)
	_guard(Vector3(8.6, 0, -44.3), PI / 2)


func _sandbag_wall(a: Vector3, b: Vector3, rows := 3) -> void:
	var dir := (b - a)
	var length := dir.length()
	var yaw := atan2(dir.x, dir.z)
	var bag_len := 0.5  # bags are laid header-out: their short side runs along the wall
	var bag_h := 0.17
	var count := int(length / bag_len) + 1
	for r in rows:
		var shift := (bag_len / 2.0) if r % 2 else 0.0
		for i in count:
			var t := (i * bag_len + shift) / length
			if t > 1.0:
				continue
			var p := a.lerp(b, t) + Vector3(0, r * bag_h, 0)
			var bag := place("cement_bag", p, yaw + PI / 2.0 + rng.randf_range(-0.12, 0.12), rng.randf_range(0.95, 1.08), false)
			for mi in bag.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = _sandbag_material()
	# One collider for the whole wall.
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, rows * bag_h + 0.05, length + 0.3)
	col.shape = shape
	body.position = (a + b) / 2.0 + Vector3(0, shape.size.y / 2.0, 0)
	body.rotation.y = yaw
	body.add_child(col)
	add_child(body)


func _sandbag_material() -> StandardMaterial3D:
	# The cement-bag scan re-skinned in hessian cloth, tinted to a dusty khaki.
	var key := "sandbag"
	if not _materials.has(key):
		var m := material("hessian_230", 0.25).duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.62, 0.55, 0.42)
		m.metallic_texture = null
		m.metallic = 0.0
		_materials[key] = m
	return _materials[key]


func _barbed_wire(a: Vector3, b: Vector3) -> void:
	# Wooden barbed-wire barrier sections (Sketchfab), laid end to end.
	var section := 4.3
	var length := a.distance_to(b)
	var yaw := atan2(b.x - a.x, b.z - a.z) - PI / 2.0  # the model runs along X
	var count := maxi(1, roundi(length / section))
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count)
		place("sf:barbed_wire", p, yaw + rng.randf_range(-0.05, 0.05), 1.0, false, Vector3.ZERO, section)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 1.4, length)
	col.shape = shape
	body.position = (a + b) / 2.0 + Vector3(0, 0.7, 0)
	body.rotation.y = yaw + PI / 2.0
	body.add_child(col)
	add_child(body)


## A German sentry (Sketchfab, Mixamo rig) with arms lowered from the T-pose.
## You can shoot him (soldier_target.gd); fighting back comes with the enemy AI.
func _guard(pos: Vector3, yaw: float) -> void:
	var g := place("sf:panzergrenadier", pos, yaw, 1.0, false, Vector3.ZERO, 1.8, true)
	if g == null:
		return
	for sk in g.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		for side in [["Left", 1.0], ["Right", -1.0]]:
			var arm := _find_bone(skel, "mixamorig_%sArm" % side[0])
			if arm >= 0:
				skel.set_bone_pose_rotation(arm, skel.get_bone_rest(arm).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, side[1] * deg_to_rad(72)))
			var fore := _find_bone(skel, "mixamorig_%sForeArm" % side[0])
			if fore >= 0:
				skel.set_bone_pose_rotation(fore, skel.get_bone_rest(fore).basis.get_rotation_quaternion() * Quaternion(Vector3.FORWARD, side[1] * deg_to_rad(8)))
	var soldier := SoldierTarget.new()
	soldier.position = pos
	add_child(soldier)
	soldier.setup(g)


func _find_bone(skel: Skeleton3D, prefix: String) -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.begins_with(prefix + "_") or n == prefix:
			return i
	return -1


# --- props and plants ----------------------------------------------------------

func _scatter_props() -> void:
	place("wooden_military_crate", Vector3(-3, 0, -10), 0.3)
	place("old_military_crate", Vector3(-2.6, 0, -11.2), 1.2)
	place("ammo_box", Vector3(-3.2, 0, -12.2), 0.0)
	place("wooden_barrels_01", Vector3(3, 0, 8), 0.0)
	place("wine_barrel_01", Vector3(4.6, 0, 1.8), 0.0)
	place("wine_barrel_01", Vector3(4.7, 0, 2.7), 1.0)
	place("wooden_crate_01", Vector3(2.8, 0, 14), 0.6)
	place("wooden_crate_01", Vector3(3.4, 0, 15.2), 1.4)
	place("hand_truck", Vector3(4.5, 0, 16), 2.0)
	place("covered_car", Vector3(20, 0, 19), 1.4)
	place("old_tyre", Vector3(17.5, 0, 17), 0.0, 1.0, true, Vector3(PI / 2, 0, 0))
	place("rusted_wheel_rim_01", Vector3(-3.6, 0, -5.5), 0.0, 1.0, false, Vector3(PI / 2 - 0.2, 0, 0))
	for z in [-28, -8, 12, 32]:
		place("street_lamp_01", Vector3(-4.4, 0, z), PI / 2)
	for z in [-18, 2, 22]:
		place("street_lamp_01", Vector3(4.4, 0, z), -PI / 2)
	place("rock_moss_set_01", Vector3(-34, 0, -20), 0.5, 1.0)
	place("rock_moss_set_01", Vector3(30, 0, 34), 2.0, 1.2)
	place("dead_tree_trunk", Vector3(18, 0, -24), 1.1, 1.6, false)
	place("dead_tree_trunk", Vector3(-30, 0, -44), 2.5, 1.3, false)
	place("sf:opel_blitz_damaged", Vector3(-16, 0, -47), 0.5, 1.0, true, Vector3.ZERO, 6.2)
	place("sf:old_cart", Vector3(6.6, 0, -9), 1.3, 1.0, true, Vector3.ZERO, 3.2)
	for h in [[Vector3(30, 0, -30), 0.3], [Vector3(35, 0, -22), 1.9], [Vector3(-38, 0, 36), 0.9], [Vector3(-42, 0, -8), 2.6]]:
		place("sf:haystack", h[0], h[1], 1.0, true, Vector3.ZERO, 4.0)
	_plant_trees()


func _plant_trees() -> void:
	# Field-edge and garden trees (Sketchfab "Realistic Tree"), trunk-only collision.
	var spots := [
		Vector3(-32, 0, -16), Vector3(-30, 0, -30), Vector3(-34, 0, 8), Vector3(-31, 0, 30),
		Vector3(20, 0, -10), Vector3(19, 0, 28), Vector3(30, 0, 8), Vector3(-36, 0, -6),
		Vector3(19, 0, 12), Vector3(27, 0, 28), Vector3(21, 0, -32), Vector3(36, 0, -4),
		Vector3(-46, 0, -34), Vector3(-50, 0, 18), Vector3(48, 0, 22), Vector3(44, 0, -40),
		Vector3(-14, 0, 48), Vector3(16, 0, 50), Vector3(-8, 0, -60), Vector3(12, 0, -58),
	]
	for i in spots.size():
		var p: Vector3 = spots[i]
		if _in_footprint(p):
			continue
		if i % 2:
			place("sf:realistic_tree", p, rng.randf() * TAU, 1.0, false, Vector3.ZERO, rng.randf_range(8.0, 12.0), true)
		else:
			place("sf:linden_tree", p, rng.randf() * TAU, 1.0, false, Vector3.ZERO, rng.randf_range(11.0, 15.0), true)
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.4
		cyl.height = 4.0
		col.shape = cyl
		body.collision_layer = WALK | BULLETS
		body.set_meta("surface", "wood")
		body.position = p + Vector3(0, 2.0, 0)
		body.add_child(col)
		add_child(body)


func _scatter_vegetation() -> void:
	# The Poly Haven plants are dense scans (25k+ triangles each), so they are
	# used sparingly near the street and fade out with distance.
	var grass: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var big: Array[Transform3D] = []
	while grass.size() < 1400:
		var p := Vector3(rng.randf_range(-32, 32), 0, rng.randf_range(-48, 48))
		if absf(p.x) < 6.0 or _in_footprint(p):
			continue  # keep the road and buildings clear
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.0, 1.8))
		grass.append(Transform3D(basis, p))
		if grass.size() % 16 == 0:
			bushes.append(Transform3D(basis.scaled(Vector3.ONE * 1.4), p + Vector3(0.7, 0, 0.3)))
	while big.size() < 24:
		var bp := Vector3((-1.0 if big.size() % 2 else 1.0) * rng.randf_range(16, 40), 0, rng.randf_range(-45, 45))
		if not _in_footprint(bp):
			big.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), bp))
	scatter("grass_medium_01", grass, 40.0, true)
	scatter("shrub_04", bushes, 50.0)
	scatter("shrub_02", big, 90.0)


func _in_footprint(p: Vector3) -> bool:
	for r in _footprints:
		if r.has_point(Vector2(p.x, p.z)):
			return true
	return false


# --- something to shoot at ------------------------------------------------------

func _build_practice_targets() -> void:
	# Boards down the street from the starting point, near to far.
	for t in [[Vector3(-2.6, 0, 27), 0.12], [Vector3(1.6, 0, 18), -0.05], [Vector3(-1.4, 0, 3), 0.0], [Vector3(2.4, 0, -14), 0.0]]:
		var target := PracticeTarget.new()
		target.position = t[0]
		target.rotation.y = t[1]
		add_child(target)
