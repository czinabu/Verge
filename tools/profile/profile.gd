extends SceneTree
## Godot's own profiler, without the editor: which script functions and
## engine servers the frame time goes to, while the frame bench measures.
##
##   godot --headless --path . -s res://tools/profile/profile.gd -- [--out <dir>] [--top <n>] [--native] [--visual] [--spikes <share>] [--scene <scene>] -- <frame bench args>
##
## It stands in for the editor's debugger: it listens on a local port,
## starts a second Godot running `tests/frame_bench.tscn` with
## `--remote-debug` pointed at it (its output shows as usual; on Windows,
## where it reaches only the debugger, it is printed with "game> "), and
## switches the profiler on only while the bench measures (the bench sends
## `ares_bench:measure` and `ares_bench:done`). It then writes a report of
## every script function by its own time and by its time with what it
## calls, a frame a second, plus the servers' rows (physics, navigation),
## to `<out>/profile_<world>.txt` (and `.json`), and prints the top rows.
##
## Everything after the second `--` goes to the frame bench, so any of its
## flags work: `--world dunes --no-enemies`, `--bots 16 --look --seed 7`.
## `--scene <scene>` runs another scene that sends the same two messages
## instead, with that part going to it: the trip timing
## (`--scene res://tests/visual_check.tscn -- <dir> --trip-only --look`).
## Without `--headless` on the bench's side (`--window`), the game opens a
## window and the visual profiler (`--visual`) shows what the renderer's
## CPU and GPU spend per pass.
##
## `--spikes 0.05` also lists what the slowest 5% of ticks (by physics
## time, the bench's "physics tick") spend more than the average tick: what
## makes a world's slowest tick, which the averages above hide.
##
## `--native` also counts the engine calls a script makes (RenderingServer,
## get_node, ...) as rows of their own, the editor's "Native calls" box.
## Two faults of the engine's (4.7) show with it: a script's own `free()`
## can bring the game down, and a call several scripts make in one frame is
## counted under the first one's name, so read the call and its time, not
## whose it is.
## The profiler adds a little to every script call, so its times run a
## little above the bench's own; compare rows with each other, not with
## the bench's frame times.

const PORT := 6097
## No script function takes this long in one frame (seconds) without the
## frame showing it: a sample over it is broken (`_add_frame`).
const BROKEN_SAMPLE := 1.0

var _server := TCPServer.new()
var _peer: StreamPeerTCP
var _pid := -1
var _buffer := PackedByteArray()
var _signatures := {}
var _frames := 0
var _frame_sum := Vector4.ZERO
var _servers := {}
var _visual := {}
var _visual_frames := 0
## Script functions summed over the profiled frames, by signature id:
## [calls, self seconds, total seconds].
var _functions := {}
## The most own time each function took in one frame, in seconds.
var _most := {}
## Samples left out as broken.
var _broken := 0
var _measuring := false
var _done := false
var _out := "user://profile"
var _top := 25
var _native := false
var _use_visual := false
var _world := "ashfront"
var _scene := "res://tests/frame_bench.tscn"
var _bench_args: PackedStringArray = []
var _started_ms := 0
var _exit := 0
## The game's main thread, which the debugger's commands are addressed to
## (each message from the game names the thread that sent it).
var _thread := 0
## `--spikes <share>`: also report what the slowest game ticks spend more
## than the average tick (the slowest `share` of profiled frames by their
## physics time, 0.05 by default when the flag is given without a number).
var _spikes := 0.0
## Each profiled frame's physics seconds and its functions' own seconds by
## signature id, kept only with `--spikes`.
var _frame_rows: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var split := args.find("--")
	var own: PackedStringArray = args.slice(0, split) if split >= 0 else args
	_bench_args = args.slice(split + 1) if split >= 0 else PackedStringArray()
	_out = _arg(own, "--out", _out)
	_top = int(_arg(own, "--top", str(_top)))
	_native = "--native" in own
	_use_visual = "--visual" in own
	if "--spikes" in own:
		var share := _arg(own, "--spikes", "0.05")
		_spikes = clampf(float(share), 0.001, 0.5) if share.is_valid_float() else 0.05
	_scene = _arg(own, "--scene", _scene)
	_world = _arg(_bench_args, "--world", "ashfront" if "--scene" not in own else _scene.get_file().get_basename())
	if _server.listen(PORT, "127.0.0.1") != OK:
		printerr("Profile: could not listen on port %d" % PORT)
		quit(1)
		return
	var game := PackedStringArray()
	if "--window" not in own:
		game.append("--headless")
	for flag in ["--fixed-fps"]:
		var at := own.find(flag)
		if at >= 0 and at + 1 < own.size():
			game.append_array([flag, own[at + 1]])
	game.append_array(["--remote-debug", "tcp://127.0.0.1:%d" % PORT, "--path",
			ProjectSettings.globalize_path("res://"), _scene, "--"])
	game.append_array(_bench_args)
	_pid = OS.create_process(OS.get_executable_path(), game)
	if _pid <= 0:
		printerr("Profile: could not start the game")
		quit(1)
		return
	_started_ms = Time.get_ticks_msec()
	print("Profile: started %s (%s)" % [_scene.get_file(), " ".join(_bench_args)])


