extends RefCounted
## `--blast-cost-only`, a mode `visual_check.gd` finds by itself: what
## explosions cost the graphics card and a frame on the Test Range. Run it
## alone on a real graphics card, on two builds, without `--fixed-fps`:
##
##   godot --path . --render-thread separate --disable-vsync --resolution
##       1920x1080 res://tests/visual_check.tscn -- <dir> --blast-cost-only
##
## Each case sets its blasts off over and over for `SECONDS`, then prints a
## "COST" line: the median and the worst tenth of the frame time and of the
## graphics card's own time, beside the same view with nothing going off.

const RangeShots := preload("res://tests/visual/range.gd")

const SECONDS := 9.0
## Each case: how many at once, how far off the camera is, seconds between.
const CASES := {
	"none, close": [0, 9.0, 3.0],
	"one rocket": [1, 9.0, 2.0],
	"four rockets": [4, 9.0, 2.0],
	"none, far": [0, 26.0, 3.0],
	"one shell": [1, 26.0, 4.0],
	"four shells": [4, 26.0, 4.0],
}


static func shoot(v: Node, _out_dir: String, _args: PackedStringArray) -> void:
	var staged := await RangeShots.stage(v)
	var raid: Raid = staged.raid
	(staged.hud as CanvasLayer).visible = false
	(staged.player as Actor).visible = false
	var shells := ShellView.new()
	shells.raid = raid
	raid.add_child(shells)
	var cam := Camera3D.new()
	cam.fov = 75.0
	raid.add_child(cam)
	cam.make_current()
	var foot := (staged.player as Actor).global_position + Vector3(0.0, 0.0, -6.0)
	var view := v.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for what: String in CASES:
		var how: Array = CASES[what]
		cam.global_position = foot + Vector3(0.0, 1.7, how[1])
		cam.look_at(foot + Vector3(0.0, 0.3 * float(how[1]), 0.0))
		# What the case before left has gone, and any first-time cost is paid.
		await v.get_tree().create_timer(1.0).timeout
		_set_off(raid, shells, what, how[0], foot)
		await v.get_tree().create_timer(3.0).timeout
		var frames: Array[float] = []
		var gpu: Array[float] = []
		var began := Time.get_ticks_usec()
		var last := began
		var next := 0.0
		while last - began < SECONDS * 1e6:
			if (last - began) / 1e6 >= next:
				next += float(how[2])
				_set_off(raid, shells, what, how[0], foot)
			await v.get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			last = now
		frames.sort()
		gpu.sort()
		print("COST %-13s frame %6.2f ms, worst tenth %6.2f, longest %6.2f | gpu %6.2f ms, worst tenth %6.2f | %d frames" % [
				what, _at(frames, 0.5), _at(frames, 0.9), frames[-1], _at(gpu, 0.5), _at(gpu, 0.9), frames.size()])
		if "shell" in what:
			await v.get_tree().create_timer(ShellView.CLOUD_LIFE).timeout
	raid.queue_free()


static func _at(sorted: Array[float], share: float) -> float:
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)]


static func _set_off(raid: Raid, shells: ShellView, what: String, count: int, foot: Vector3) -> void:
	for i in count:
		var at := foot + Vector3((i - (count - 1) * 0.5) * (7.0 if "shell" in what else 3.5), 0.1, -2.0 * (i % 2))
		if "shell" in what:
			shells._blast(at)
		else:
			ShotFx.blast(raid, at, 5.5, Color(1.0, 0.45, 0.15))
