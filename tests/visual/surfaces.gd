extends RefCounted
## `--surfaces-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --surfaces-only [--tag before]` shoots the built world
## surfaces (`Look.surface`: concrete, metal, panels, brick, asphalt) on the
## Test Range, each as a wall with a block in front, close and from a few
## metres, to compare their textures before and after. Saves
## `<dir>/surfaces/<tag>/surfaces.png`, one row a surface.

const KINDS := ["concrete", "metal", "panels", "brick", "asphalt"]
const TILE := Vector2i(480, 300)


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "now"
	var i := args.find("--tag")
	if i >= 0 and i + 1 < args.size():
		tag = args[i + 1]
	var dir := out_dir.path_join("surfaces").path_join(tag)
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
	var at := raid.player.global_position + Vector3(0, 600, 0)
	var spots: Array[Vector3] = []
	for k in KINDS.size():
		var mat: Material = Look.surface(KINDS[k], {"grime": 0.4})
		var base := at + Vector3(k * 20.0, 0, 0)
		spots.append(base)
		var floor_box := _box(Vector3(14, 0.4, 10), mat)
		raid.add_child(floor_box)
		floor_box.global_position = base + Vector3(0, -0.2, 2)
		var wall := _box(Vector3(10, 5, 0.6), mat)
		raid.add_child(wall)
		wall.global_position = base + Vector3(0, 2.5, -2)
		var block := _box(Vector3(1.6, 1.2, 1.2), mat)
		raid.add_child(block)
		block.global_position = base + Vector3(1.5, 0.6, 0.5)
	await vc._settle(30)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 60.0
	var sheet := Image.create(2 * TILE.x, KINDS.size() * TILE.y, false, Image.FORMAT_RGBA8)
	for row in spots.size():
		var base: Vector3 = spots[row]
		var views := [[Vector3(-0.6, 1.6, 1.8), Vector3(0.6, 1.2, -1.7)], [Vector3(-4.0, 2.2, 7.5), Vector3(0.5, 1.4, -1.5)]]
		for c in views.size():
			cam.global_position = base + (views[c][0] as Vector3)
			cam.look_at(base + (views[c][1] as Vector3))
			await vc._settle(2)
			await RenderingServer.frame_post_draw
			var frame := vc.get_viewport().get_texture().get_image()
			var h := frame.get_height()
			var w := frame.get_width()
			var cut_w := h * TILE.x / TILE.y
			var cut := frame.get_region(Rect2i((w - cut_w) / 2, 0, cut_w, h))
			cut.resize(TILE.x, TILE.y)
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, TILE), Vector2i(c * TILE.x, row * TILE.y))
	sheet.save_png(dir.path_join("surfaces.png"))
	print("saved surfaces to ", dir)
	raid.queue_free()


static func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	return node