func _process(_delta: float) -> bool:
	if _done:
		quit(_exit)
		return false
	if _peer == null:
		if _server.is_connection_available():
			_peer = _server.take_connection()
			print("Profile: the game connected")
		elif Time.get_ticks_msec() - _started_ms > 60000:
			printerr("Profile: the game never connected")
			_stop(1)
		return false
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_report()
		return false
	var available := _peer.get_available_bytes()
	if available > 0:
		var got := _peer.get_partial_data(available)
		if got[0] == OK:
			_buffer.append_array(got[1])
	while _buffer.size() >= 4:
		var size := _buffer.decode_u32(0)
		if _buffer.size() < 4 + size:
			break
		var message: Variant = bytes_to_var(_buffer.slice(4, 4 + size))
		_buffer = _buffer.slice(4 + size)
		if message is Array:
			_handle(message)
	return false


func _handle(message: Array) -> void:
	var name: String = message[0]
	if message.size() == 3 and message[1] is int and name.begins_with("ares_bench:"):
		_thread = message[1]
	var data: Array = message[message.size() - 1] if message[message.size() - 1] is Array else []
	match name:
		"output":
			# On Windows the game's own prints reach only the debugger, so
			# they are passed through here (elsewhere they show already).
			if OS.get_name() == "Windows" and data.size() > 0:
				for line: String in data[0]:
					print("game> " + line.strip_edges(false, true))
		"debug_enter":
			# A script error stopped the game in the debugger: carry on, as
			# a game without the debugger would.
			_send("continue", [])
		"ares_bench:measure":
			_measuring = true
			_send("profiler:servers", [true, [100000, _native]])
			if _use_visual:
				_send("profiler:visual", [true])
			print("Profile: profiling while the bench measures")
		"ares_bench:done":
			# The profilers stay on: the game quits right after, and a
			# command to switch them off would reach it as it shuts down.
			_measuring = false
		"servers:function_signature":
			_signatures[int(data[1])] = String(data[0])
		"servers:profile_frame":
			if _measuring:
				_add_frame(data)
		"visual:profile_frame":
			if _measuring:
				_add_visual(data)


func _add_frame(data: Array) -> void:
	_frames += 1
	_frame_sum += Vector4(data[1], data[2], data[3], data[5])
	var count: int = data[6]
	var at := 7
	for i in count:
		var server: String = data[at]
		var size: int = data[at + 1]
		at += 2
		for j in size / 2:
			var key := "%s / %s" % [server, data[at]]
			_servers[key] = float(_servers.get(key, 0.0)) + float(data[at + 1])
			at += 2
	var size: int = data[at]
	at += 1
	var own_times := {}
	for i in size / 5:
		var id := int(data[at])
		# Now and then a function comes back with a time far longer than
		# the whole run (seen once a world, on a different function each
		# time): a broken sample, left out and counted.
		if float(data[at + 2]) > BROKEN_SAMPLE or float(data[at + 3]) > BROKEN_SAMPLE:
			_broken += 1
			at += 5
			continue
		var was: Vector3 = _functions.get(id, Vector3.ZERO)
		_functions[id] = was + Vector3(float(data[at + 1]), float(data[at + 2]), float(data[at + 3]))
		_most[id] = maxf(float(_most.get(id, 0.0)), float(data[at + 2]))
		if _spikes > 0.0:
			own_times[id] = float(own_times.get(id, 0.0)) + float(data[at + 2])
		at += 5
	if _spikes > 0.0:
		_frame_rows.append([float(data[3]), own_times, float(data[1])])


