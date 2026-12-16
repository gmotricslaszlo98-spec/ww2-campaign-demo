extends SceneTree
## Dev helper: open a scene, wait a few frames, save a screenshot, quit.
## godot -s res://tools/screenshot.gd -- <scene path> <out.png> [frames]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0] if args.size() > 0 else "res://scenes/levels/test_range.tscn"
	var out := args[1] if args.size() > 1 else "user://shot.png"
	var frames := int(args[2]) if args.size() > 2 else 30
	change_scene_to_packed(load(scene_path))
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
