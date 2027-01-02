extends SceneTree
## Plays the test village without a screen and checks the shooting rules:
## godot --headless --fixed-fps 60 -s res://tools/test_shooting.gd
## Exits with code 1 if anything fails.

var failed := 0


func check(what: String, ok: bool, detail := "") -> void:
	print(("ok    " if ok else "FAIL  "), what, "" if detail == "" else "  (%s)" % detail)
	if not ok:
		failed += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


## The furthest that hand's fingertip `finger` (4 = thumb) gets from the place `where` gives (weapon
## space; null = not now) in the next `n` frames. INF if it never gave one.
func furthest(view: Node3D, side: String, finger: int, where: Callable, n: int) -> float:
	var got := [-1.0]
	var look := func() -> void:
		var at: Variant = where.call(view)
		if at == null:
			return
		var skel: Skeleton3D = view._skel
		var weapon: Transform3D = skel.get_bone_global_pose(view._weapon_bone) * view._mount.transform
		var tip := skel.get_bone_global_pose(view.hold.get(side)["ends"][finger]).origin
		got[0] = maxf(got[0], (weapon.affine_inverse() * tip).distance_to(at))
	view.contact.modification_processed.connect(look)
	await frames(n)
	view.contact.modification_processed.disconnect(look)
	return got[0] if got[0] >= 0.0 else INF


