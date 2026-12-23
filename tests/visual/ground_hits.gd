extends RefCounted
## `--ground-hits-only`, a mode `visual_check.gd` finds by itself: a round
## striking each kind of ground (`StruckGround.KINDS`), on a floor and on a
## wall of it, a moment after, a little later and once only the hole is left.
##
##   visual_check.tscn -- <dir> --ground-hits-only [--tag before]
##       [--fx rifle] [--kinds snow,metal] [--against <tag>] [--light night]
##
## saves `<dir>/ground_hits/<tag>/<kind>_<moment>.png` and a sheet of them
## all, `<tag>.png` (a row a kind); with `--against` the two tags' sheets
## one over the other.

const RangeShots := preload("res://tests/visual/range.gd")

## Each kind's slab: the surface it is drawn in, or a plain colour.
const SLABS := {"hard": "concrete", "dirt": "ash", "snow": Color(0.84, 0.87, 0.92), "soft": Color(0.82, 0.61, 0.4),
		"wood": "wood", "metal": "metal", "ice": "ice"}
## Frames after the round lands.
const MOMENTS := {"hit": 5, "dust": 16, "hole": 100}
const TILE := Vector2i(480, 270)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var fx := RangeShots._arg(args, "--fx", "rifle")
	var kinds: Array = SLABS.keys()
	if RangeShots._arg(args, "--kinds", "") != "":
		kinds = Array(RangeShots._arg(args, "--kinds", "").split(",", false))
	var root := out_dir.path_join("ground_hits")
	DirAccess.make_dir_recursive_absolute(root.path_join(tag))
	var stage := Node3D.new()
	v.add_child(stage)
	var light := {"sun_angles": Vector3(-42, 35, 0), "fog_density": 0.0008}
	if RangeShots._arg(args, "--light", "") == "night":
		light.merge({"sun_energy": 0.12, "ambient_energy": 0.25, "sky_energy": 0.05})
	Look.atmosphere(stage, light)
	var cam := Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	cam.make_current()
	var sheet := Image.create(TILE.x * MOMENTS.size(), TILE.y * kinds.size(), false, Image.FORMAT_RGBA8)
	for row in kinds.size():
		var kind: String = kinds[row]
		var at := Vector3(row * 12.0, 0.0, 0.0)
		var ground := _slab(stage, kind, Vector3(8, 0.5, 8), at - Vector3(0, 0.25, 0))
		var wall := _slab(stage, kind, Vector3(1.6, 1.6, 0.3), at + Vector3(0.95, 0.8, -0.6))
		cam.position = at + Vector3(0.0, 1.2, 1.9)
		cam.look_at(at + Vector3(0.15, 0.42, -0.3))
		await _unseen(v, 4)
		# From the shooter's side, down onto the floor and level at the wall.
		_hit(stage, fx, at + Vector3(-0.55, 0.0, 0.1), Vector3.UP, Vector3(-0.1, -0.35, -1.0).normalized(), ground)
		_hit(stage, fx, at + Vector3(0.7, 0.75, -0.45), Vector3.BACK, Vector3(0.15, -0.05, -1.0).normalized(), wall)
		var frame := 0
		for col in MOMENTS.size():
			var moment: String = MOMENTS.keys()[col]
			await _unseen(v, int(MOMENTS[moment]) - frame - 1)
			frame = int(MOMENTS[moment])
			var path := root.path_join(tag).path_join("%s_%s.png" % [kind, moment])
			await v._shot(path)
			var image := Image.load_from_file(path)
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
	sheet.save_png(root.path_join(tag + ".png"))
	print("saved ", root.path_join(tag + ".png"))
	stage.queue_free()
	var against := RangeShots._arg(args, "--against", "")
	if against != "" and FileAccess.file_exists(root.path_join(against + ".png")):
		var old := Image.load_from_file(root.path_join(against + ".png"))
		old.convert(Image.FORMAT_RGBA8)
		var both := Image.create(sheet.get_width() * 2 + 12, sheet.get_height(), false, Image.FORMAT_RGBA8)
		both.blit_rect(old, Rect2i(Vector2i.ZERO, old.get_size()), Vector2i.ZERO)
		both.blit_rect(sheet, Rect2i(Vector2i.ZERO, sheet.get_size()), Vector2i(sheet.get_width() + 12, 0))
		both.save_png(root.path_join("%s_vs_%s.png" % [against, tag]))


## `count` frames that run but are not drawn, which is most of the time saved.
static func _unseen(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(count)
	RenderingServer.render_loop_enabled = true
	await v._settle(1)


static func _hit(stage: Node3D, fx: String, at: Vector3, normal: Vector3, along: Vector3, struck: Node3D) -> void:
	ShotFx.impact(stage, fx, at, normal, false, Color(1.0, 0.85, 0.4), "", along, struck)


static func _slab(stage: Node3D, kind: String, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	if SLABS[kind] is String:
		box.material = Look.surface(SLABS[kind])
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SLABS[kind]
		mat.roughness = 0.95
		box.material = mat
		body.set_meta("struck", kind)
	mesh.mesh = box
	body.add_child(mesh)
	stage.add_child(body)
	return body
