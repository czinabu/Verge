extends RefCounted
## `-- <output_dir> --trip-only`, a mode `visual_check.gd` finds by itself.
## Real trips through the game's portals, every frame timed from the step
## into the portal until the lane between worlds is gone and a little after,
## so a stall shows wherever it lands: on the way in, under the lane (the
## lane stops moving) or after it. For each trip it prints how its frames
## went stage by stage (`_stage_lines`) and the worst frames with what was
## going on, and writes `trip.json`.
##
## `--route <leg>,<leg>...` names the trips, one after another from your own
## base (default `plaza`, or `plaza,<world>` with `--to <world>`):
##   `plaza`     the Concourse: out of the base by its door, or out of a
##               world by signing out.
##   `<world>`   a world's id: out of the Concourse through its gate (the
##               connection made ahead, as standing at the gate does), or
##               out of the base through the watch's portal (a solo world).
##   `home`      your own base: out of the Concourse by its lift, or out of a
##               solo world.
## A leg that cannot be made from where the last one ended stops the run.
## `--trips N` runs the whole route N times (the first is cold).
##
## Your server starts in the background while you are home
## (`Main._warm_server`), so the bench stands in the base until it has had
## `--home-wait` seconds (default 20) before a trip out to it, as a player
## would; it stays up from then on, so home again two seconds are enough.
## `--cold` turns that off and times trips that start the server too. The
## server runs the plaza and the world the route visits online, so a slow
## computer is not timed running every world; `--full-server` runs them all.
## Its worlds have their armies in the field, as in play: `--bots <n>` sends
## another number (0 for an empty field, the place alone).
##
## With `--look`, `--headless` times the building alone: the art is on and
## nothing is drawn, so a frame is the script's and the engine's own work
## (no graphics driver, no shader compiled). Frames follow one another there
## as fast as they are done.
## With the engine's `--verbose` it counts the files each trip loaded on the
## game's own thread: next to none, once they are loaded ahead
## (`Look.load_ahead`; `--no-files` turns that off). `--write-files` instead
## adds them to the list each world visited keeps (`WorldDef.art_files`), and
## the kinds of material it is drawn in to its other one (`art_kinds`):
##   godot --headless --verbose --path . res://tests/visual_check.tscn -- <dir> --trip-only --look --write-files --route plaza,<world>
## Without `--headless` it finds a few more of both, for the pictures laid
## over worn gear and guns, which nothing asks for undrawn.
## `--dev-kit` fills the stash and the base as dev mode does, the fullest
## base there is. `--slow <ms>` names build steps over that (`Look.slow_ms`).
## Run by `tools/profile/profile.gd --scene res://tests/visual_check.tscn`,
## the profiler covers leg `--profile-leg <n>` (from 1, default the last).
## Uses accounts of its own (`user://trip_bench_accounts`) and never saves
## the profile (`visual_check` turns `Profile.persist` off).