## A frame of the visual profiler: [frame, size, name, cpu, gpu, ...], where
## the times are marks along the frame and a step lasts until the next
## mark, as the editor reads them. A name starting ">" opens a group and
## "<" closes it; each step is kept under its groups' names.
func _add_visual(data: Array) -> void:
	_visual_frames += 1
	var size: int = data[1]
	var count := size / 3
	var groups: Array[String] = []
	for i in range(1, count - 1):
		var at := 2 + i * 3
		var name: String = data[at]
		if name.begins_with(">"):
			groups.append(name.substr(1))
			continue
		if name.begins_with("<"):
			if not groups.is_empty():
				groups.pop_back()
			continue
		var spent := Vector2(float(data[at + 4]) - float(data[at + 1]), float(data[at + 5]) - float(data[at + 2]))
		var key := " / ".join(PackedStringArray(groups + [name])) if not groups.is_empty() else name
		_visual[key] = (_visual.get(key, Vector2.ZERO) as Vector2) + spent


## Every script function seen while profiling, with its sums.
func _function_rows() -> Array:
	var rows := []
	for id: int in _functions:
		var sums: Vector3 = _functions[id]
		rows.append({"name": _signatures.get(id, "?"), "calls": int(sums.x),
				"self_ms": sums.y * 1000.0, "total_ms": sums.z * 1000.0, "most_ms": float(_most.get(id, 0.0)) * 1000.0})
	return rows


func _report() -> void:
	_done = true
	var n := maxi(_frames, 1)
	var lines: Array[String] = []
	lines.append("Profile of %s (%s), %d profiled frames" % [_world, " ".join(_bench_args), _frames])
	lines.append("  a frame: %.2f ms, process %.2f ms, physics %.2f ms, script (top functions' own time) %.2f ms"
			% [_frame_sum.x * 1000.0 / n, _frame_sum.y * 1000.0 / n, _frame_sum.z * 1000.0 / n, _frame_sum.w * 1000.0 / n])
	if _broken > 0:
		lines.append("  (%d broken samples left out)" % _broken)
	var rows := _function_rows()
	for row: Dictionary in rows:
		row.self_frame = row.self_ms / n
		row.total_frame = row.total_ms / n
		row.calls_frame = float(row.calls) / n
	rows.sort_custom(func(a, b) -> bool: return a.self_ms > b.self_ms)
	lines.append("")
	lines.append("Script functions by their own time (ms a frame, calls a frame, with callees):")
	for row: Dictionary in rows.slice(0, _top):
		lines.append("  %6.3f  %8.1f  %6.3f  %s" % [row.self_frame, row.calls_frame, row.total_frame, _short(row.name)])
	var by_total := rows.duplicate()
	by_total.sort_custom(func(a, b) -> bool: return a.total_ms > b.total_ms)
	lines.append("")
	lines.append("Script functions by time with what they call (ms a frame):")
	for row: Dictionary in by_total.slice(0, _top):
		lines.append("  %6.3f  %s" % [row.total_frame, _short(row.name)])
	var by_file := {}
	for row: Dictionary in rows:
		var file := String(row.name).get_slice("::", 0).get_file()
		by_file[file] = float(by_file.get(file, 0.0)) + row.self_frame
	var files := by_file.keys()
	files.sort_custom(func(a, b) -> bool: return by_file[a] > by_file[b])
	lines.append("")
	lines.append("Script files by their functions' own time (ms a frame):")
	for file: String in files.slice(0, _top):
		lines.append("  %6.3f  %s" % [by_file[file], file])
	if not _servers.is_empty():
		var keys := _servers.keys()
		keys.sort_custom(func(a, b) -> bool: return _servers[a] > _servers[b])
		lines.append("")
		lines.append("Servers (ms a frame):")
		for key: String in keys.slice(0, _top):
			lines.append("  %6.3f  %s" % [_servers[key] * 1000.0 / n, key])
	if not _visual.is_empty():
		var keys := _visual.keys()
		keys.sort_custom(func(a, b) -> bool: return _visual[a].x + _visual[a].y > _visual[b].x + _visual[b].y)
		lines.append("")
		lines.append("Renderer passes (cpu ms, gpu ms a frame):")
		for key: String in keys.slice(0, _top):
			var v: Vector2 = _visual[key] / maxi(_visual_frames, 1)
			lines.append("  %6.3f  %6.3f  %s" % [v.x, v.y, key])
	if _spikes > 0.0 and _frame_rows.size() >= 20:
		lines.append("")
		lines.append_array(_spike_lines())
	var text := "\n".join(lines)
	print(text)
	var dir := _out if _out.is_absolute_path() else ProjectSettings.globalize_path(_out)
	DirAccess.make_dir_recursive_absolute(dir)
	var base := dir.path_join("profile_%s" % _world)
	var file := FileAccess.open(base + ".txt", FileAccess.WRITE)
	if file != null:
		file.store_string(text + "\n")
		file.close()
	file = FileAccess.open(base + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"world": _world, "args": " ".join(_bench_args), "frames": _frames,
				"frame_ms": _frame_sum.x * 1000.0 / n, "process_ms": _frame_sum.y * 1000.0 / n,
				"physics_ms": _frame_sum.z * 1000.0 / n, "functions": rows, "servers": _servers}, "\t"))
		file.close()
	print("Profile: wrote %s.txt" % base)
	if _frames == 0:
		_exit = 1
		printerr("Profile: no frames were profiled (did the bench reach its measuring?)")


