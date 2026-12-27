class_name PracticeTarget
extends Node3D
## A wooden practice board on a post. Bullet holes stay on it; it rocks when
## hit, and after enough hits it drops flat and stands back up.

const HITS_TO_DROP := 6
const DOWN_SECONDS := 2.5

var _board := StaticBody3D.new()   # hinged at the ground
var _hits := 0
var _down := false
var _rock := Spring.new(180.0, 7.0)


func _ready() -> void:
	add_child(_board)
	_board.collision_layer = 0b11
	_board.set_meta("target", self)
	_board.set_meta("surface", "wood")
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.26, 0.17)
	wood.roughness = 0.9
	_add_box(Vector3(0.08, 1.0, 0.06), Vector3(0, 0.5, -0.04), wood)
	_add_box(Vector3(0.62, 0.92, 0.035), Vector3(0, 1.38, 0), wood)
	var face := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.58, 0.88)
	face.mesh = quad
	face.position = Vector3(0, 1.38, 0.019)
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = _paper()
	paper.roughness = 0.95
	face.material_override = paper
	_board.add_child(face)


func take_hit(_damage: float, at: Vector3, _dir: Vector3) -> int:
	if _down:
		return 0
	_hits += 1
	# Higher hits have more leverage.
	_rock.velocity.x -= 0.5 * clampf(to_local(at).y, 0.3, 2.0)
	if _hits < HITS_TO_DROP:
		return 1
	_hits = 0
	_down = true
	var t := create_tween()
	t.tween_property(_board, "rotation:x", -PI / 2.0 + 0.04, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_interval(DOWN_SECONDS)
	t.tween_callback(_clear_holes)
	t.tween_property(_board, "rotation:x", 0.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _down = false)
	return 2


func _process(delta: float) -> void:
	_rock.step(delta)
	if not _down:
		_board.rotation.x = clampf(_rock.value.x, -0.35, 0.35)


func _clear_holes() -> void:
	for d in _board.find_children("*", "Decal", false, false):
		d.queue_free()


func _add_box(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = at
	_board.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = at
	_board.add_child(col)


## Printed target: a soldier's outline with scoring rings on the chest.
func _paper() -> Texture2D:
	const W := 232
	const H := 352
	var img := Image.create(W, H, true, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	for y in H:
		for x in W:
			var c := Color(0.80, 0.76, 0.66)
			var head := Vector2((x - W / 2.0) / 38.0, (y - 72.0) / 46.0).length() < 1.0
			var slope := 105.0 + maxf(absf(x - W / 2.0) - 30.0, 0.0) * 0.45
			var torso := absf(x - W / 2.0) < 88.0 and y > slope
			if head or torso:
				c = Color(0.16, 0.17, 0.15)
			var r := Vector2(x - W / 2.0, y - 215.0).length()
			for ring in [22.0, 44.0, 66.0]:
				if absf(r - ring) < 1.3:
					c = Color(0.85, 0.82, 0.74)
			if r < 9.0:
				c = Color(0.85, 0.82, 0.74)
			img.set_pixel(x, y, c * (0.92 + 0.12 * noise.get_noise_2d(x, y)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
