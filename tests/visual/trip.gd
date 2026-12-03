extends RefCounted
## `-- <output_dir> --trip-only`, a mode `visual_check.gd` finds by itself.
## The real trip out of your base to the Concourse, as the door does it
## (`Main.head_out`: a server of your own started and joined, the lane
## between worlds over the trip, the Concourse built and dressed under it,
## the lane clearing onto it). Every frame is timed from the step into the
## door until the lane is gone and the decoration is done, so a stall shows
## wherever it lands: under the lane (the lane stops moving) or after it.
## Prints the worst frames with what was going on, and writes `trip.json`.
## Add `--trips N` (default 2: the first is cold) to go out and home again.
## The server started runs the plaza and one world, so a slow computer is
## not timed starting every world; `--full-server` goes through the door
## itself, with the whole server.
## Your server starts in the background while you are home
## (`Main._warm_server`), so the bench stands in the base `--home-wait`
## seconds (default 20) before each trip out, as a player would; `--cold`
## turns that off and times a trip that starts the server too.
## `--to <world id>` goes on from the Concourse through that world's gate,
## timed the same way (one trip per run then: a world has no door home).
## Uses accounts of its own (`user://trip_bench_accounts`) and never saves
## the profile (`visual_check` turns `Profile.persist` off).

const ACCOUNTS := "user://trip_bench_accounts"
const PORT := 24981
## Frames longer than this are listed.
const LONG_MS := 50.0


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	# Long build steps and dressings name themselves (`Look.report_slow`).
	Look.report_slow = true
	var trips := 2
	var at := args.find("--trips")
	if at >= 0 and at + 1 < args.size() and args[at + 1].is_valid_int():
		trips = int(args[at + 1])
	var full_server := "--full-server" in args
	var to_world := ""
	if args.find("--to") >= 0 and args.find("--to") + 1 < args.size():
		to_world = args[args.find("--to") + 1]
	var tree := vc.get_tree()
	_wipe(ACCOUNTS)
	Profile.reset()
	Profile.home_server = ""
	Profile.player_name = "Bench"
	Profile.welcome_granted = true
	# The new player's tour would keep the gates shut (`Main._tour_refuses`).
	Profile.onboarding = preload("res://core/progression/onboarding.gd").finished()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.host_port = PORT
	main.host_args = PackedStringArray(["--accounts", ACCOUNTS, "--bots", "0"])
	var cold := "--cold" in args
	main.warm_server = not cold
	if not full_server:
		main.warm_world = Worlds.raid_worlds()[0].id
	var home_wait := 20.0
	if args.find("--home-wait") >= 0 and args.find("--home-wait") + 1 < args.size():
		home_wait = float(args[args.find("--home-wait") + 1])
	vc.add_child(main)
	var first := Stamp.new()
	first.process_priority = -100000
	first.process_physics_priority = -100000
	vc.add_child(first)
	var last_stamp := Stamp.new()
	last_stamp.process_priority = 100000
	last_stamp.process_physics_priority = 100000
	vc.add_child(last_stamp)
	var marks := Marks.new()
	tree.physics_frame.connect(marks.on_physics)
	RenderingServer.frame_pre_draw.connect(marks.on_pre_draw)
	RenderingServer.frame_post_draw.connect(marks.on_post_draw)
	tree.node_added.connect(marks.on_node_added)
	for i in 60:
		await tree.process_frame
	var out := {}
	# The drawing's own cost, on the processor and on the graphics card.
	var view := vc.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for trip in trips:
		if main.base == null:
			print("trip %d: not at home, so it cannot head out" % (trip + 1))
			break
		if not cold:
			# Home a while first, the server starting in the background.
			var home_from := Time.get_ticks_msec()
			while Time.get_ticks_msec() - home_from < int(home_wait * 1000.0):
				await tree.process_frame
		var label := "trip_%d" % (trip + 1)
		var go := func() -> void:
			if full_server:
				main.base.leave_requested.emit()
			else:
				# `Main.head_out` with a server that runs the plaza and one world.
				main._show_travel("Heading out to %s..." % main._outside_name(), Worlds.social_world())
				main._arrive_from = "home"
				main.host_and_join(Worlds.raid_worlds()[0].id)
		var result := await _leg(vc, main, out_dir, out, label, Worlds.social_world().id, go, marks, first, last_stamp, view)
		var arrived_at: float = result.world_standing_ms
		var status: String = result.status
		if arrived_at < 0.0:
			print("trip %d never reached the Concourse (%s)" % [trip + 1, status])
			break
		# On through a gate to a world (`--to <world id>`), as a player
		# walks into it: its way in, the lane, the world built under it.
		if to_world != "":
			for i in 120:
				await tree.process_frame
			var through := func() -> void:
				main.use_portal("world:" + to_world)
			var onward := await _leg(vc, main, out_dir, out, "%s_to_%s" % [label, to_world], to_world, through,
					marks, first, last_stamp, view)
			if onward.world_standing_ms < 0.0:
				print("%s never reached %s (%s)" % [label, to_world, onward.status])
				break
			# Out in a world there is no door home: one trip there per run
			# (a second run is the warm one: the shader cache is kept).
			for i in 120:
				await tree.process_frame
			break
		# Home again for the next trip.
		if trip + 1 < trips:
			# Out of the Concourse by its door home, as a player leaves.
			print("trip %d: going home" % (trip + 1))
			main.use_portal("leave")
			var home_by := Time.get_ticks_msec() + 60_000
			while (main.base == null or main.net != null) and Time.get_ticks_msec() < home_by:
				await tree.process_frame
			if main.base == null or main.net != null:
				print("trip %d: not home after 60 s (base %s, still online %s)" % [trip + 1, main.base != null, main.net != null])
			for i in 60:
				await tree.process_frame
	main.queue_free()
	for i in 10:
		await tree.process_frame