## What the slowest ticks spend over the average tick: the slowest `_spikes`
## share of frames by physics time, each function's own time in them
## against its own time in every frame (ms a frame).
func _spike_lines() -> Array[String]:
	var order := range(_frame_rows.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _frame_rows[a][0] > _frame_rows[b][0])
	var count := maxi(int(_frame_rows.size() * _spikes), 1)
	var spike_sum := {}
	var all_sum := {}
	var spike_physics := 0.0
	var all_physics := 0.0
	var spike_frame := 0.0
	var all_frame := 0.0
	for i in order.size():
		var row: Array = _frame_rows[order[i]]
		all_physics += float(row[0])
		all_frame += float(row[2])
		var times: Dictionary = row[1]
		for id: int in times:
			all_sum[id] = float(all_sum.get(id, 0.0)) + float(times[id])
			if i < count:
				spike_sum[id] = float(spike_sum.get(id, 0.0)) + float(times[id])
		if i < count:
			spike_physics += float(row[0])
			spike_frame += float(row[2])
	var n := float(_frame_rows.size())
	var lines: Array[String] = []
	lines.append("The slowest %d ticks (%.1f%%): physics %.2f ms against %.2f ms on average, the slowest %.2f ms."
			% [count, _spikes * 100.0, spike_physics * 1000.0 / count, all_physics * 1000.0 / n, float(_frame_rows[order[0]][0]) * 1000.0])
	lines.append("  ticks by physics time: middle %.2f ms, 1%% slowest %.2f ms, 0.1%% slowest %.2f ms"
			% [float(_frame_rows[order[order.size() / 2]][0]) * 1000.0, float(_frame_rows[order[order.size() / 100]][0]) * 1000.0,
			float(_frame_rows[order[order.size() / 1000]][0]) * 1000.0])
	lines.append("  their frames: %.2f ms against %.2f ms on average" % [spike_frame * 1000.0 / count, all_frame * 1000.0 / n])
	lines.append("Script functions by what they spend more in those ticks (ms: in them, on average, more):")
	var spike_script := 0.0
	var all_script := 0.0
	for id: int in all_sum:
		spike_script += float(spike_sum.get(id, 0.0))
		all_script += float(all_sum[id])
	lines.append("  script functions' own time in them: %.2f ms against %.2f ms on average"
			% [spike_script * 1000.0 / count, all_script * 1000.0 / n])
	var rows := []
	for id: int in all_sum:
		var in_spikes := float(spike_sum.get(id, 0.0)) * 1000.0 / count
		var average := float(all_sum[id]) * 1000.0 / n
		rows.append([in_spikes - average, in_spikes, average, _short(String(_signatures.get(id, "?")))])
	rows.sort_custom(func(a, b) -> bool: return a[0] > b[0])
	for row: Array in rows.slice(0, _top):
		lines.append("  %6.3f  %6.3f  %+6.3f  %s" % [row[1], row[2], row[0], row[3]])
	return lines


func _short(signature: String) -> String:
	# "res://core/actor/actor.gd::123::_physics_process" -> "actor.gd:123 _physics_process"
	var parts := signature.split("::")
	if parts.size() >= 3:
		return "%s:%s %s" % [parts[0].get_file(), parts[1], parts[2]]
	return signature


func _send(command: String, data: Array) -> void:
	if OS.has_environment("ARES_PROFILE_DEBUG"):
		print("Profile: send %s %s to thread %d" % [command, data, _thread])
	if _peer == null:
		return
	var bytes := var_to_bytes([command, _thread, data])
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, bytes.size())
	_peer.put_data(head + bytes)


func _stop(code: int) -> void:
	_exit = code
	_done = true


func _finalize() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
