extends RefCounted
## `--reach-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --reach-only` shoots the hands at work, frame by frame:
## a heal bandaged (`Locomotion.healing`) and reaches into containers
## (`Actor.reach_mark`).


## One contact sheet per view (`reach_side.png`, `reach_front.png`): a row
## per move, left to right in time, a rifle in hand unless the row says
## otherwise, seen from the left (the off hand's side) and three quarters
## on from the front left. Rows: a heal, a crate on the ground, a bag from a stand, a bag
## on the walk, a box up on a ledge, and the crate with empty hands.
## `only=heal,bag` shoots just those rows, `weapon=blade_arc` holds another
## weapon, `armor=frame_bulwark` wears another frame, and `frames` saves
## every other tick as `reach/<row>_<view>_NN.png` instead, to be strung
## into a clip (30 a second plays them at the game's speed).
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
	(shape.shape as BoxShape3D).size = Vector3(400, 1, 400)
	floor.add_child(shape)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	(slab.mesh as BoxMesh).size = Vector3(400, 1, 400)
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
	# [row, what: "heal" or a container ("crate", "bag", "ledge"), walking,
	# empty-handed]
	var rows := [
		["heal", "heal", false, false],
		["crate", "crate", false, false],
		["bag", "bag", false, false],
		["bag_walking", "bag", true, false],
		["ledge", "ledge", false, false],
		["crate_empty_handed", "crate", false, true],
	]
	if not names.is_empty():
		rows = rows.filter(func(row: Array) -> bool: return String(row[0]) in names)
	var shots := 30 if frames else 12
	var views := ["side", "front", "quarter"] if frames else ["side", "front"]
	if frames:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join("reach"))
	var cell := Vector2i(240, 300)
	var sheets := {}
	for view: String in ["side", "front"]:
		sheets[view] = Image.create(shots * cell.x, rows.size() * cell.y, false, Image.FORMAT_RGBA8)
	var start := p.global_transform
	for row in rows.size():
		var what: String = rows[row][1]
		var walking: bool = rows[row][2]
		p.global_transform = start
		p.velocity = Vector3.ZERO
		p.cmd.move = Vector2.ZERO
		p.health.health = p.health.max_health
		p.cmd.switch_weapon = ActorCommand.HOLSTER if rows[row][3] else drawn
		await v._settle(50)
		p.cmd.switch_weapon = -1
		while p.heal_time_left > 0.0:
			await v._settle(10)
		# The weapon back in hand after a heal.
		await v._settle(40)
		var box: LootContainer = null
		if what != "heal":
			# Ahead of where the body will be when it reaches, a little
			# below the eyes' line so the look finds it.
			var ahead := 0.9 + (1.0 if walking else 0.0)
			var up := 0.8 if what == "ledge" else 0.0
			box = raid.spawn_container(["field_dressing", "field_dressing", "field_dressing"], what != "crate",
					"Cache", p.global_position + p.global_basis * Vector3(0, up, -ahead))
			if what == "ledge":
				var shelf := MeshInstance3D.new()
				shelf.mesh = BoxMesh.new()
				(shelf.mesh as BoxMesh).size = Vector3(1.4, up, 1.0)
				raid.add_child(shelf)
				shelf.global_position = box.global_position + Vector3(0, -up * 0.5, 0)
				box.set_meta("shelf", shelf)
		if walking:
			p.cmd.move = Vector2(0, 0.25)
		for i in shots:
			if i == 2:
				if what == "heal":
					p.inventory.add_item("field_dressing")
					p.health.health = p.health.max_health * 0.5
					p.cmd.heal_pressed = true
				else:
					var to := (box.global_position + Vector3(0, 0.3, 0)) - p.get_eye_position()
					p.cmd.aim_dir = to.normalized()
					p.cmd.interact_pressed = true
			for k in (2 if frames else 4):
				await v.get_tree().process_frame
				p.cmd.heal_pressed = false
				p.cmd.interact_pressed = false
				p.cmd.aim_dir = -p.global_basis.z
			for view: String in views:
				var at := p.global_position + Vector3(0, 0.85, 0)
				# From the left, the off hand's side, which does the reaching
				# with a weapon in the other; "front" is three quarters on,
				# so a crate in front hides nothing.
				var off := -p.global_basis.x if view == "side" else (-p.global_basis.x - p.global_basis.z * 1.2).normalized()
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
					cut.save_png(out_dir.path_join("reach/%s_%s_%02d.png" % [rows[row][0], view, i]))
					continue
				(sheets[view] as Image).blit_rect(cut, Rect2i(Vector2i.ZERO, cell), Vector2i(i * cell.x, row * cell.y))
		print("%s: reach mark %d" % [rows[row][0], p.reach_mark])
		p.cmd.move = Vector2.ZERO
		if box != null and is_instance_valid(box):
			if box.has_meta("shelf"):
				(box.get_meta("shelf") as Node).queue_free()
			box.queue_free()
	for view: String in ([] if frames else sheets.keys()):
		(sheets[view] as Image).save_png(out_dir.path_join("reach_%s.png" % view))
		print("saved reach_%s.png" % view)
	raid.queue_free()
