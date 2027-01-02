class_name WeaponEffects
extends Node3D
## Sights and sounds of shooting: muzzle flash and smoke, ejected cases,
## impact dust and bullet holes, and all weapon sounds. Lives under the
## camera; what it leaves in the world is parented to the level.

const MAX_HOLES := 80
const MAX_CASES := 24
const VOICES := 14

## surface: [dust colour, particles, fly speed, hole size (m, 0 = none), sound]
const SURFACES := {
	"stone": [Color(0.62, 0.59, 0.55), 18, 3.2, 0.085, "hit_stone"],
	"wood": [Color(0.45, 0.33, 0.21), 14, 2.8, 0.06, "hit_wood"],
	"dirt": [Color(0.27, 0.21, 0.15), 22, 3.8, 0.11, "hit_dirt"],
	"metal": [Color(1.0, 0.75, 0.35), 12, 6.0, 0.045, "hit_metal"],
	"cloth": [Color(0.55, 0.47, 0.35), 16, 2.2, 0.06, "hit_dirt"],
	"flesh": [Color(0.28, 0.02, 0.02), 14, 2.0, 0.0, "hit_flesh"],
}

var _camera: Camera3D
var _layer := 1
var _flash: Node3D
var _flash_mat: StandardMaterial3D
var _flash_light: OmniLight3D
var _flash_left := 0.0
var _voices: Array[AudioStreamPlayer] = []
var _voice := 0
var _streams := {}
var _holes: Array[Node] = []
var _cases: Array[Node] = []
var _hole_textures := {}
var _dust_meshes := {}
var _case_mesh: Mesh
var _case_mat: StandardMaterial3D


func setup(camera: Camera3D, view_layer: int) -> void:
	_camera = camera
	_layer = view_layer
	for i in VOICES:
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)
	_build_flash()
	_case_mesh = CylinderMesh.new()
	(_case_mesh as CylinderMesh).top_radius = 0.005
	(_case_mesh as CylinderMesh).bottom_radius = 0.006
	(_case_mesh as CylinderMesh).height = 1.0  # scaled per calibre
	(_case_mesh as CylinderMesh).radial_segments = 10
	_case_mat = StandardMaterial3D.new()
	_case_mat.albedo_color = Color(0.75, 0.56, 0.27)
	_case_mat.metallic = 0.9
	_case_mat.roughness = 0.3


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left -= delta
	_flash.visible = _flash_left > 0.0
	_flash_light.visible = _flash.visible


# --- sound ----------------------------------------------------------------------

func play(sound: String, delay := 0.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play.bind(sound))
		return
	var v := _voices[_voice]
	_voice = (_voice + 1) % VOICES
	v.stream = _stream(sound)
	v.pitch_scale = randf_range(0.97, 1.03)
	v.volume_db = -4.0 if sound.begins_with("shot_") else -8.0
	v.play()


func play_at(sound: String, at: Vector3, volume_db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(sound)
	p.unit_size = 6.0
	p.volume_db = volume_db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.finished.connect(p.queue_free)
	_world().add_child(p)
	p.global_position = at
	p.play()


## A sound file, or a random pick if it comes in numbered takes (name_1, name_2...).
func _stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var path := "res://assets/audio/%s.wav"
		if ResourceLoader.exists(path % sound):
			_streams[sound] = load(path % sound)
		else:
			var takes := AudioStreamRandomizer.new()
			takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
			var n := 1
			while ResourceLoader.exists(path % ("%s_%d" % [sound, n])):
				takes.add_stream(-1, load(path % ("%s_%d" % [sound, n])))
				n += 1
			if n == 1:
				push_warning("Missing sound %s" % sound)
			_streams[sound] = takes
	return _streams[sound]


# --- muzzle ---------------------------------------------------------------------

## `at` is in the camera's space, `size` 1 for a full-power rifle.
func muzzle_flash(at: Vector3, size: float) -> void:
	_flash.position = at
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	_flash.visible = true
	_flash_light.position = at + Vector3(0, 0.03, -0.1)
	_flash_light.visible = true
	_flash_light.light_energy = 1.6 * size
	_flash_left = 0.045
	_burst(_camera.global_transform * at, -_camera.global_basis.z, Color(0.75, 0.74, 0.72, 0.16),
			7, 1.1 * size, 0.7, 0.13, 12.0, Vector3(0, 0.5, 0), _soft_texture())


func _build_flash() -> void:
	_flash = Node3D.new()
	add_child(_flash)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mat.albedo_texture = _flash_texture()
	_flash_mat.albedo_color = Color(1.0, 0.78, 0.45)
	_flash_mat.disable_receive_shadows = true
	_flash_mat.disable_fog = true
	var star := QuadMesh.new()
	star.size = Vector2(0.26, 0.26)
	var tongue := QuadMesh.new()
	tongue.size = Vector2(0.1, 0.34)
	_flash_quad(star, Vector3(0, 0, -0.03), Vector3.ZERO)
	for roll in [0.0, PI / 2.0]:
		_flash_quad(tongue, Vector3(0, 0, -0.12), Vector3(-PI / 2.0, roll, 0))
	_flash.visible = false
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.72, 0.4)
	_flash_light.omni_range = 7.0
	_flash_light.light_specular = 0.15
	_flash_light.visible = false
	add_child(_flash_light)