const ACCOUNTS := "user://trip_bench_accounts"
const PORT := 24981
## Frames longer than this are listed.
const LONG_MS := 50.0
## A frame at 60 a second: what is over it is time the picture stood still.
const FRAME_MS := 1000.0 / 60.0
## How many of the lane's dearest build steps are listed.
const MOST_BUILT := 25
## How long the place is watched after the lane is gone.
const AFTER_MS := 2000.0
const DevMode := preload("res://core/dev/dev_mode.gd")


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	# Long build steps and dressings name themselves (`Look.report_slow`).
	Look.report_slow = true
	Look.slow_ms = float(_arg(args, "--slow", str(Look.slow_ms)))
	Look.files_ahead = "--no-files" not in args and "--write-files" not in args
	if "--look" in args and not Look.enabled:
		Look.enabled = true
		Look.warm_people()
	var loads: Loads = Loads.new() if OS.is_stdout_verbose() else null
	if loads != null:
		OS.add_logger(loads)
	var trips := maxi(int(_arg(args, "--trips", "1")), 1)
	var to_world := _arg(args, "--to", "")
	var route := _arg(args, "--route", "plaza" if to_world == "" else "plaza," + to_world).split(",", false)
	var tree := vc.get_tree()
	_wipe(ACCOUNTS)
	Profile.reset()
	Profile.home_server = ""
	Profile.player_name = "Bench"
	Profile.welcome_granted = true
	# The new player's tour would keep the gates shut (`Main._tour_refuses`).
	Profile.onboarding = preload("res://core/progression/onboarding.gd").finished()
	if "--dev-kit" in args:
		Profile.scrip = DevMode.top_up(Profile.stash)
		DevMode.top_up_base(Profile.base_upgrades)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.host_port = PORT
	main.host_args = PackedStringArray(["--accounts", ACCOUNTS])
	if "--bots" in args:
		main.host_args.append_array(["--bots", _arg(args, "--bots", "0")])
	var cold := "--cold" in args
	main.warm_server = not cold
	main.warm_headless = true
	# The server's one world: the first the route goes on to from the plaza.
	var online := _online_world(route)
	if "--full-server" not in args:
		main.warm_world = online if online != "" else Worlds.raid_worlds()[0].id
	var home_wait := float(_arg(args, "--home-wait", "20"))
	vc.add_child(main)
	var watch := Watch.new()
	watch.setup(vc, main)
	for i in 60:
		await tree.process_frame
	# Its opening is over, as `Main` has it in a window.
	Look.in_play = true
	var out := {}
	var legs := route.size() * trips
	var profiled := int(_arg(args, "--profile-leg", str(legs)))
	for n in legs:
		var to := route[n % route.size()]
		var label := "%d_%s" % [n + 1, to]
		var solo: bool = main.net == null and to != "plaza" and to != "home"
		if main.base != null and not solo and not cold:
			await _wait_for_server(main, tree, home_wait)
		elif main.base != null:
			await _wait(tree, 1.0)
		var go := await _ready_to(main, tree, to)
		if not go.is_valid():
			print("%s: cannot go there from here" % label)
			break
		if n + 1 == profiled and EngineDebugger.is_active():
			EngineDebugger.send_message("ares_bench:measure", [])
		if loads != null:
			loads.take()
		MeshArrays.reads_of.clear()
		var result := await watch.leg(label, to, go)
		var read := MeshArrays.reads_of.duplicate()
		result["read_back"] = read
		print("%s: %d model surfaces read back from the renderer, %d of them of %d files" % [label,
				read.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0),
				read.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0) - int(read.get("", 0)),
				read.size() - int(read.has(""))])
		if loads != null:
			var files := loads.take()
			print("%s: %d files loaded on the game's own thread" % [label, files.size()])
			result["loaded"] = files
			if "--write-files" in args and to != "home":
				var place := Worlds.social_world() if to == "plaza" else Worlds.get_world(to)
				_write_files(place, files, read)
				_write_kinds(place, main.raid)
		if n + 1 == profiled and EngineDebugger.is_active():
			EngineDebugger.send_message("ares_bench:done", [])
		out[label] = result
		_write(out_dir, out)
		if not result.arrived:
			print("%s: never got there (%s)" % [label, result.status])
			break
		await _wait(tree, 1.0)
	main.queue_free()
	for i in 10:
		await tree.process_frame
	if loads != null:
		OS.remove_logger(loads)


## Writes a world's `art_files.json` (`WorldDef.art_files`): what it had
## already, then what this trip there loaded besides, and which of them it
## read the meshes of (`MeshArrays`).
static func _write_files(world: WorldDef, files: PackedStringArray, read: Dictionary) -> void:
	var list := world.art_files().duplicate()
	for path: String in list.keys():
		if not ResourceLoader.exists(path):
			list.erase(path)
	for path: String in Array(files) + read.keys():
		if path != "":
			list[path] = bool(list.get(path, false)) or read.has(path)
	var at := (world.get_script() as Script).resource_path.get_base_dir().path_join("art_files.json")
	var file := FileAccess.open(at, FileAccess.WRITE)
	file.store_string(JSON.stringify(list, "\t", false) + "\n")
	file.close()
	print("%s: %d files" % [at, list.size()])


