extends RefCounted
## `--hitboxes-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --hitboxes-only [look]` shoots every enemy of the launch
## worlds (`tests/hit_roster.gd`) with its hit zones (`HitBody`) drawn over
## it: red the head, amber the body, teal the limbs, magenta a weak spot.
## One sheet a body: front, side and back down the columns, and down the
## rows standing, crouched (or lying low), aiming up, aiming down and
## walking (the poses the zones follow, then one they do not, to show how
## far a stride swings round them). Naming a look after the flag shoots
## only the bodies of that look. A contact sheet of every body standing
## comes last (`hitboxes_all.png`).

const Roster := preload("res://tests/hit_roster.gd")
const COLORS := {"head": Color(1.0, 0.15, 0.15, 0.42), "body": Color(1.0, 0.75, 0.1, 0.3),
		"limb": Color(0.1, 0.85, 0.8, 0.32), "weak": Color(1.0, 0.2, 0.95, 0.5)}
const POSES := [["stand", 0.0, 0.0, 0.0], ["crouch", 1.0, 0.0, 0.0], ["aim up", 0.0, 1.2, 0.0],
		["aim down", 0.0, -1.2, 0.0], ["walk", 0.0, 0.0, 1.0]]
const VIEWS := [["front", 0.0], ["side", PI * 0.5], ["back", PI]]
const CELL := Vector2i(480, 360)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var at := args.find("--hitboxes-only")
	var only: String = args[at + 1] if at + 1 < args.size() and not args[at + 1].begins_with("--") else ""
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("dunes"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
		bot.global_position += Vector3(0, -400, 0)
	raid.player.set_physics_process(false)
	raid.player.visible = false
	v.get_window().size = CELL
	var near := raid.player.global_position + Vector3(30, 0, 0)
	var origin := Vector3(near.x, raid.map.call("ground_height", near.x, near.z), near.z)
	# A plain floor to stand on, and even light from the camera's side.
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.42, 0.43, 0.45)
	floor_mesh.material_override = floor_mat
	raid.add_child(floor_mesh)
	floor_mesh.global_position = origin + Vector3(0, 0.01, 0)
	var cam := Camera3D.new()
	cam.fov = 35.0
	raid.add_child(cam)
	cam.current = true
	var fill := DirectionalLight3D.new()
	raid.add_child(fill)
	var standing: Array[Image] = []
	var labels: Array[String] = []
	for row: Array in Roster.ROWS:
		if only != "" and row[3] != only:
			continue
		var bot := Roster.build(row)
		if bot == null:
			print("hitboxes: no seed builds ", row[0])
			continue
		bot.set_physics_process(false)
		raid.add_child(bot)
		bot.global_position = origin
		bot.rotation = Vector3.ZERO
		var overlay := Node3D.new()
		raid.add_child(overlay)
		var size := _size(bot)
		var sheet := Image.create(CELL.x * VIEWS.size(), CELL.y * POSES.size(), false, Image.FORMAT_RGBA8)
		for p in POSES.size():
			var pose: Array = POSES[p]
			bot.crouched = pose[1] > 0.0
			bot.cmd.crouch = pose[1] > 0.0
			bot.crouch = pose[1]
			bot.cmd.pitch = pose[2]
			bot.cmd.yaw = 0.0
			bot.global_position = origin
			# Walking: a raid steps its bodies, so this one walks off ahead.
			bot.cmd.move = Vector2(0, 1) if pose[3] > 0.0 else Vector2.ZERO
			await v._settle(50)
			for c in VIEWS.size():
				var view: Array = VIEWS[c]
				var mid := bot.global_position + Vector3(0, size.y * 0.45, 0)
				var away := Basis(Vector3.UP, view[1]) * Vector3(0, 0.15, -1).normalized()
				cam.look_at_from_position(mid + away * maxf(size.x, size.y) * 2.6, mid)
				fill.global_basis = cam.global_basis
				await v._settle(1)
				# Drawn on the frame it is shot, where the body is now.
				_draw(overlay, bot)
				await RenderingServer.frame_post_draw
				var img := v.get_viewport().get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				img.resize(CELL.x, CELL.y)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(c * CELL.x, p * CELL.y))
				if p == 0 and c == 0:
					standing.append(img)
					labels.append(row[0])
		var file := "hitbox_%s.png" % str(row[0]).to_snake_case().replace(" ", "_")
		sheet.save_png(out_dir.path_join(file))
		print("saved ", out_dir.path_join(file), "  (", HitBody.key_of(bot), ", ",
				"baked" if HitBody.baked(bot) else "NOT BAKED", ")")
		bot.cmd.move = Vector2.ZERO
		overlay.queue_free()
		bot.queue_free()
		await v._settle(2)
	if standing.size() > 1:
		var cols := 6
		var rows := ceili(standing.size() / float(cols))
		var all := Image.create(CELL.x * cols / 2, CELL.y * rows / 2, false, Image.FORMAT_RGBA8)
		for i in standing.size():
			var img := standing[i]
			img.resize(CELL.x / 2, CELL.y / 2)
			all.blit_rect(img, Rect2i(Vector2i.ZERO, CELL / 2), Vector2i((i % cols) * CELL.x / 2, (i / cols) * CELL.y / 2))
		all.save_png(out_dir.path_join("hitboxes_all.png"))
		print("saved ", out_dir.path_join("hitboxes_all.png"), " ", labels)


## How big the body is, its zones standing (width and height).
static func _size(bot: Actor) -> Vector2:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for zone: Array in HitBody.zones(bot):
		for end: Vector3 in [zone[1], zone[2]]:
			lo = lo.min(end - Vector3.ONE * float(zone[3]))
			hi = hi.max(end + Vector3.ONE * float(zone[3]))
	var span := hi - lo
	return Vector2(maxf(span.x, span.z), maxf(span.y, 1.0))


## The body's zones as see-through capsules, where `HitBody` has them now.
static func _draw(overlay: Node3D, bot: Actor) -> void:
	for child in overlay.get_children():
		child.free()
	for zone: Array in HitBody.zones(bot):
		var a: Vector3 = zone[1]
		var b: Vector3 = zone[2]
		var r: float = zone[3]
		var mesh := CapsuleMesh.new()
		mesh.radius = r
		mesh.height = a.distance_to(b) + r * 2.0
		mesh.radial_segments = 16
		mesh.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.albedo_color = COLORS.get(zone[0], Color(1, 1, 1, 0.3))
		mesh.material = mat
		var shape := MeshInstance3D.new()
		shape.mesh = mesh
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		overlay.add_child(shape)
		var up := (b - a).normalized() if a.distance_to(b) > 0.001 else Vector3.UP
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		shape.global_transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