func _init() -> void:
	seed(1)
	change_scene_to_file("res://scenes/levels/test_range.tscn")
	await frames(5)
	var player := current_scene.get_node("Player")
	var guns: Node3D = player.weapons

	# Semi-automatic: one shot per click; automatic: keeps firing at its rate.
	guns.select_now(1)
	Input.action_press("fire")
	await frames(60)
	Input.action_release("fire")
	check("Garand fires once per click", guns._ammo[1].x == 7)
	guns.select_now(3)
	await frames(2)
	Input.action_press("fire")
	await frames(120)
	Input.action_release("fire")
	check("MP 40 fires about 500 rounds a minute", absi(32 - guns._ammo[3].x - 17) <= 1, "%d in 2 s" % (32 - guns._ammo[3].x))

	# Bolt action: a second click does nothing until the bolt is closed, and a
	# reload asked for meanwhile happens afterwards.
	guns.select_now(0)
	await frames(2)
	for i in 4:
		Input.action_press("fire")
		await frames(3)
		Input.action_release("fire")
		await frames(3)
	check("Kar98k waits for the bolt", guns._ammo[0].x == 4)
	guns.reload()
	await frames(110)
	check("reload waits for the bolt", guns.state == guns.State.RELOADING)
	await frames(200)
	check("reload tops up from the reserve", guns._ammo[0] == Vector2i(5, 59), str(guns._ammo[0]))

	# Empty: dry click starts a reload; switching away cancels it.
	guns._ammo[2] = Vector2i(0, 40)
	guns.select_now(2)
	await frames(2)
	Input.action_press("fire")
	await frames(5)
	Input.action_release("fire")
	check("empty gun starts reloading", guns.state == guns.State.RELOADING)
	guns.select(1)
	await frames(80)
	check("switching cancels the reload", guns.current == 1 and guns.state == guns.State.READY and guns._ammo[2].x == 0)

	# Hands stay on what they move: the furthest a fingertip gets from it while they do.
	guns.select_now(0)
	guns._ammo[0] = Vector2i(5, 60)
	await frames(30)
	guns._fire()
	var far := await furthest(guns._views[0], "right", 4, func(v: Node3D) -> Variant:
		return v._bolt.transform * v._handle if v._clip_reload._during(v._anim.current_animation_position, "handle", "opened") else null, 90)
	check("the hand works the Kar98k's bolt handle", far < 0.035, "%.0f mm" % (far * 1000))
	for w in 2:
		guns.select_now(w)
		guns._ammo[w] = Vector2i(1, 60)
		await frames(30)
		guns.reload()
		far = await furthest(guns._views[w], "right", 4, func(v: Node3D) -> Variant:
			var clip: ClipReload = v._clip_reload
			var held: bool = clip.visible and v._reload_at < clip._when["guide"]
			return clip.transform * Vector3(0, clip._height, 0.014) if held else null, 200)
		check("%s clip is carried in the hand" % guns.WEAPONS[w][0], far < 0.02, "%.0f mm" % (far * 1000))
	for w in [2, 3]:
		guns.select_now(w)
		guns._ammo[w] = Vector2i(1, 60)
		await frames(30)
		guns.reload()
		far = await furthest(guns._views[w], "left", 1, func(v: Node3D) -> Variant:
			var out: bool = v._magazine.position.length() > 0.02
			return v._magazine.transform * (guns.stats["magazine_foot"] + Vector3(0, 0.06, 0)) if out else null, 190)
		check("%s magazine is carried in the hand" % guns.WEAPONS[w][0], far < 0.07, "%.0f mm" % (far * 1000))

	# A submachine gun's bolt stays forward when it runs empty, and the reload
	# then ends with cocking it; with rounds left it is back already.
	for w in [2, 3]:
		var gun: String = guns.WEAPONS[w][0]
		var full: int = WeaponStats.STATS[guns.WEAPONS[w][1]]["magazine"]
		guns.select_now(w)
		guns._ammo[w] = Vector2i(2, 200)
		await frames(30)
		var smg: Node3D = guns._views[w]
		var travel: float = guns.stats["open_bolt_travel"]
		var bolt_back := func() -> float: return smg._open_bolt.position.z + smg._open_bolt_modelled * travel
		guns._fire()
		await frames(20)
		check("%s is ready with its bolt back" % gun, absf(bolt_back.call() - travel) < 0.001)
		guns._fire()
		await frames(20)
		check("empty %s has its bolt forward" % gun, absf(bolt_back.call()) < 0.001)
		guns.reload()
		far = await furthest(smg, guns.stats["cocking_hand"], 1, func(v: Node3D) -> Variant:
			var at: float = v._cocking_reload.pulled
			return guns.stats["cocking_handle"] + Vector3(0, 0, bolt_back.call()) if at > 0.01 and at < 0.99 else null, 200)
		check("the hand draws the %s's handle" % gun, far < 0.035, "%.0f mm" % (far * 1000))
		await frames(40)
		check("%s is cocked and loaded" % gun, guns._ammo[w].x == full and absf(bolt_back.call() - travel) < 0.001)
		guns._ammo[w].x = 5
		guns.reload()
		await frames(180)
		check("%s with rounds left isn't cocked" % gun, guns._ammo[w].x == full and smg._waited == 0.0)
		guns._ammo[w].x = 0
		guns.reload()
		var cocking := await strain(smg, guns.stats["cocking_hand"], 230)
		check("cocking the %s is easy on the wrist and smooth" % gun, cocking.x < 65.0 and cocking.y < 0.03, "%.0f degrees, %.0f mm" % [cocking.x, cocking.y * 1000])

	# No reload bends the wrist further than a wrist goes, or jerks the hand.
	for w in 4:
		guns.select_now(w)
		guns._ammo[w] = Vector2i(1, 60)
		await frames(30)
		guns.reload()
		var worst := await strain(guns._views[w], "left" if w >= 2 else "right", 190)
		check("%s reload is easy on the wrist" % guns.WEAPONS[w][0], worst.x < 65.0, "%.0f degrees" % worst.x)
		check("%s reload moves smoothly" % guns.WEAPONS[w][0], worst.y < 0.03, "%.0f mm more in one frame" % (worst.y * 1000))

	# The Garand's bolt stays open after the last round, also if a reload is
	# broken off, and closes on a fresh clip.
	guns.select_now(1)
	guns._ammo[1] = Vector2i(1, 60)
	guns._fire()
	await frames(20)
	check("empty Garand stays open", guns._views[1]._slide == 1.0)
	guns.reload()
	await frames(200)
	check("loaded Garand is closed", guns._views[1]._slide == 0.0 and guns._ammo[1].x == 8)
	guns._ammo[1].x = 5
	guns.reload()
	await frames(60)
	guns._views[1].cancel()
	guns.state = guns.State.READY
	await frames(10)
	check("Garand closes when a reload is broken off", guns._views[1]._slide == 0.0)

	# Aimed shots land where the sights point: the middle of the view.
	for w in 4:
		guns.select_now(w)
		player.global_position = Vector3(2.4, 0.05, 20)
		player.rotation.y = 0.0
		player.head.rotation.x = 0.0
		player.velocity = Vector3.ZERO
		Input.action_press("aim")
		await frames(60)
		var dir: Vector3 = guns._view().transform.basis * guns._aim_basis_now() * Vector3.FORWARD
		var off := rad_to_deg(dir.angle_to(Vector3.FORWARD))
		check("%s sights are on the crosshair" % guns.WEAPONS[w][0], off < 0.35, "%.2f degrees" % off)
		Input.action_release("aim")
		await frames(30)

	# Soldiers: wounded, killed, then back.
	var soldier: SoldierTarget = current_scene.find_children("*", "SoldierTarget", true, false)[0]
	guns.select_now(1)
	player.global_position = soldier.global_position + Vector3(0, 0.05, 6)
	player.rotation.y = 0.0
	await frames(5)
	var chest := soldier.global_position + Vector3(0, 1.25, 0)
	guns._shoot_ray(player.camera.global_position, player.camera.global_position.direction_to(chest))
	check("a chest hit wounds", soldier.alive and soldier.health < 100.0, "health %d" % soldier.health)
	var head := soldier.global_position + Vector3(0, 1.68, 0)
	guns._shoot_ray(player.camera.global_position, player.camera.global_position.direction_to(head))
	check("a head hit kills", not soldier.alive)
	await frames(60 * 14)
	check("he is replaced later", soldier.alive and soldier.health == 100.0)

	# Bullets meet the house front itself, not the box around the model.
	var query := PhysicsRayQueryParameters3D.create(Vector3(0, 1.6, 12), Vector3(-30, 1.6, 12), guns.BULLET_MASK)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	check("houses stop bullets", not hit.is_empty() and hit["position"].x < -4.0, str(hit.get("position")))

	for w in guns.WEAPONS:
		var takes: AudioStream = guns._effects._stream("shot_" + w[1])
		check("%s has gunshot recordings" % w[0], takes is AudioStreamRandomizer and takes.streams_count >= 2)

	print("%d failed" % failed)
	quit(1 if failed else 0)


