extends Node3D
## First-person weapons: holding, aiming, shooting, reloading and switching.
## Left mouse fires, right mouse aims down the sights, R reloads, 1-4 or the
## mouse wheel switch weapons, Shift steadies the gun while aiming.
##
## The Sketchfab models come in different units and orientations, so each is
## fitted at load time: its longest axis becomes the barrel (pointing forward),
## the next longest becomes "up", and it is scaled to the real-world length.
## How each weapon behaves is in weapon_stats.gd.

const WEAPONS := [
	# name, Sketchfab folder, real length (m), barrel_flip, upside_down,
	# meshes to hide, animated arms rig (view_model.gd)
	["Karabiner 98k", "kar98k", 1.11, false, false, [], "bolt_rifle"],
	["M1 Garand", "m1_garand", 1.10, false, false, ["Object_4"], "bolt_rifle"],  # loose ammo clip
	["Thompson M1A1", "thompson_m1a1", 0.81, false, false, ["bullet_M1A1_Thompson_0"], "smg"],
	["MP 40", "mp40", 0.83, false, false, [], "smg"],
]

signal weapon_changed(name: String)
signal ammo_changed(in_magazine: int, reserve: int)
signal hit_landed(killed: bool, headshot: bool)

enum State { READY, LOWERING, RAISING, RELOADING }

## Physics layers: 2 = exact shapes for bullets, 3 = soldiers' hit zones.
const BULLET_MASK := 0b110
const RANGE := 400.0
const VIEW_LAYER := 1 << 1        # render layer of the gun, so decals skip it
const LOWER_TIME := 0.22
const STEADY_SECONDS := 4.0

## Where the gun goes when it isn't simply held: [offset (m), turn (degrees)].
const SPRINT_POSE := [Vector3(-0.03, 0.0, 0.03), Vector3(-12.0, 32.0, 12.0)]
const LOWERED_POSE := [Vector3(0.05, -0.38, 0.05), Vector3(-38.0, 12.0, 0.0)]
## How the gun gives when a reload pushes it: [speed (m/s), turning (degrees/s)].
const NUDGES := {
	"bolt_open": [Vector3(0.0, 0.0, 0.35), Vector3(18.0, -6.0, -20.0)],
	"clip_set": [Vector3(0.0, -0.10, 0.0), Vector3(-10.0, 0.0, 6.0)],
	"round_in": [Vector3(0.0, -0.28, 0.0), Vector3(-34.0, 5.0, 16.0)],
	"bolt_close": [Vector3(0.0, 0.0, -0.35), Vector3(-16.0, 6.0, 18.0)],
	"mag_out": [Vector3(0.0, -0.22, 0.0), Vector3(-26.0, 8.0, 14.0)],
	"mag_in": [Vector3(0.0, 0.34, 0.0), Vector3(40.0, -8.0, -18.0)],
}
const COCKING_POSE_RIGHT := [Vector3(-0.08, -0.01, -0.14), Vector3(6.0, 8.0, 16.0)]
const COCKING_POSE := [Vector3(0.03, -0.03, -0.12), Vector3(-4.0, -4.0, -8.0)]
const CLIP_RELOAD_POSE := [Vector3(-0.08, -0.01, -0.12), Vector3(9.0, 7.0, 14.0)]

var current := -1
var state := State.RAISING
var aim := 0.0             # 0 = from the hip, 1 = down the sights
var spread := 0.0          # current cone half-angle in degrees
var stats: Dictionary

var _models: Array[Node3D] = []
var _views: Array[Node3D] = []  # animated arms holding each weapon
var _ammo: Array[Vector2i] = []  # magazine, reserve
var _next := -1
var _timer := 0.0
var _cooldown := 0.0
var _trigger_used := false  # fires once per click unless automatic
var _reload_queued := false
var _heat := 0.0            # hip spread added by firing
var _sprint := 0.0
var _reload_pose := 0.0
var _breath := STEADY_SECONDS
var _steady := 0.0
var _time := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _look := Vector2.ZERO
var _sway := Spring.new(140.0, 15.0)
var _kick_move := Spring.new(260.0, 22.0)
var _kick_turn := Spring.new(210.0, 17.0)
var _bounce := Spring.new(120.0, 14.0)
var _effects: WeaponEffects

