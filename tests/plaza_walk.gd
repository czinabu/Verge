extends RefCounted
## Optional frame_bench route. Unlike the timing tour this moves through
## the real controller, starting wherever the player joined the spawn ring.


static func walk(main: Node, folder: String, third: bool) -> bool:
	var raid: Raid = main.raid
	var controller: PlayerController = main.controller
	var player := raid.player
	var tree := main.get_tree()
	var view := "third" if third else "first"
	if folder.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Pass a writable screenshot folder after --walk-plaza")
		return false
	var start := Vector2(player.position.x, player.position.z)
	var angle := Vector2.DOWN.angle_to(start)
	var steps := ceili(absf(angle) / (PI / 6.0))
	var path: Array[Vector2] = []
	for i in steps:
		path.append(Vector2.DOWN.rotated(angle * (steps - i - 1) / steps) * 9.6)
	var bays: Array = raid.map.gate_bays()
	var gate: Vector3 = bays[0].at
	var route := {
		"plaza": Vector2(2.6, 29), "market": Vector2(2.6, 74),
		"return": Vector2(3, 30), "east": Vector2(10, 9),
		"spire": Vector2(10, -8), "north": Vector2(3, -26),
		"lane": Vector2(0, -27),
		"boulevard": Vector2(0, -45),
		"fountain": Vector2(6.2, -96), "bypass": Vector2(6.2, -106),
		"terrace": Vector2(0, -154), "preview": Vector2(gate.x, gate.z + 13),
		"console": Vector2(gate.x + 7.6, gate.z + 6.5),
	}
	for point: Vector2 in route.values():
		path.append(point)
	print("Walk ", view, " from ", start)
	# toggle_view starts a spring transition. Wait for the camera to move
	# before testing its physical distance from the player.
	for frame in 60:
		if controller.is_third_person() == third:
			break
		await tree.process_frame
	for target in path:
		var best := INF
		var stalled := 0
		Input.action_press("move_forward")
		while true:
			await tree.physics_frame
			var offset := target - Vector2(player.position.x, player.position.z)
			var gap := offset.length()
			if gap < 0.36:
				break
			controller.yaw = atan2(-offset.x, -offset.y)
			controller.pitch = -0.04
			if gap < best - 0.05:
				best = gap
				stalled = 0
			stalled += 1
			if stalled > 120 or player.position.y < -1:
				Input.action_release("move_forward")
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					main.get_viewport().get_texture().get_image().save_png(folder.path_join(view + "_stop.png"))
				push_error("Walk %s stopped at %s heading to %s" % [view, player.position, target])
				return false
		Input.action_release("move_forward")
		var label: Variant = route.find_key(target)
		if label == null:
			continue
		print("Walk ", view, " reached ", label, " at ", player.position)
		if label in ["plaza", "market", "spire", "terrace", "preview", "console"]:
			if label in ["preview", "console", "plaza"]:
				controller.yaw = 0.0
				controller.pitch = {"preview": 0.19, "console": -0.28, "plaza": 0.12}[label]
			for frame in 12:
				await tree.process_frame
			if controller.is_third_person() != third:
				push_error("Wrong camera at %s in the %s person walk" % [label, view])
				return false
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var file := folder.path_join("%s_%s.png" % [view, label])
				if main.get_viewport().get_texture().get_image().save_png(file) != OK:
					return false
	return true
