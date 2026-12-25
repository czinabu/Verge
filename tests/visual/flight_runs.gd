extends RefCounted
## `--flight-runs-only`, a mode `visual_check.gd` finds by itself: the
## practice runs in the base's flight hall (`FlightRuns`).
##
##   visual_check.tscn -- <dir> --flight-runs-only
##
## saves `flight_runs/`: `hall.png` from up by the door and `back.png` from
## the far end, `stand.png` (the panels and their board, a best on it), and
## `rings.png`, `landings.png` and `targets.png`, each run just begun, by the
## player's own eyes in the air.

const FROM := {"rings": [Vector3(0, 3.0, -4), 0.0, 0.0], "landings": [Vector3(17, 14, -27), 0.0, -0.45], "targets": [Vector3(2, 9, -10), 0.0, 0.05]}


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var dir := out_dir.path_join("flight_runs")
	DirAccess.make_dir_recursive_absolute(dir)
	Profile.persist = false
	var base := HomeBase.new()
	base.show_gear([], {"rig": "jetpack_mk1", "helmet": "visor_scav", "frame": "frame_trooper", "primary": "rifle_vanguard"})
	v.add_child(base)
	await v._settle(10)
	var runs := base.runs
	var z := runs.start_z
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 400.0
	base.add_child(cam)
	cam.make_current()
	await _look(v, base, cam, Vector3(3, 17, z + 3.0), Vector3(1, 5, z - 60.0), dir.path_join("hall.png"))
	print("DRAWN hall: %d draws" % RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	await _look(v, base, cam, Vector3(-3, 20, z - 143.0), Vector3(1, 4, z - 70.0), dir.path_join("back.png"))
	runs.bests = {"rings:jetpack": 14.3, "landings:jetpack": 31.6, "targets:jetpack": 42.8}
	runs.last = "RING RUN: 14.31 s   NEW BEST"
	runs._write()
	await _look(v, base, cam, Vector3(1.6, 1.7, z + 3.0), Vector3(3.4, 1.9, z - 1.0), dir.path_join("stand.png"))
	for run: String in FROM:
		base.player.global_position = base.to_global(Vector3(-4, 0.1, z - 1.0))
		await v._settle(2)
		runs.begin(run, base.player)
		var from: Array = FROM[run]
		cam.position = (from[0] as Vector3) + Vector3(0, 0, z)
		cam.rotation = Vector3(from[2], from[1], 0)
		for i in 8:
			await RenderingServer.frame_post_draw
		v.get_viewport().get_texture().get_image().save_png(dir.path_join(run + ".png"))
	base.queue_free()
	print("saved flight_runs")


static func _look(v: Node, base: HomeBase, cam: Camera3D, from: Vector3, to: Vector3, file: String) -> void:
	cam.look_at_from_position(base.to_global(from), base.to_global(to))
	for i in 8:
		await RenderingServer.frame_post_draw
	v.get_viewport().get_texture().get_image().save_png(file)
