extends SceneTree
## Dev helper: open a scene, wait a few frames, save a screenshot, quit.
## godot -s res://tools/screenshot.gd -- <scene path> <out.png> [frames] [x,y,z] [yaw_deg] [pitch_deg] [weapon]
## The optional position/yaw/pitch move the player (or its camera) before the shot.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0] if args.size() > 0 else "res://scenes/levels/test_range.tscn"
	var out := args[1] if args.size() > 1 else "user://shot.png"
	var frames := int(args[2]) if args.size() > 2 else 30
	var weapon := int(args[6]) if args.size() > 6 else -1
	change_scene_to_packed(load(scene_path))
	await process_frame
	await process_frame
	var player := current_scene.get_node_or_null("Player") as Node3D
	if player and args.size() > 3:
		var v := args[3].split_floats(",")
		player.global_position = Vector3(v[0], v[1], v[2])
	if player and args.size() > 4:
		player.rotation.y = deg_to_rad(float(args[4]))
	if player and args.size() > 5:
		(player.get_node("Head") as Node3D).rotation.x = deg_to_rad(float(args[5]))
	if player and weapon >= 0:
		player.get_node("Head/Camera3D/WeaponHolder").select_now(weapon)
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