## The most a hand's wrist bends (degrees) during the next frames, and the most
## the hand's step from one frame to the next changes (metres), seen from the gun.
func strain(view: Node3D, side: String, count: int) -> Vector2:
	var arm: Dictionary = view.hold.get(side)
	var skel: Skeleton3D = view._skel
	var seen: Array = [0.0, []]
	var look := func() -> void:
		if not view.busy:
			return
		var hand := skel.get_bone_global_pose(arm["hand"])
		var fore := skel.get_bone_global_pose(arm["fore"]).origin
		var knuckles: Array = arm["knuckles"]
		var along: Vector3 = hand.basis * ((knuckles[1] + knuckles[2]) / 2.0)
		seen[0] = maxf(seen[0], rad_to_deg((hand.origin - fore).angle_to(along)))
		var weapon: Transform3D = skel.get_bone_global_pose(view._weapon_bone) * view._mount.transform
		seen[1].append(weapon.affine_inverse() * hand.origin)
	view.contact.modification_processed.connect(look)
	await frames(count)
	view.contact.modification_processed.disconnect(look)
	var jerk := 0.0
	var at: Array = seen[1]
	for i in range(2, at.size()):
		jerk = maxf(jerk, ((at[i] - at[i - 1]) - (at[i - 1] - at[i - 2])).length())
	return Vector2(seen[0], jerk)