## Writes a world's `art_kinds.json` (`WorldDef.art_kinds`), a kind a line:
## those it had already, then the others `place` is drawn in.
static func _write_kinds(world: WorldDef, place: Node) -> void:
	const Kinds := Look.MaterialKinds
	var kinds := world.art_kinds().duplicate()
	for material in Kinds.under(place):
		if material is BaseMaterial3D:
			kinds.append(Kinds.of(material))
	var lines := PackedStringArray()
	for kind: Dictionary in kinds:
		# As it is on a material: a file has its numbers as fractions.
		var line := JSON.stringify(Kinds.of(Kinds.bare(kind)), "", false)
		if line not in lines:
			lines.append(line)
	var at := (world.get_script() as Script).resource_path.get_base_dir().path_join("art_kinds.json")
	var file := FileAccess.open(at, FileAccess.WRITE)
	file.store_string("[\n\t%s\n]\n" % ",\n\t".join(lines))
	file.close()
	print("%s: %d kinds of material" % [at, lines.size()])


## The world a route visits from the plaza (the one its server must run), ""
## for none.
static func _online_world(route: PackedStringArray) -> String:
	var at := "home"
	for leg in route:
		if at == "plaza" and leg != "home" and leg != "plaza":
			return leg
		at = leg if leg in ["home", "plaza"] else "world"
	return ""


## Home for a moment, and until the server started in the background
## (`Main._warm_server`) has had `seconds` to come up: one still up from the
## last trip is not waited for. The base's door then joins it, whichever
## worlds it runs.
static func _wait_for_server(main: Node, tree: SceneTree, seconds: float) -> void:
	await _wait(tree, 2.0)
	if main._server_pid <= 0:
		return
	await _wait(tree, seconds - (Time.get_ticks_msec() - main._server_started) / 1000.0)
	main._server_for = ""
	main.warm_world = ""