func _flash_quad(mesh: Mesh, at: Vector3, turn: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _flash_mat
	mi.position = at
	mi.rotation = turn
	mi.layers = _layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.add_child(mi)


# --- ejected cases ----------------------------------------------------------------

func eject_case(at: Vector3, carrier_velocity: Vector3, rifle: bool) -> void:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.02
	var length := 0.06 if rifle else 0.022
	var mi := MeshInstance3D.new()
	mi.mesh = _case_mesh
	mi.material_override = _case_mat
	mi.scale = Vector3(1, length, 1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.012, length, 0.012)
	col.shape = box
	body.add_child(col)
	var side := _camera.global_basis
	body.transform = Transform3D(side * Basis(Vector3.RIGHT, PI / 2.0), _camera.global_transform * at)
	body.linear_velocity = carrier_velocity + side * Vector3(randf_range(1.6, 2.4), randf_range(1.4, 2.2), randf_range(0.0, 0.7))
	body.angular_velocity = Vector3(randf(), randf(), randf()) * 25.0
	_world().add_child(body)
	_cases.append(body)
	if _cases.size() > MAX_CASES:
		_free_oldest(_cases)
	var where := _camera.global_position + side.x * 0.8 + Vector3.DOWN * 1.5
	get_tree().create_timer(randf_range(0.6, 0.75)).timeout.connect(play_at.bind("casing", where, -10.0))


# --- impacts ----------------------------------------------------------------------

func impact(at: Vector3, normal: Vector3, surface: String, body: Node3D) -> void:
	var s: Array = SURFACES.get(surface, SURFACES["stone"])
	var colour: Color = s[0]
	var spark := surface == "metal"
	_burst(at + normal * 0.02, normal, colour, s[1], s[2], 0.25 if spark else 0.6,
			0.012 if spark else 0.022, 38.0, Vector3(0, -9.8, 0), null, spark)
	if not spark:
		var cloud := colour.lightened(0.1)
		cloud.a = 0.35 if surface != "flesh" else 0.5
		_burst(at + normal * 0.04, normal, cloud, 6, 0.7, 0.8, 0.16 if surface != "flesh" else 0.09, 30.0,
				Vector3(0, -0.4, 0), _soft_texture())
	if s[3] > 0.0:
		_hole(at, normal, surface, s[3], body)
	play_at(s[4], at)


func _hole(at: Vector3, normal: Vector3, surface: String, size: float, body: Node3D) -> void:
	var d := Decal.new()
	var across := size * randf_range(0.8, 1.2)
	d.size = Vector3(across, 0.12, across)
	d.texture_albedo = _hole_texture(surface)
	d.cull_mask = 0xFFFFF & ~_layer
	d.normal_fade = 0.3
	d.distance_fade_enabled = true
	d.distance_fade_begin = 45.0
	d.distance_fade_length = 10.0
	var up := normal.normalized()
	var x := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var frame := Transform3D(Basis(x, up, x.cross(up)).rotated(up, randf() * TAU), at)
	# Things that move take their holes along.
	var parent: Node = body if body.has_meta("target") else _world()
	parent.add_child(d)
	d.global_transform = frame
	_holes.append(d)
	if _holes.size() > MAX_HOLES:
		_free_oldest(_holes)


func _free_oldest(list: Array[Node]) -> void:
	var n = list.pop_front()
	if is_instance_valid(n):
		n.queue_free()


## One-shot puff of particles flying out along `dir`.
func _burst(at: Vector3, dir: Vector3, colour: Color, amount: int, speed: float, life: float,
		size: float, cone: float, pull: Vector3, texture: Texture2D, glow := false) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = cone
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = pull
	p.damping_min = 0.5
	p.damping_max = 2.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.angle_max = 360.0
	p.color = colour
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	if texture:
		var grow := Curve.new()
		grow.max_value = 3.0
		grow.add_point(Vector2(0, 0.6))
		grow.add_point(Vector2(1, 2.4))
		p.scale_amount_curve = grow
	p.mesh = _dust_mesh(size, texture, glow)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.finished.connect(p.queue_free)
	_world().add_child(p)
	p.global_position = at
	p.emitting = true


func _dust_mesh(size: float, texture: Texture2D, glow: bool) -> Mesh:
	var key := "%s/%s/%s" % [size, texture != null, glow]
	if not _dust_meshes.has(key):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		if texture:
			mat.albedo_texture = texture
			mat.proximity_fade_enabled = true
			mat.proximity_fade_distance = 0.15
		if glow:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		quad.material = mat
		_dust_meshes[key] = quad
	return _dust_meshes[key]


func _world() -> Node:
	return get_tree().current_scene if get_tree().current_scene else get_tree().root


# --- textures drawn in code ---------------------------------------------------------

func _soft_texture() -> Texture2D:
	if not _hole_textures.has("soft"):
		var noise := FastNoiseLite.new()
		noise.frequency = 0.045
		_hole_textures["soft"] = _draw(64, func(p: Vector2, x: int, y: int) -> Color:
			var a := clampf(1.0 - p.length(), 0.0, 1.0)
			return Color(1, 1, 1, a * a * (0.65 + 0.5 * noise.get_noise_2d(x, y))))
	return _hole_textures["soft"]


func _flash_texture() -> Texture2D:
	return _draw(128, func(p: Vector2, _x: int, _y: int) -> Color:
		var r := p.length()
		var a := atan2(p.y, p.x)
		var spikes := 0.35 + 0.65 * pow(absf(cos(a * 2.5 + 0.4)), 6.0)
		var v := clampf(1.0 - r / spikes, 0.0, 1.0)
		var core := clampf(1.0 - r / 0.3, 0.0, 1.0)
		v = clampf(v * v * 1.2 + core, 0.0, 1.0)
		return Color(1.0, 0.75 + 0.25 * v, 0.5 + 0.5 * core, v))


## Dark hole with a chipped rim in the colour of what is under the surface.
func _hole_texture(surface: String) -> Texture2D:
	if _hole_textures.has(surface):
		return _hole_textures[surface]
	var rim := {
		"stone": Color(0.78, 0.75, 0.70), "wood": Color(0.66, 0.50, 0.32), "dirt": Color(0.16, 0.12, 0.09),
		"metal": Color(0.62, 0.62, 0.62), "cloth": Color(0.36, 0.30, 0.22),
	}
	var rim_colour: Color = rim.get(surface, rim["stone"])
	var noise := FastNoiseLite.new()
	noise.seed = hash(surface)
	noise.frequency = 0.09
	_hole_textures[surface] = _draw(64, func(p: Vector2, x: int, y: int) -> Color:
		var r := p.length() * (1.0 + 0.45 * noise.get_noise_2d(x, y))
		if r < 0.24:
			return Color(0.02, 0.02, 0.02, 1.0)
		var c := rim_colour.darkened(clampf((0.42 - r) * 3.0, 0.0, 0.8))
		c.a = clampf((0.85 - r) * 3.0, 0.0, 0.9)
		return c)
	return _hole_textures[surface]


## Renders `shade(p, x, y)` over a square image; p runs from -1 to 1.
func _draw(size: int, shade: Callable) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, shade.call(Vector2(x + 0.5, y + 0.5) / size * 2.0 - Vector2.ONE, x, y))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
