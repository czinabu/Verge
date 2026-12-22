extends RefCounted
## `--body-flow-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --body-flow-only [only=turn,jab] [tag=before]` films a
## body going from one pose to the next on the Test Range, from real commands:
## turning on the spot, a jab and a combo, sword blows, a kick and a dodge
## roll. Each frame of the game is saved as `<tag>/<row>/NNN.jpg`, to be
## strung into a clip (`tests/anim_bench.gd` puts numbers on the same moves).

## [row, item held ("" the fists), frames, turn (radians a second, the
## first `turn for` frames), turn for, presses {frame: flag}, move, camera]
const ROWS := [
	["turn", "rifle_carbine", 100, 3.2, 60, {}, Vector2.ZERO, Vector3(0.0, 1.1, -3.4)],
	["turn_sword", "blade_scrap", 100, 3.2, 60, {}, Vector2.ZERO, Vector3(0.0, 1.1, -3.4)],
	["jab", "", 70, 0.0, 0, {8: "primary_pressed"}, Vector2.ZERO, Vector3(-2.2, 1.0, -1.9)],
	["punches", "", 120, 0.0, 0, {8: "primary_pressed", 22: "primary_pressed", 36: "primary_pressed"}, Vector2.ZERO, Vector3(-2.2, 1.0, -1.9)],
	["sword_light", "blade_scrap", 70, 0.0, 0, {8: "primary_pressed"}, Vector2.ZERO, Vector3(2.2, 1.0, -2.2)],
	["sword_heavy", "blade_scrap", 90, 0.0, 0, {8: "tertiary_pressed"}, Vector2.ZERO, Vector3(2.2, 1.0, -2.2)],
	["kick", "rifle_carbine", 80, 0.0, 0, {8: "kick_pressed"}, Vector2.ZERO, Vector3(3.0, 0.9, -0.8)],
	["roll", "rifle_carbine", 70, 0.0, 0, {8: "dash"}, Vector2(0, 1), Vector3(3.4, 0.9, -0.6)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var names: PackedStringArray = []
	var tag := "now"
	for arg in args:
		if arg.begins_with("only="):
			names = arg.substr(5).split(",")
		elif arg.begins_with("tag="):
			tag = arg.substr(4)
	for row: Array in ROWS:
		if names.is_empty() or String(row[0]) in names:
			await _film(v, row, out_dir.path_join(tag).path_join(row[0]))


static func _film(v: Node, row: Array, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if row[1] == "" else [row[1]])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(Actor.FISTS if row[1] == "" else 0)
	p.cmd.yaw = 0.0
	p.cmd.move = row[6]
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 38.0
	RenderingServer.render_loop_enabled = false
	for i in 70:
		await v.get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in int(row[2]):
		if i < int(row[4]):
			p.cmd.yaw += float(row[3]) / 60.0
		if (row[5] as Dictionary).has(i):
			p.cmd.set(row[5][i], true)
		await v.get_tree().process_frame
		p.cmd.clear_one_shots()
		var at := p.global_position + Vector3(0, 0.9, 0)
		cam.look_at_from_position(p.global_position + (row[7] as Vector3), at)
		await RenderingServer.frame_post_draw
		var shot := v.get_viewport().get_texture().get_image()
		var h := shot.get_height()
		shot = shot.get_region(Rect2i((shot.get_width() - h) / 2, 0, h, h))
		shot.resize(540, 540)
		shot.save_jpg(dir.path_join("%03d.jpg" % i), 0.92)
	raid.queue_free()
	await v.get_tree().process_frame
	print("filmed %s" % row[0])
