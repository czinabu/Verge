extends RefCounted
## `-- <output_dir> --first-frame-only [frames]`: the game's opening, one
## picture a drawn frame, from the start screen's Start through the change of
## scene into your home base, so a frame drawn before the view stands shows
## up (Caleb's "broken first frame" on login). Add `--write-movie` before the
## scene to Godot to keep every frame, the start screen's too. Default 40.


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var at := args.find("--first-frame-only")
	var count := 40
	if at + 1 < args.size() and args[at + 1].is_valid_int():
		count = int(args[at + 1])
	var tree := vc.get_tree()
	# The whole way in, as the game does it: the start screen, its Start, the
	# jump and the change of scene (which frees the start screen, not this).
	var start: Node = load("res://scenes/start.tscn").instantiate()
	tree.root.add_child.call_deferred(start)
	await tree.process_frame
	tree.current_scene = start
	await tree.process_frame
	start.call("_go")
	var shot := 0
	while shot < count:
		await RenderingServer.frame_post_draw
		var main := tree.current_scene
		if main == null or main == start or not main.scene_file_path.ends_with("main.tscn"):
			continue
		var cam := tree.root.get_camera_3d()
		print("frame %d camera %s" % [shot, cam.global_position if cam else Vector3.INF])
		tree.root.get_texture().get_image().save_png(out_dir.path_join("first_%02d.png" % shot))
		shot += 1
	tree.quit()
