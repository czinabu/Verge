extends RefCounted
## `--footwork-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --footwork-only` shoots the body moving on foot from real
## commands, frame by frame: the sprint (`Locomotion.choose`'s sprint clip),
## the crouched walk and stand (`Locomotion._crouch_legs_clip`) and jumps.


## One contact sheet per view (`footwork_side.png`, `footwork_front.png`): a row
## per move, left to right in time, a rifle in hand unless the row says
## otherwise, seen from the side and three quarters on from the front.
## Rows: a sprint, a sprint empty-handed, a crouched stand, a crouched walk
## ahead, aside and back, a jump from a stand and a jump on the run.
## `only=sprint,jump` shoots just those rows, `weapon=blade_arc` holds
## another weapon, `armor=frame_bulwark` wears another frame, and `frames`
## saves every other tick as `footwork/<row>_<view>_NN.png` instead, to be
## strung into a clip (30 a second plays them at the game's speed).
static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var names: PackedStringArray = []
	var frames := args.has("frames")
	var weapon := "rifle_carbine"
	var armor := "frame_trooper"
	for arg in args:
		if arg.begins_with("only="):
			names = arg.substr(5).split(",")
		elif arg.begins_with("weapon="):
			weapon = arg.substr(7)
		elif arg.begins_with("armor="):
			armor = arg.substr(6)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, [weapon, "blade_scrap", armor])
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	var p := raid.player
	p.weapons_locked = false
	var drawn := 0
	for i in p.weapons.size():
		if p.weapons[i].item_id == weapon:
			drawn = i
	p._draw_weapon(drawn)
	await v._settle(40)
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(1000, 1, 1000)
	floor.add_child(shape)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	(slab.mesh as BoxMesh).size = Vector3(1000, 1, 1000)
	floor.add_child(slab)
	raid.add_child(floor)
	floor.global_position = p.global_position + Vector3(0, 300, 0)
	p.global_position = floor.global_position + Vector3(0, 0.6, 0)
	p.velocity = Vector3.ZERO
	await v._settle(30)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 40.0
	# [row, move (x right, y ahead), sprint, crouch, jump at shot, empty-handed]
	var rows := [
		["sprint", Vector2(0, 1), true, false, -1, false],
		["sprint_empty_handed", Vector2(0, 1), true, false, -1, true],
		["crouch", Vector2.ZERO, false, true, -1, false],
		["crouch_walk", Vector2(0, 1), false, true, -1, false],
		["crouch_strafe", Vector2(-1, 0), false, true, -1, false],
		["crouch_back", Vector2(0, -1), false, true, -1, false],
		["jump", Vector2.ZERO, false, false, 1, false],
		["jump_running", Vector2(0, 1), false, false, 1, false],
	]
	if not names.is_empty():
		rows = rows.filter(func(row: Array) -> bool: return String(row[0]) in names)
	var shots := 48 if frames else 12
	var views := ["side", "front", "quarter"] if frames else ["side", "front"]
	if frames:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join("footwork"))
	var cell := Vector2i(240, 300)
	var sheets := {}
	for view: String in ["side", "front"]:
		sheets[view] = Image.create(shots * cell.x, rows.size() * cell.y, false, Image.FORMAT_RGBA8)
	var start := p.global_transform
	for row in rows.size():
		var move: Vector2 = rows[row][1]
		p.global_transform = start
		p.velocity = Vector3.ZERO
		p.cmd.move = Vector2.ZERO
		p.cmd.sprint = false
		p.cmd.crouch = false
		p.cmd.switch_weapon = ActorCommand.HOLSTER if rows[row][5] else drawn
		await v._settle(50)
		p.cmd.switch_weapon = -1
		# Up to speed (and down into the crouch) before the first shot.
		p.cmd.move = move
		p.cmd.sprint = rows[row][2]
		p.cmd.crouch = rows[row][3]
		await v._settle(40)
		for i in shots:
			if i == rows[row][4]:
				p.cmd.jump = true
				p.cmd.jump_pressed = true
			for k in (2 if frames else 5):
				await v.get_tree().process_frame
				p.cmd.jump_pressed = false
				if i > rows[row][4] + 1:
					p.cmd.jump = false
			for view: String in views:
				var at := p.global_position + Vector3(0, 0.85, 0)
				var off := p.global_basis.x if view == "side" else (-p.global_basis.x - p.global_basis.z * 1.2).normalized()
				if view == "quarter":
					off = (p.global_basis.x - p.global_basis.z * 1.2).normalized()
				cam.look_at_from_position(at + off * 6.5 + Vector3.UP * 0.6, at)
				await RenderingServer.frame_post_draw
				var frame := v.get_viewport().get_texture().get_image()
				var h := frame.get_height()
				var size := Vector2i(cell.x * h / 720, cell.y * h / 720)
				var cut := frame.get_region(Rect2i(frame.get_width() / 2 - size.x / 2, h / 2 - size.y / 2, size.x, size.y))
				cut.resize(cell.x, cell.y)
				cut.convert(Image.FORMAT_RGBA8)
				if frames:
					cut.save_png(out_dir.path_join("footwork/%s_%s_%02d.png" % [rows[row][0], view, i]))
					continue
				(sheets[view] as Image).blit_rect(cut, Rect2i(Vector2i.ZERO, cell), Vector2i(i * cell.x, row * cell.y))
		print("%s: %s" % [rows[row][0], (p.get_node("Skin") as Node).get("_current")])
		p.cmd.move = Vector2.ZERO
		p.cmd.sprint = false
		p.cmd.crouch = false
		p.cmd.jump = false
	for view: String in ([] if frames else sheets.keys()):
		(sheets[view] as Image).save_png(out_dir.path_join("footwork_%s.png" % view))
		print("saved footwork_%s.png" % view)
	raid.queue_free()
