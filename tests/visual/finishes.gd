extends RefCounted
## `--finishes-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --finishes-only [--tag before]` shoots the gear finishes
## on vehicles and pack props (docs/systems/gear.md, "Gear finishes") on the
## Test Range: Meridian's two race cars, a bike and a rover close up, and a
## row of the props Ashfront and Frostline set out, to compare before and
## after. Saves `<dir>/finishes/<tag>/vehicles.png` and `props.png`.

const VEHICLES := ["car_kestrel", "car_bastion", "bike_raider", "rover_warden"]
const PROPS := ["Wreck_Tank.glb", "Pipe_1.glb", "PropaneTank.glb", "GasCan.glb", "Trashcan.glb",
		"AC.glb", "Computer.glb", "Tent.glb"]
const TILE := Vector2i(480, 360)


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "now"
	var i := args.find("--tag")
	if i >= 0 and i + 1 < args.size():
		tag = args[i + 1]
	var dir := out_dir.path_join("finishes").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	vc.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	vc._armed(raid)
	for bot in raid.bots:
		bot.queue_free()
	raid.bots.clear()
	raid.player.global_position += Vector3(0, -300, 0)
	raid.player.set_physics_process(false)
	await vc._settle(10)
	var at := raid.player.global_position + Vector3(0, 500, 0)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80, 1, 80)
	deck.add_child(shape)
	var deck_mesh := MeshInstance3D.new()
	deck_mesh.mesh = BoxMesh.new()
	deck_mesh.mesh.size = Vector3(80, 1, 80)
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.36, 0.34, 0.32)
	deck_mesh.mesh.material = deck_mat
	deck.add_child(deck_mesh)
	raid.add_child(deck)
	deck.global_position = at - Vector3(0, 0.5, 0)
	var parked: Array[Node3D] = []
	for n in VEHICLES.size():
		parked.append(raid.spawn_vehicle(VEHICLES[n], at + Vector3(-12.0 + n * 8.0, 0.4, 0), 0.0))
	var props: Array[Node3D] = []
	var x := -14.0
	for file: String in PROPS:
		var size := 7.0 if file == "Wreck_Tank.glb" else 1.4
		var p := Look.prop(file, size, 0.6)
		raid.add_child(p)
		p.global_position = at + Vector3(x + size * 0.5, 0, 16)
		props.append(p)
		x += size + 1.2
	await vc._settle(60)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 40.0
	var sheet := Image.create(2 * TILE.x, VEHICLES.size() * TILE.y, false, Image.FORMAT_RGBA8)
	for row in parked.size():
		var v: Node3D = parked[row]
		var reach: float = maxf(maxf(v.body_size.z, v.body_size.y * 1.3), 2.4) * 1.1
		var focus: Vector3 = v.global_position + Vector3(0, v.seat_point.y * 0.6, 0)
		for other in parked:
			other.visible = other == v
		var sides: Array[Vector3] = [Vector3(-0.8, 0.35, -1.0), Vector3(0.9, 0.3, 0.6)]
		for c in sides.size():
			cam.global_position = focus + sides[c].normalized() * reach
			cam.look_at(focus)
			await vc._settle(2)
			await RenderingServer.frame_post_draw
			_blit(vc, sheet, c, row)
	sheet.save_png(dir.path_join("vehicles.png"))
	for other in parked:
		other.visible = false
	var props_sheet := Image.create(2 * TILE.x, 2 * TILE.y, false, Image.FORMAT_RGBA8)
	var views := [[0, 3], [4, 7]]
	for r in views.size():
		var group: Array = views[r]
		var from: Vector3 = props[group[0]].global_position
		var to: Vector3 = props[group[1]].global_position
		var focus := (from + to) * 0.5 + Vector3(0, 1.0 if r == 1 else 2.5, 0)
		var spread := from.distance_to(to)
		var sides: Array[Vector3] = [Vector3(0.2, 0.35, -1.0), Vector3(-0.3, 0.25, 1.0)]
		for c in sides.size():
			cam.global_position = focus + sides[c].normalized() * maxf(spread * 1.1, 6.0)
			cam.look_at(focus)
			await vc._settle(2)
			await RenderingServer.frame_post_draw
			_blit(vc, props_sheet, c, r)
	props_sheet.save_png(dir.path_join("props.png"))
	print("saved finishes to ", dir)
	raid.queue_free()


static func _blit(vc: Node, sheet: Image, col: int, row: int) -> void:
	var frame := vc.get_viewport().get_texture().get_image()
	var h := frame.get_height()
	var w := frame.get_width()
	var cut_w := h * TILE.x / TILE.y
	var cut := frame.get_region(Rect2i((w - cut_w) / 2, 0, cut_w, h))
	cut.resize(TILE.x, TILE.y)
	cut.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