static func _wait(tree: SceneTree, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await tree.process_frame


## Gets ready for the leg to `to` from where the player is and returns what
## starts it: the call the game itself makes as you step in. Invalid when
## there is no way there from here.
static func _ready_to(main: Node, tree: SceneTree, to: String) -> Callable:
	if main.base != null:
		if to == "plaza":
			return func() -> void: main.base.leave_requested.emit()
		if to == "home" or main.net != null:
			return Callable()
		# The watch's portal, which opens for whoever stands on a ready pad by
		# the war table, then a step into it.
		main.base.player.global_position = main.base.to_global(main.base.ready_pad_spots()[0] + Vector3(0, 0.1, 0))
		await _wait(tree, 0.5)
		main._on_portal_requested(to)
		await _wait(tree, 1.5)
		if main.base.portal == null:
			return Callable()
		return func() -> void: main.walk_through_portal(to)
	if main.raid == null:
		return Callable()
	if main.net == null:
		# A solo world: the trip home, as after a finished sign-out.
		return (func() -> void: main._leave_by_portal({}, main._show_hub.bind({}))) if to == "home" else Callable()
	if main.raid.world.safe_zone:
		if to == "home":
			return func() -> void: main.use_portal("leave")
		var way: Array = main._where_leads("world:" + to)
		if way.is_empty():
			return Callable()
		# Standing at the gate, the game connects ahead (`Main._tick_ahead`).
		main._connect_ahead(way[0], way[1], way[2])
		await _wait(tree, 4.0)
		return func() -> void: main.use_portal("world:" + to)
	if to != "plaza":
		return Callable()
	# Out in a world online: signed out by the server, which takes its time.
	main.net.sign_out(true)
	var done := [false]
	main.net.run_finished.connect(func(_result: Dictionary) -> void: done[0] = true, CONNECT_ONE_SHOT)
	var until := Time.get_ticks_msec() + 60_000
	while not done[0] and Time.get_ticks_msec() < until:
		await tree.process_frame
	return (func() -> void: pass) if done[0] else Callable()


static func _write(out_dir: String, out: Dictionary) -> void:
	# Written after every leg, so a run cut short still leaves its numbers.
	DirAccess.make_dir_recursive_absolute(out_dir)
	var file := FileAccess.open(out_dir.path_join("trip.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(out, "\t"))
		file.close()


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## A fresh accounts folder each run, so the bench's player always signs in.
static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## Hears of every file the game loads on its own thread (with the engine's
## `--verbose`).
class Loads extends Logger:
	const SAYS := "Loading resource: "
	var _files := PackedStringArray()
	var _lock := Mutex.new()

	func _log_message(message: String, _error: bool) -> void:
		if not message.begins_with(SAYS) or OS.get_thread_caller_id() != OS.get_main_thread_id():
			return
		var path := message.trim_prefix(SAYS).get_slice(" remapped:", 0).strip_edges()
		# What a model or a picture was imported as comes with it.
		if path.begins_with("res://.godot/") or path.get_extension() in ["gd", "tscn", "json"]:
			return
		_lock.lock()
		if path not in _files:
			_files.append(path)
		_lock.unlock()

	## The files heard of since the last time.
	func take() -> PackedStringArray:
		_lock.lock()
		var out := _files.duplicate()
		_files.clear()
		_lock.unlock()
		return out


## Times the legs of a trip frame by frame.
class Watch extends RefCounted:
	var main: Node
	var tree: SceneTree
	var view: RID
	## What drawing the last frame took, in milliseconds: on the processor
	## and on the graphics card (`_ask_drawing`).
	var drawing := [0.0, 0.0]
	var first := Stamp.new()
	var last_stamp := Stamp.new()
	var marks := Marks.new()

	func setup(vc: Node, p_main: Node) -> void:
		main = p_main
		tree = vc.get_tree()
		first.process_priority = -100000
		first.process_physics_priority = -100000
		vc.add_child(first)
		last_stamp.process_priority = 100000
		last_stamp.process_physics_priority = 100000
		vc.add_child(last_stamp)
		tree.physics_frame.connect(marks.on_physics)
		RenderingServer.frame_pre_draw.connect(marks.on_pre_draw)
		RenderingServer.frame_post_draw.connect(marks.on_post_draw)
		tree.node_added.connect(marks.on_node_added)
		# The drawing's own cost, on the processor and on the graphics card.
		view = vc.get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(view, true)

	## Whether the player stands in the place `to` names.
	func _standing(to: String) -> bool:
		if to == "home":
			return main.base != null and main.raid == null and main.net == null
		return main.raid != null and main.raid.player != null and is_instance_valid(main.raid.player) \
				and main.raid.world.id == (Worlds.social_world().id if to == "plaza" else to)

	## One leg, timed every frame from `go` until the lane is gone onto the
	## place `to` with its decoration done, and `AFTER_MS` more. Prints and
	## returns it.
	func leg(label: String, to: String, go: Callable) -> Dictionary:
		print("%s: stepping in" % label)
		var frames: Array = []
		var began := Time.get_ticks_usec()
		var last := began
		go.call()
		var status := ""
		var covering := ""
		var pipelines := _pipelines()
		var covered_at := -1.0
		var arrived_at := -1.0
		var dressed_at := -1.0
		var open_at := -1.0
		var built := {}
		while Time.get_ticks_usec() - began < 180_000_000:
			await tree.process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			last = now
			var t_ms := (now - began) / 1000.0
			var standing := _standing(to)
			if standing and arrived_at < 0.0:
				arrived_at = t_ms
			# The stage the frame just timed was in.
			var stage := "after"
			if covered_at < 0.0:
				stage = "way in"
			elif open_at < 0.0:
				stage = "lane"
			var phase := stage
			if stage == "lane":
				if standing:
					phase = "dressing" if Look.is_dressing() else "settling and clearing"
				elif main.raid != null:
					phase = "building"
				else:
					phase = "joining" if main.net != null else "between"
			var frame := {"split": marks.split(first, last_stamp, now), "t": t_ms, "ms": ms, "stage": stage, "phase": phase}
			# What a long one went to: render pipelines compiled for materials
			# drawn the first time (Vulkan only; 0 on the compatibility
			# renderer) since the last long one.
			if ms > LONG_MS:
				var compiled := _pipelines()
				frame["pipelines"] = compiled - pipelines
				frame["render_cpu"] = drawing[0]
				frame["render_gpu"] = drawing[1]
				pipelines = compiled
			RenderingServer.call_on_render_thread(_ask_drawing.bind(view, drawing))
			frames.append(frame)
			if stage == "lane":
				_tally(built)
			var up: bool = main._cover != null and main._cover.visible and main._cover.color.a > 0.5
			if up and covered_at < 0.0:
				covered_at = t_ms
			# When the lane starts and stops covering the view, and whether a
			# world built now is spread over frames (`Look.spread_dressing`).
			var cover := "lane %s, travelling %s, spread %s" % [up, main._travelling, Look.spread_dressing]
			if cover != covering:
				covering = cover
				print("  %.0f ms: %s" % [t_ms, cover])
			var now_status: String = main.hub.online_status() if main.hub != null else ""
			if now_status != status:
				status = now_status
				print("  %.0f ms: %s" % [t_ms, status])
			if standing and not Look.is_dressing() and dressed_at < 0.0:
				dressed_at = t_ms
			if standing and covered_at >= 0.0 and main.passage_open() >= 1.0 and open_at < 0.0:
				open_at = t_ms
			if dressed_at >= 0.0 and open_at >= 0.0 and t_ms > open_at + AFTER_MS:
				break
			if main.net == null and main.raid == null and main.base != null and to != "home" and t_ms > 5000.0:
				# Back home: the trip was refused or failed.
				break
		var worst := 0.0
		for f: Dictionary in frames:
			worst = maxf(worst, f.ms)
		var steps := built.values()
		steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
		var stages := {}
		for stage: String in ["way in", "lane", "after"]:
			stages[stage] = _stats(frames.filter(func(f: Dictionary) -> bool: return f.stage == stage))
		var long: Array = frames.filter(func(f: Dictionary) -> bool: return f.ms > LONG_MS)
		print("%s: lane up %.0f ms, standing %.0f ms, dressed %.0f ms, lane gone %.0f ms, worst frame %.1f ms" % [
				label, covered_at, arrived_at, dressed_at, open_at, worst])
		for stage: String in stages:
			print("  %-6s  %s" % [stage, _stage_line(stages[stage])])
		for step: Dictionary in steps.slice(0, MOST_BUILT):
			print("  built   %5.0f ms in %3d steps, the longest %3.0f ms: %s" % [step.ms, step.steps, step.worst, step.who])
		long.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
		for f: Dictionary in long.slice(0, 12):
			print("  long frame %.1f ms at %.0f ms (%s): %d render pipelines compiled since the last, drawing %.1f ms on the processor and %.1f ms on the graphics card; the frame before: %s" % [
					f.ms, f.t, f.phase, f.pipelines, f.render_cpu, f.render_gpu, f.split])
		if long.size() > 12:
			print("  (%d more frames over %.0f ms in trip.json)" % [long.size() - 12, LONG_MS])
		return {
			"arrived": arrived_at >= 0.0 and open_at >= 0.0, "status": status,
			"lane_up_ms": covered_at, "standing_ms": arrived_at, "dressed_ms": dressed_at, "lane_gone_ms": open_at,
			"worst_frame_ms": worst, "frames": frames.size(), "stages": stages,
			"long_frames": long, "built": steps, "times": frames.map(func(f: Dictionary) -> float: return snappedf(f.ms, 0.1)),
		}

	## Adds what the last frame's turns built (`Look.turns_built`) to `built`,
	## by who was waiting: {who, steps, ms, worst} each.
	static func _tally(built: Dictionary) -> void:
		for turn: Array in Look.turns_built:
			var who: String = turn[1]
			if not built.has(who):
				built[who] = {"who": who, "steps": 0, "ms": 0.0, "worst": 0.0}
			built[who].steps += 1
			built[who].ms += turn[0]
			built[who].worst = maxf(built[who].worst, turn[0])

	## A stage's frames in numbers: how many and for how long, the middle,
	## 95th and 99th in a hundred and worst frame, how many were over one,
	## two and three frames of a 60 a second screen, and `late`, the
	## milliseconds in all that frames ran over one (the picture's standing
	## still added up).
	static func _stats(frames: Array) -> Dictionary:
		var times: Array = frames.map(func(f: Dictionary) -> float: return f.ms)
		times.sort()
		var out := {"frames": times.size(), "ms": 0.0, "median": 0.0, "p95": 0.0, "p99": 0.0, "worst": 0.0,
				"over_1": 0, "over_2": 0, "over_3": 0, "late": 0.0}
		if times.is_empty():
			return out
		for ms: float in times:
			out.ms += ms
			out.late += maxf(ms - FRAME_MS, 0.0)
			out.over_1 += int(ms > FRAME_MS + 1.0)
			out.over_2 += int(ms > FRAME_MS * 2.0 + 1.0)
			out.over_3 += int(ms > LONG_MS)
		out.median = times[times.size() / 2]
		out.p95 = times[mini(int(times.size() * 0.95), times.size() - 1)]
		out.p99 = times[mini(int(times.size() * 0.99), times.size() - 1)]
		out.worst = times[-1]
		return out

	static func _stage_line(s: Dictionary) -> String:
		return "%5.2f s in %4d frames: median %5.1f, 95%% %6.1f, 99%% %6.1f, worst %6.1f ms; over 17/34/50 ms: %d/%d/%d; late %.0f ms in all" % [
				s.ms / 1000.0, s.frames, s.median, s.p95, s.p99, s.worst, s.over_1, s.over_2, s.over_3, s.late]

	## Asked on the drawing's own thread: from the game's, each question
	## waits for the frame being drawn, and the trip timed is a slower one.
	static func _ask_drawing(port: RID, into: Array) -> void:
		into[0] = RenderingServer.viewport_get_measured_render_time_cpu(port)
		into[1] = RenderingServer.viewport_get_measured_render_time_gpu(port)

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

	## What the time up to `now` went to, in words. From the two `Stamp`s, first
	## and last to process: work resumed from awaits and deferred calls before
	## the first node's process, the nodes' process, and from the last node's
	## process on: to the drawing, the drawing itself, the wait for the next
	## frame, the nodes' physics, and what runs after them before the next
	## process: the engine's physics step and the network messages
	## (`NetSession` builds the world the server sends in one of them). With
	## nothing drawn, what comes after the process is one figure. Last, what
	## `Look` built under the lane in the frame that has just begun.
	func split(first: Stamp, last_stamp: Stamp, now: int) -> String:
		var physics_ran := physics_began > post_draw
		var text := "awaited and deferred work %.0f ms, nodes' process %.0f ms, the rest of the frame %.0f ms" % [(first.at - first.began) / 1000.0,
				(last_stamp.at - first.at) / 1000.0, (Look._frame_began - last_stamp.at) / 1000.0] if post_draw == 0 else ("awaited and deferred work %.0f ms, nodes' process %.0f ms, then before drawing %.0f ms, "
				+ "drawing %.0f ms, after drawing %.0f ms, nodes' physics %.0f ms, then the engine's physics step and network messages (a world the server sends is built here) %.0f ms") % [
				(first.at - first.began) / 1000.0, (last_stamp.at - first.at) / 1000.0,
				(pre_draw - last_stamp.at) / 1000.0, (post_draw - pre_draw) / 1000.0,
				((physics_began if physics_ran else Look._frame_began) - post_draw) / 1000.0,
				(last_stamp.phys_at - physics_began) / 1000.0 if physics_ran else 0.0,
				(Look._frame_began - last_stamp.phys_at) / 1000.0 if physics_ran else 0.0]
		var built: Array = Look.turns_built.filter(func(turn: Array) -> bool: return turn[0] >= 2.0)
		text += ", ticks and building %.0f ms" % ((now - Look._frame_began) / 1000.0)
		for turn: Array in built:
			text += "\n      built for %.0f ms: %s" % turn
		if added > 0:
			# What was built: nodes added to the tree since the last look,
			# and over how long a stretch (a world built in one call).
			text += "\n      %d nodes added over %.0f ms" % [added, (last_added - first_added) / 1000.0]
			gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			for gap: Array in gaps.slice(0, 5):
				text += "\n      %.0f ms before %s" % gap
			# Where they went: the busiest branches of the tree.
			var where: Array = []
			for place: String in places:
				where.append([int(places[place]), place])
			where.sort()
			where.reverse()
			for entry: Array in where.slice(0, 4):
				text += "\n      %d under %s" % entry
		added = 0
		return text
