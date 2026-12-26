extends RefCounted
## `--blasts-only`, a mode `visual_check.gd` finds by itself: explosions on
## the Test Range from the moment they go off until their smoke has thinned,
## through the same code a real one runs.
##
##   godot --fixed-fps 60 ... visual_check.tscn -- <dir> --blasts-only
##       [--tag before] [--what rocket,wall,arc,flak,wreck,shell] [--film]
##       [--against <tag>] [--air ashfront]
##
## saves `<dir>/blasts/<tag>/<what>_<seconds>.png` and a sheet of them all,
## `<tag>.png` (a row a blast); with `--against` the two tags' sheets one
## beside the other. `--film` saves every other frame of `FILM` seconds
## instead (`<what>_f000.jpg` on, 30 a second). `--air ashfront` stands them
## on bare ash under Ashfront's own sky, light and smoke, without its map
## (seconds, where the whole world takes a quarter of an hour in the cloud),
## and there `--what barrage` is a big gun's shell past the rim.

const RangeShots := preload("res://tests/visual/range.gd")

## Each blast: how far off the camera stands, its height and where it looks
## over the blast's foot.
const CASES := {
	"rocket": {"away": 17.0, "high": 1.7, "look": 2.6},
	"wall": {"away": 15.0, "high": 1.7, "look": 2.6},
	"arc": {"away": 15.0, "high": 1.7, "look": 2.4},
	"flak": {"away": 15.0, "high": 1.7, "look": 8.0},
	"wreck": {"away": 14.0, "high": 1.7, "look": 2.0},
	"shell": {"away": 46.0, "high": 1.7, "look": 9.0},
	"barrage": {"away": 380.0, "high": 2.0, "look": 55.0},
}
## Seconds after it goes off.
const MOMENTS := [0.05, 0.15, 0.35, 0.8, 1.6, 3.0]
const SHELL_MOMENTS := [0.05, 0.2, 0.6, 1.4, 3.5, 9.0]
const SLOW := ["shell", "barrage"]
const FILM := {"rocket": 3.2, "wall": 3.2, "arc": 2.6, "flak": 2.4, "wreck": 2.8, "shell": 4.6, "barrage": 8.0}
const TILE := Vector2i(480, 270)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var film := args.has("--film")
	var whats: Array = CASES.keys()
	if RangeShots._arg(args, "--what", "") != "":
		whats = Array(RangeShots._arg(args, "--what", "").split(",", false))
	var root := out_dir.path_join("blasts")
	DirAccess.make_dir_recursive_absolute(root.path_join(tag))
	var raid: Raid
	var foot := Vector3.ZERO
	if RangeShots._arg(args, "--air", "") == "ashfront":
		raid = _ash(v)
	else:
		whats.erase("barrage")
		var staged := await RangeShots.stage(v)
		raid = staged.raid
		(staged.hud as CanvasLayer).visible = false
		(staged.player as Actor).visible = false
		foot = (staged.player as Actor).global_position + Vector3(0.0, 0.0, -6.0)
	var shells := ShellView.new()
	shells.raid = raid
	raid.add_child(shells)
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 2000.0
	raid.add_child(cam)
	cam.make_current()
	var sheet := Image.create(TILE.x * MOMENTS.size(), TILE.y * whats.size(), false, Image.FORMAT_RGBA8)
	for row in whats.size():
		var what: String = whats[row]
		var how: Dictionary = CASES[what]
		cam.global_position = foot + Vector3(0.0, how.high, how.away)
		cam.look_at(foot + Vector3(0.0, how.look, 0.0))
		await _unseen(v, 4)
		await _set_off(v, raid, shells, what, foot)
		if film:
			for i in int(float(FILM[what]) * 30.0):
				await _unseen(v, 1)
				await RenderingServer.frame_post_draw
				v.get_viewport().get_texture().get_image().save_jpg(
						root.path_join(tag).path_join("%s_f%03d.jpg" % [what, i]), 0.93)
			await _unseen(v, 1000 if what in SLOW else 200)
			continue
		var frame := 0
		var moments: Array = SHELL_MOMENTS if what in SLOW else MOMENTS
		for col in moments.size():
			var at_frame := int(float(moments[col]) * 60.0)
			await _unseen(v, at_frame - frame - 1)
			frame = at_frame
			var path := root.path_join(tag).path_join("%s_%.2f.png" % [what, moments[col]])
			await v._shot(path)
			var image := Image.load_from_file(path)
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
		await _unseen(v, 1000 if what in SLOW else 200)
	raid.queue_free()
	if film:
		return
	sheet.save_png(root.path_join(tag + ".png"))
	print("saved ", root.path_join(tag + ".png"))
	var against := RangeShots._arg(args, "--against", "")
	if against != "" and FileAccess.file_exists(root.path_join(against + ".png")):
		var old := Image.load_from_file(root.path_join(against + ".png"))
		old.convert(Image.FORMAT_RGBA8)
		var both := Image.create(sheet.get_width(), sheet.get_height() * 2 + 12, false, Image.FORMAT_RGBA8)
		both.blit_rect(old, Rect2i(Vector2i.ZERO, old.get_size()), Vector2i.ZERO)
		both.blit_rect(sheet, Rect2i(Vector2i.ZERO, sheet.get_size()), Vector2i(0, sheet.get_height() + 12))
		both.save_png(root.path_join("%s_vs_%s.png" % [against, tag]))


