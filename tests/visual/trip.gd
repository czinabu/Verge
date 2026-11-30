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
## Uses accounts of its own (`user://trip_bench_accounts`) and never saves
## the profile (`visual_check` turns `Profile.persist` off).

const ACCOUNTS := "user://trip_bench_accounts"
const PORT := 24981
## Frames longer than this are listed.
const LONG_MS := 50.0


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var trips := 2
	var at := args.find("--trips")
	if at >= 0 and at + 1 < args.size() and args[at + 1].is_valid_int():
		trips = int(args[at + 1])
	var full_server := "--full-server" in args
	var tree := vc.get_tree()
	Profile.reset()
	Profile.home_server = ""
	Profile.player_name = "Bench"
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.host_port = PORT
	main.host_args = PackedStringArray(["--accounts", ACCOUNTS, "--bots", "0"])
	vc.add_child(main)
	for i in 60:
		await tree.process_frame
	var out := {}
	for trip in trips:
		if main.base == null:
			break
		var frames: Array = []
		var phase := "door"
		var began := Time.get_ticks_usec()
		var last := began
		if full_server:
			main.base.leave_requested.emit()
		else:
			# `Main.head_out` with a server that runs the plaza and one world.
			main._show_travel("Heading out to %s..." % main._outside_name(), Worlds.social_world())
			main._arrive_from = "home"
			main.host_and_join(Worlds.raid_worlds()[0].id)
		var arrived_at := -1.0
		var dressed_at := -1.0
		var open_at := -1.0
		while Time.get_ticks_usec() - began < 180_000_000:
			await tree.process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			var t_ms := (now - began) / 1000.0
			var standing: bool = main.raid != null and main.raid.player != null
			if standing and arrived_at < 0.0:
				arrived_at = t_ms
			if standing:
				phase = "dressing" if Look.is_dressing() else ("lane" if main.passage_open() < 1.0 else "open")
			elif main.raid != null:
				phase = "world"
			elif main.net != null:
				phase = "joining"
			frames.append({"t": t_ms, "ms": ms, "phase": phase})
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
			"frames": frames.size(), "long_frames": long,
		}
		print("trip %d: standing %.0f ms, dressed %.0f ms, lane gone %.0f ms, worst frame %.1f ms (after the lane %.1f ms)" % [
				trip + 1, arrived_at, dressed_at, open_at, worst, worst_after])
		for f: Dictionary in long:
			print("  long frame %.1f ms at %.0f ms (%s)" % [f.ms, f.t, f.phase])
		out["trip_%d" % (trip + 1)] = result
		# Home again for the next trip.
		if trip + 1 < trips:
			main.go_home()
			var waited := 0
			while main.base == null and waited < 1200:
				await tree.process_frame
				waited += 1
			for i in 60:
				await tree.process_frame
	var file := FileAccess.open(out_dir.path_join("trip.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(out, "\t"))
	main.queue_free()
	for i in 10:
		await tree.process_frame