## One leg of a trip, timed every frame from `go` until the lane is gone
## onto world `to` and its decoration is done. Prints and returns it, and
## writes `out` (with it, under `label`) to `trip.json`.
static func _leg(vc: Node, main: Node, out_dir: String, out: Dictionary, label: String, to: String, go: Callable,
		marks: Marks, first: Stamp, last_stamp: Stamp, view: RID) -> Dictionary:
	var tree := vc.get_tree()
	print("%s: heading out" % label)
	var frames: Array = []
	var phase := "door"
	var began := Time.get_ticks_usec()
	var last := began
	go.call()
	var status := ""
	var covering := ""
	var pipelines := _pipelines()
	var arrived_at := -1.0
	var dressed_at := -1.0
	var open_at := -1.0
	while Time.get_ticks_usec() - began < 120_000_000:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		var t_ms := (now - began) / 1000.0
		var standing: bool = main.raid != null and main.raid.player != null and main.raid.world.id == to
		if standing and arrived_at < 0.0:
			arrived_at = t_ms
		if standing:
			phase = "dressing" if Look.is_dressing() else ("lane" if main.passage_open() < 1.0 else "open")
		elif main.raid != null:
			phase = "world"
		elif main.net != null:
			phase = "joining"
		# What the frame went to: render pipelines compiled for materials
		# drawn the first time (Vulkan only; 0 on the compatibility renderer).
		# The split (from the two `Stamp`s, first and last to process) is
		# of the frame before: work resumed from awaits and deferred calls
		# before the first node's process, the nodes' process, and from the
		# last node's process to the next frame (mostly drawing).
		var compiled := _pipelines()
		# From the last node's process on: to the drawing, the drawing
		# itself, the wait for the next frame, the nodes' physics, and what
		# runs after them before the next process: the engine's physics
		# step and the network messages (`NetSession` builds the world the
		# server sends in one of them).
		var physics_ran := marks.physics_began > marks.post_draw
		var split := ("awaited and deferred work %.0f ms, nodes' process %.0f ms, then before drawing %.0f ms, "
				+ "drawing %.0f ms, after drawing %.0f ms, nodes' physics %.0f ms, then the engine's physics step and network messages (a world the server sends is built here) %.0f ms") % [
				(first.at - first.began) / 1000.0, (last_stamp.at - first.at) / 1000.0,
				(marks.pre_draw - last_stamp.at) / 1000.0, (marks.post_draw - marks.pre_draw) / 1000.0,
				((marks.physics_began if physics_ran else Look._frame_began) - marks.post_draw) / 1000.0,
				(last_stamp.phys_at - marks.physics_began) / 1000.0 if physics_ran else 0.0,
				(Look._frame_began - last_stamp.phys_at) / 1000.0 if physics_ran else 0.0]
		if marks.added > 0:
			# What was built: nodes added to the tree since the last look,
			# and over how long a stretch (a world built in one call).
			split += "; %d nodes added over %.0f ms" % [marks.added, (marks.last_added - marks.first_added) / 1000.0]
			marks.gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			for gap: Array in marks.gaps.slice(0, 5):
				split += "\n      %.0f ms before %s" % gap
			# Where they went: the busiest branches of the tree.
			var where: Array = []
			for place: String in marks.places:
				where.append([int(marks.places[place]), place])
			where.sort()
			where.reverse()
			for entry: Array in where.slice(0, 4):
				split += "\n      %d under %s" % entry
		marks.added = 0
		frames.append({"split": split, "t": t_ms, "ms": ms, "phase": phase, "pipelines": compiled - pipelines,
				"render_cpu": RenderingServer.viewport_get_measured_render_time_cpu(view),
				"render_gpu": RenderingServer.viewport_get_measured_render_time_gpu(view)})
		pipelines = compiled
		# When the lane starts and stops covering the view, and whether a
		# world built now is spread over frames (`Look.spread_dressing`).
		var cover := "lane %s, spread %s, hub %s %s" % [main._travelling, Look.spread_dressing, main.hub.visible, main.hub.station]
		if cover != covering:
			covering = cover
			print("  %.0f ms: %s" % [t_ms, cover])
		var now_status: String = main.hub.online_status() if main.hub != null else ""
		if now_status != status:
			status = now_status
			print("  %.0f ms: %s" % [t_ms, status])
		if standing and not Look.is_dressing() and dressed_at < 0.0:
			dressed_at = t_ms
		if standing and main.passage_open() >= 1.0 and open_at < 0.0:
			open_at = t_ms
		if dressed_at >= 0.0 and open_at >= 0.0 and t_ms > open_at + 1000.0:
			break
	var long: Array = frames.filter(func(f: Dictionary) -> bool: return f.ms > LONG_MS)
	var worst := 0.0
	var worst_after := 0.0
	for f: Dictionary in frames:
		worst = maxf(worst, f.ms)
		if f.phase == "open":
			worst_after = maxf(worst_after, f.ms)
	var result := {
		"world_standing_ms": arrived_at, "dressed_ms": dressed_at, "lane_gone_ms": open_at,
		"worst_frame_ms": worst, "worst_frame_after_lane_ms": worst_after,
		"frames": frames.size(), "long_frames": long, "status": status,
	}
	print("%s: standing %.0f ms, dressed %.0f ms, lane gone %.0f ms, worst frame %.1f ms (after the lane %.1f ms)" % [
			label, arrived_at, dressed_at, open_at, worst, worst_after])
	for f: Dictionary in long:
		print("  long frame %.1f ms at %.0f ms (%s): %d render pipelines compiled, drawing %.1f ms on the processor and %.1f ms on the graphics card; the frame before: %s" % [
				f.ms, f.t, f.phase, f.pipelines, f.render_cpu, f.render_gpu, f.split])
	out[label] = result
	# Written after every trip, so a run cut short still leaves its numbers.
	DirAccess.make_dir_recursive_absolute(out_dir)
	var file := FileAccess.open(out_dir.path_join("trip.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(out, "\t"))
		file.close()
		print("wrote ", ProjectSettings.globalize_path(out_dir.path_join("trip.json")))
	return result

## Render pipelines compiled so far, of every kind.
static func _pipelines() -> int:
	var total := 0
	for info in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += RenderingServer.get_rendering_info(info)
	return total


## A fresh accounts folder each run, so the bench's player always signs in.
static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


class Stamp extends Node:
	var at := 0
	var phys_at := 0

	var began := 0

	func _process(_delta: float) -> void:
		at = Time.get_ticks_usec()
		began = Look._frame_began

	func _physics_process(_delta: float) -> void:
		phys_at = Time.get_ticks_usec()


## When the engine's steps of a frame began: physics (the first step after
## the drawing), and the drawing.
class Marks extends RefCounted:
	var physics_began := 0
	var pre_draw := 0
	var post_draw := 0

	func on_physics() -> void:
		if physics_began < post_draw:
			physics_began = Time.get_ticks_usec()

	func on_pre_draw() -> void:
		pre_draw = Time.get_ticks_usec()

	func on_post_draw() -> void:
		post_draw = Time.get_ticks_usec()

	var added := 0
	var first_added := 0
	var last_added := 0

	## The longest waits before a node was added, in this stretch: [ms,
	## the node's path]. What ran in the wait built or loaded what came next.
	var gaps: Array = []

	## Nodes added in this stretch by branch (the path's first few names
	## under Main).
	var places := {}

	func on_node_added(node: Node) -> void:
		var now := Time.get_ticks_usec()
		if added == 0:
			first_added = now
			gaps.clear()
			places.clear()
		else:
			var wait := (now - last_added) / 1000.0
			if wait >= 20.0:
				gaps.append([wait, str(node.get_path()).right(90)])
		last_added = now
		added += 1
		var path := str(node.get_path()).split("/", false)
		var at := path.find("Main")
		# Deep enough to tell one part of a map from another.
		var branch := "/".join(path.slice(at + 1, mini(at + 6, path.size() - 1))) if at >= 0 else "/".join(path.slice(0, 4))
		places[branch] = int(places.get(branch, 0)) + 1