## Ashfront's sky, light and air over bare ash, and nothing else of it.
class AshAir extends "res://worlds/ashfront/map.gd":
	func _ready() -> void:
		planet = PlanetTypes.get_type("ashland")
		_build_environment()
		set_process(false)
		set_physics_process(false)

	func ground_height(_x: float, _z: float) -> float:
		return 0.0


static func _ash(v: Node) -> Raid:
	var raid := Raid.new()
	raid.set_physics_process(false)
	v.add_child(raid)
	raid.add_child(AshAir.new())
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1500, 1, 1500)
	shape.shape = box
	ground.add_child(shape)
	var shown := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = Look.surface("ash")
	shown.mesh = mesh
	ground.add_child(shown)
	ground.position.y = -0.5
	raid.add_child(ground)
	return raid


## Sets one off at `foot`, and waits until it has.
static func _set_off(v: Node, raid: Raid, shells: ShellView, what: String, foot: Vector3) -> void:
	if what == "shell":
		shells._on_called(PackedVector3Array([foot]), PackedFloat32Array([0.02]))
		await _unseen(v, 2)
		return
	if what == "barrage":
		var guns: Node3D = raid.get_node_or_null("Barrage")
		if guns == null:
			guns = load("res://worlds/ashfront/barrage.gd").new()
			guns.set("rate", Vector2.ZERO)
			raid.add_child(guns)
		guns.call("land", foot)
		await _unseen(v, 1)
		return
	if what == "wreck":
		# What `Vehicle._show_damage` does as a hull gives out.
		ShotFx.wreck(raid, foot + Vector3(0.0, 0.8, 0.0), 3.0)
		await _unseen(v, 1)
		return
	if what == "flak":
		# Past someone hovering, near enough to go off by itself.
		var foe := raid.spawn_bot("FlakFoe", foot + Vector3(0.0, 8.0, 0.0), 5, false, "foe", 0, ["jetpack_mk1", "frame_trooper"])
		foe.set_physics_process(false)
		foe.protected_left = 0.0
		await _unseen(v, 20)
		var flak := HomeBase.bench_gun("launcher_flak", [])
		var shell := Gun.Round.new()
		for stat in ["airburst", "ground_mult", "splash_radius", "splash_damage"]:
			shell.set(stat, flak.get(stat))
		shell.kind = flak.projectile
		shell.color = flak.tracer_color
		flak.free()
		shell.velocity = Vector3(60.0, 0.0, 0.0)
		raid.add_child(shell)
		shell.global_position = foot + Vector3(-9.0, 10.6, 0.4)
		while is_instance_valid(shell) and not shell.is_queued_for_deletion():
			await _unseen(v, 1)
		return
	var gun: Dictionary = ItemDB.item_stats("power_arc_mortar" if what == "arc" else "power_helion")
	var shot := Gun.Round.new()
	shot.kind = gun.projectile
	shot.color = gun.tracer_color
	shot.splash_radius = gun.splash_radius
	if what == "wall":
		# Off the ground, as on a wall or a body: nothing under it to throw up.
		shot.fuse = 0.05
		shot.velocity = Vector3(3.0, 0.0, 0.0)
		raid.add_child(shot)
		shot.global_position = foot + Vector3(0.0, 4.2, 0.0)
	else:
		shot.velocity = Vector3(6.0, -14.0, -6.0)
		raid.add_child(shot)
		shot.global_position = foot - shot.velocity * 0.09
	while is_instance_valid(shot) and not shot.is_queued_for_deletion():
		await _unseen(v, 1)


## `count` frames that run but are not drawn, which is most of the time saved.
static func _unseen(v: Node, count: int) -> void:
	if count <= 0:
		return
	RenderingServer.render_loop_enabled = false
	await v._settle(count)
	RenderingServer.render_loop_enabled = true
	await v._settle(1)