@onready var _player: CharacterBody3D = owner
@onready var _camera: Camera3D = get_parent()
@onready var _hip_fov: float = _camera.fov


func _ready() -> void:
	process_priority = 10  # after the arms' clips, so aiming follows this frame's pose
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
		_models.append(pivot)
		var weapon_stats: Dictionary = WeaponStats.STATS[w[1]]
		var view: Node3D = preload("res://scripts/player/view_model.gd").new()
		add_child(view)
		view.setup(w[6], pivot, w[1], weapon_stats)
		_draw_in_front(view)
		view.cue.connect(_on_cue)
		view.action_finished.connect(_on_action_finished)
		_views.append(view)
		_ammo.append(Vector2i(weapon_stats["magazine"], weapon_stats["reserve"]))
	_effects = WeaponEffects.new()
	add_child(_effects)
	_effects.setup(_camera, VIEW_LAYER)
	_show(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode - KEY_1
		if k >= 0 and k < WEAPONS.size():
			select(k)
	elif event is InputEventMouseButton and event.pressed:
		var from := _next if _next >= 0 else current
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select((from + 1) % WEAPONS.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select((from - 1 + WEAPONS.size()) % WEAPONS.size())
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look += event.relative
	if event.is_action_pressed("reload"):
		reload()


## Lowers the current weapon and brings up weapon `i`.
func select(i: int) -> void:
	if i == current and state != State.LOWERING:
		return
	_next = i
	if state != State.LOWERING:
		state = State.LOWERING
		_timer = LOWER_TIME
		_effects.play("equip")


## Skips the lowering: used at the start and by the screenshot tool.
func select_now(i: int) -> void:
	_show(i)
	state = State.READY
	_timer = 0.0


func reload() -> void:
	var a := _ammo[current]
	if state != State.READY or a.x >= stats["magazine"] or a.y <= 0:
		return
	if _view().busy:  # still working the bolt: reload right after
		_reload_queued = true
		return
	_reload_queued = false
	state = State.RELOADING
	if stats["reload"] == "clip":
		_view().play_clip_reload(stats["reload_time"])
	else:
		_view().play_magazine_reload(stats["reload_time"], a.x == 0)


func is_aiming() -> bool:
	return aim > 0.5


func wants_aim() -> bool:
	return state == State.READY and _input_active() and Input.is_action_pressed("aim")


## True while the player must not sprint (or the gun would point away).
func blocks_sprint() -> bool:
	return wants_aim() or state == State.RELOADING or (_input_active() and Input.is_action_pressed("fire"))


func _process(delta: float) -> void:
	_time += delta
	_cooldown -= delta
	_heat = move_toward(_heat, 0.0, delta * 5.0)
	_step_switching(delta)
	_step_aim(delta)
	_place_view(delta)
	_step_trigger()


# --- shooting -------------------------------------------------------------------

func _step_trigger() -> void:
	if not _input_active() or not Input.is_action_pressed("fire"):
		_trigger_used = false
		return
	if state != State.READY or _view().busy or _sprint > 0.35 or _cooldown > 0.0:
		return
	if _trigger_used and stats["mode"] != "auto":
		return
	if _ammo[current].x <= 0:
		if not _trigger_used:
			_effects.play("dry_fire")
			reload()
		_trigger_used = true
		return
	_trigger_used = true
	# Carry over the part of a frame that has passed since the shot was due, so
	# the rate of fire doesn't depend on the frame rate.
	var late := clampf(-_cooldown, 0.0, get_process_delta_time())
	_cooldown = 60.0 / stats["rpm"] - (late if stats["mode"] == "auto" else 0.0)
	_fire()


func _fire() -> void:
	var a := _ammo[current]
	a.x -= 1
	_ammo[current] = a
	ammo_changed.emit(a.x, a.y)
	var folder: String = WEAPONS[current][1]

	# From the hip bullets scatter around the crosshair; when aiming they go
	# where the sights point.
	var hip_dir := Vector3.FORWARD
	var sight_dir := _view().transform.basis * _aim_basis_now() * Vector3.FORWARD
	var dir := hip_dir.slerp(sight_dir.normalized(), aim) if aim > 0.0 else hip_dir
	var cone := deg_to_rad(spread) * sqrt(randf())
	var around := randf() * TAU
	dir = (dir.normalized() + Vector3(cos(around), sin(around), 0.0) * tan(cone)).normalized()
	_shoot_ray(_camera.global_position, (_camera.global_basis * dir).normalized())

	var muzzle: Vector3 = _view().transform * _view().weapon_pose() * (stats["muzzle"] as Vector3)
	_effects.play("shot_" + folder)
	_effects.muzzle_flash(muzzle, stats["flash"])
	if stats["mode"] == "bolt":
		_view().play_fire()
	else:
		_eject_case()
		_view().cycle_bolt(a.x == 0)
	if a.x == 0 and stats.has("empty_sound"):
		_effects.play(stats["empty_sound"], 0.05)
	_kick()


func _shoot_ray(from: Vector3, dir: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, BULLET_MASK)
	query.hit_back_faces = true
	query.exclude = [_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var body: Node3D = hit["collider"]
	var normal: Vector3 = hit["normal"]
	if normal.dot(dir) > 0.0:
		normal = -normal
	var target: Node = body.get_meta("target") if body.has_meta("target") else null
	var surface: String = body.get_meta("surface", "stone")
	_effects.impact(hit["position"], normal, surface, body)
	if target and target.has_method("take_hit"):
		var zone: String = body.get_meta("zone", "body")
		var damage: float = stats["damage"]
		if zone == "head":
			damage *= stats["headshot"]
		elif zone == "limb":
			damage *= stats["limb"]
		var result: int = target.take_hit(damage, hit["position"], dir)
		if result != 0:
			hit_landed.emit(result == 2, zone == "head")


## Muzzle climb for the camera and a shove for the gun itself.
func _kick() -> void:
	var recoil: Vector2 = stats["recoil"]
	var scale := lerpf(1.0, 0.75, aim)
	if _player.is_crouching:
		scale *= 0.75
	_player.add_recoil(recoil.x * scale * randf_range(0.85, 1.15), recoil.y * scale * randf_range(-1.0, 1.0))
	_heat = minf(_heat + recoil.x * 0.5, 2.5)
	var kick: Vector3 = stats["kick"]
	# The bolt-action clip already contains the animator's own kick.
	var share := 0.5 if stats["mode"] == "bolt" else 1.0
	share *= lerpf(1.0, 0.2 if stats["mode"] == "bolt" else 0.55, aim)
	_kick_move.velocity += Vector3(randf_range(-0.1, 0.1), 0.12, 1.0) * kick.x * share * 28.0
	_kick_turn.velocity += Vector3(kick.y, randf_range(-0.35, 0.35) * kick.y, randf_range(-1.0, 1.0) * kick.z) * share * 26.0


func _eject_case() -> void:
	var at: Vector3 = _view().transform * _view().weapon_pose() * (stats["breech"] as Vector3)
	_effects.eject_case(at, _player.velocity, stats["damage"] > 50.0)


func _on_cue(what: String) -> void:
	if state == State.RELOADING and NUDGES.has(what):
		_kick_move.velocity += NUDGES[what][0]
		_kick_turn.velocity += NUDGES[what][1]
	if what == "clip_set":
		return
	if what == "eject":
		_eject_case()
	else:
		_effects.play(what)


func _on_action_finished() -> void:
	if state != State.RELOADING:
		if _reload_queued:
			reload()
		return
	state = State.READY
	var a := _ammo[current]
	var moved := mini(stats["magazine"] - a.x, a.y)
	_ammo[current] = Vector2i(a.x + moved, a.y - moved)
	ammo_changed.emit(_ammo[current].x, _ammo[current].y)


# --- switching --------------------------------------------------------------------

func _step_switching(delta: float) -> void:
	if state != State.LOWERING and state != State.RAISING:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	if state == State.LOWERING:
		_show(_next)
	else:
		state = State.READY
		_timer = 0.0


func _show(i: int) -> void:
	_next = -1
	current = i
	stats = WeaponStats.STATS[WEAPONS[i][1]]
	for j in _views.size():
		_views[j].cancel()
		_views[j].visible = j == i
		# Hidden arms would still run their clips and hand corrections.
		_views[j].process_mode = Node.PROCESS_MODE_INHERIT if j == i else Node.PROCESS_MODE_DISABLED
	state = State.RAISING
	_timer = stats["equip_time"]
	_cooldown = 0.0
	_reload_queued = false
	_heat = 0.0
	aim = 0.0
	weapon_changed.emit(WEAPONS[i][0])
	ammo_changed.emit(_ammo[i].x, _ammo[i].y)


## 0 with the gun up, 1 with it down out of view.
func _lowered() -> float:
	if state == State.LOWERING:
		return smoothstep(0.0, 1.0, 1.0 - _timer / LOWER_TIME)
	if state == State.RAISING:
		return 1.0 - smoothstep(0.0, 1.0, 1.0 - _timer / float(stats["equip_time"]))
	return 0.0


# --- aiming and gun movement --------------------------------------------------------

func _step_aim(delta: float) -> void:
	var want := wants_aim()
	if want and aim == 0.0:
		_effects.play("aim")
	aim = move_toward(aim, 1.0 if want else 0.0, delta / float(stats["aim_time"]))
	var eased := smoothstep(0.0, 1.0, aim)
	var sprinting: bool = _player.is_sprinting
	_sprint = move_toward(_sprint, 1.0 if sprinting else 0.0, delta / 0.2)
	_camera.fov = lerpf(_hip_fov + 4.0 * smoothstep(0.0, 1.0, _sprint), stats["aim_fov"], eased)
	_player.look_scale = lerpf(1.0, tan(deg_to_rad(stats["aim_fov"]) / 2.0) / tan(deg_to_rad(_hip_fov) / 2.0), eased)
	_player.aim_slowdown = eased

	# Holding Shift while aiming holds the breath until it runs out.
	var holding := aim > 0.9 and Input.is_action_pressed("sprint") and _breath > 0.0
	_breath = move_toward(_breath, 0.0 if holding else STEADY_SECONDS, delta * (1.0 if holding else 0.7))
	_steady = move_toward(_steady, 1.0 if holding else 0.0, delta * 4.0)

	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var hip: float = stats["spread_hip"] * (0.7 if _player.is_crouching else 1.0) + speed * 0.35 + _heat
	if not _player.is_on_floor():
		hip += 3.0
	var aimed: float = stats["spread_aim"] + speed * 0.12
	spread = lerpf(hip, aimed, eased)


## Puts the arms and gun in front of the camera for this frame.
func _place_view(delta: float) -> void:
	var view := _view()
	var eased := smoothstep(0.0, 1.0, aim)
	var weight: float = stats["weight"]

	# Look sway: the gun trails behind the view and catches up.
	var trail := (_look / maxf(delta, 0.001) * 0.0045 * weight).limit_length(7.0)
	_look = Vector2.ZERO
	_sway.step(delta, Vector3(trail.y, trail.x, trail.x * 0.6))

	# Landing and stepping off things.
	var on_floor := _player.is_on_floor()
	if on_floor and not _was_on_floor:
		_bounce.velocity.y -= clampf(_fall_speed, 0.0, 8.0) * 0.11
	_was_on_floor = on_floor
	_fall_speed = -_player.velocity.y
	var air := 0.0 if on_floor else clampf(-_player.velocity.y * 0.006, -0.02, 0.03)
	_bounce.step(delta, Vector3(0, air, 0))
	_kick_move.step(delta)
	_kick_turn.step(delta)

	var local_velocity := _player.global_basis.inverse() * _player.velocity
	var speed := Vector2(local_velocity.x, local_velocity.z).length()

	var move := Vector3.ZERO
	var turn := Vector3.ZERO  # degrees
	var loose := lerpf(1.0, 0.16, eased)  # how freely the gun moves about
	turn += _sway.value * loose
	turn.z += -local_velocity.x * 0.7 * loose
	move.x += -local_velocity.x * 0.0025 * loose
	move += _bounce.value * lerpf(1.0, 0.35, eased)
	# The clips breathe and walk for the hip; aimed, they are cancelled, so add
	# a slow drift and a small step motion here.
	var drift := lerpf(1.0, 0.12, _steady) * (0.6 if _player.is_crouching else 1.0)
	turn += Vector3(sin(_time * 1.35) * 0.13, sin(_time * 0.83) * 0.11, 0.0) * eased * drift
	var stride := _time * 9.0
	turn += Vector3(absf(sin(stride)) * 0.10, sin(stride) * 0.10, sin(stride) * 0.25) * eased * clampf(speed / 2.0, 0.0, 1.0)
	move += _kick_move.value
	turn += _kick_turn.value

	var running := smoothstep(0.0, 1.0, _sprint)
	if running > 0.0:
		var run := _time * 11.0
		move += (SPRINT_POSE[0] + Vector3(sin(run) * 0.018, -absf(cos(run)) * 0.016, 0)) * running
		turn += (SPRINT_POSE[1] + Vector3(cos(run * 2.0) * 1.2, sin(run) * 2.5, sin(run) * 1.5)) * running
	view.hold.aim = eased
	view.walk_speed_scale = clampf(speed / 4.0, 0.6, 1.5)

	var reloading: bool = state == State.RELOADING and stats["reload"] == "clip" and not view.reload_is_settling()
	# Working the bolt from the hip turns the rifle a little the same way.
	var bolting: bool = stats["mode"] == "bolt" and view.busy and state == State.READY
	_reload_pose = move_toward(_reload_pose, 1.0 if reloading else (0.45 if bolting else 0.0), delta / 0.3)
	var opened := smoothstep(0.0, 1.0, _reload_pose) * (1.0 if state == State.RELOADING else 1.0 - eased)
	move += CLIP_RELOAD_POSE[0] * opened
	turn += CLIP_RELOAD_POSE[1] * opened
	move += COCKING_POSE[0] * view.hold.left_cocking
	turn += COCKING_POSE[1] * view.hold.left_cocking
	move += COCKING_POSE_RIGHT[0] * view.hold.right_cocking
	turn += COCKING_POSE_RIGHT[1] * view.hold.right_cocking

	var lowered := _lowered()
	move += LOWERED_POSE[0] * lowered
	turn += LOWERED_POSE[1] * lowered

	# From the hip the arms rig is used as animated; aiming moves it so the
	# sight line runs straight out of the camera.
	var sights: Transform3D = (view.aim_reference() * _sight_frame()).affine_inverse()
	var base := Transform3D.IDENTITY.interpolate_with(sights, eased)
	# Dip slightly on the way up, instead of sliding in a straight line.
	base.origin.y -= sin(eased * PI) * 0.012
	# The gun turns around the shoulder at the hip and around the eye when aimed.
	var hinge := Vector3(0.12, -0.16, -0.12).lerp(Vector3(0.0, -0.02, 0.0), eased)
	var basis := Basis.from_euler(turn * (PI / 180.0))
	view.transform = Transform3D(basis, hinge - basis * hinge + move) * base


## The eye behind the sights, in the weapon pivot's space: -Z runs through the
## rear sight to the tip of the front sight.
func _sight_frame() -> Transform3D:
	var rear: Vector3 = stats["rear_sight"]
	var dir := ((stats["front_sight"] as Vector3) - rear).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), rear - dir * float(stats["eye_relief"]))


func _aim_basis_now() -> Basis:
	return _view().aim_reference().basis.orthonormalized() * _sight_frame().basis


func _view() -> Node3D:
	return _views[current]


func _input_active() -> bool:
	return _player.has_control and not _player.capturing_click


## Keeps the gun from poking through walls you stand against: its depth is
## squeezed toward the camera when compared with the world.
func _draw_in_front(view: Node3D) -> void:
	var done := {}
	for node in view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.layers = VIEW_LAYER
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			if not done.has(mat):
				var copy := mat.duplicate() as BaseMaterial3D
				copy.use_z_clip_scale = true
				copy.z_clip_scale = 0.25
				done[mat] = copy
			if mi.material_override:
				mi.material_override = done[mat]
			else:
				mi.set_surface_override_material(i, done[mat])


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
