extends Node
## Crash reporting for testers and servers (the `CrashReport` autoload).
##
## When a script or the engine reports an error, or the game crashed last
## time it ran, this sends a short report to Sentry (sentry.io, its free
## tier) so the problem shows up there with its stack, the build and the
## machine, without the tester having to write anything. It speaks Sentry's
## plain web protocol (an "envelope" per report) from GDScript, so it needs
## no native library: it ships inside the pack, reaches an installed game
## with the self-updater, and runs the same on a headless server.
##
## What it catches:
## - Errors while the game runs: every error the engine or a script logs
##   (`Watch`, a `Logger`), with the script stack where there is one. Each
##   spot is sent once a run, at most `max_events` a run and one every
##   `send_every` seconds, so an error that repeats every frame is one report.
## - A crash: a run that never shut down leaves its marker under `RUN_DIR`
##   (one per process, so a server and a game on one computer keep apart),
##   touched every `heartbeat_every` seconds while it runs. A marker nobody
##   has touched for `ALIVE_WINDOW` seconds is a dead run's (Godot can only
##   ask whether its own child processes run).
##   The next launch finds it, reads the crashed run's log (Godot writes its
##   crash backtrace there) and sends it as a fatal report with that log
##   attached. A game closed without a crash banner (killed while frozen, the
##   power cut) is sent as a warning; a server's is not, since stopping a
##   container ends it the same way.
##
## Privacy: no account, name, address or id of the player or the computer is
## sent. Paths under the player's home folder and the game's save folder, IP
## and email addresses are blanked from every text and log (`scrub`). A
## player turns it off on the phone (Settings › System, "crash_reports" in
## `GameSettings`), which this reads from the saved settings before each
## report, so it holds from the very first report of a launch.
##
## Where reports go: the address (the DSN) is never in the code. The release
## workflow stamps it into `DSN_SETTING` from the repository secret
## `SENTRY_DSN`, and a server can be given one in the environment
## (`DSN_ENV`), which wins. With neither (the editor, tests, a pull
## request's build) this does nothing at all: no logger, no marker.
##
## This is an autoload loaded right after `Boot` and `Updater`, so it must
## not use any project class either (`Boot` explains why).

const BugReportScript := preload("res://core/report/bug_report.gd")
const SafeFile := preload("res://core/account/safe_file.gd")

## Where the release workflow stamps the DSN (`windows-client.yml`).
const DSN_SETTING := "ares/report/sentry_dsn"
## An environment variable that gives a server (or anyone) the DSN.
const DSN_ENV := "VERGE_SENTRY_DSN"
const BUILD_SETTING := "ares/build/number"
const COMMIT_SETTING := "ares/build/commit"
## The phone setting that turns reports off (`GameSettings.SCHEMA`) and the
## file it is saved in (`GameSettings.SAVE_PATH`).
const OPT_KEY := "crash_reports"
const SETTINGS_PATH := "user://settings.json"
## One marker per running process (`run-<pid>.json`), removed on a clean exit.
const RUN_DIR := "user://crash"
const CLIENT := "verge-crash-report/1.0"
## Seconds a marker may go untouched before its run counts as dead.
const ALIVE_WINDOW := 30.0
## How much of a crashed run's log goes with its report, from its end.
const CRASH_LOG_TAIL := 256_000
## How much of this run's log goes with an error's report.
const ERROR_LOG_TAIL := 48_000
## The words Godot's crash handler writes to the log.
const CRASH_BANNER := "Program crashed"
## Error kinds, by `Logger.ErrorType`.
const KINDS := ["Engine error", "Warning", "Script error", "Shader error"]

## Most reports one run sends, and seconds between two.
var max_events := 25
var send_every := 2.0
## Seconds between touches of this run's marker, well inside `ALIVE_WINDOW`.
var heartbeat_every := 10.0
## Seconds to hold off after Sentry says too many (429) with no Retry-After.
var back_off := 60.0
## Plain facts about where the player is (`Main.report_context`), added to
## each report. Set by `Main` on a client; a server has none.
var context_source: Callable
## "playtest", "dev", "server", "accounts" or "local".
var environment := ""
## Where markers go (tests point it elsewhere).
var run_dir := RUN_DIR
## Where the saved settings are read from (tests point it elsewhere).
var settings_path := SETTINGS_PATH

## The parsed DSN (`parse_dsn`), empty when reports are off for this build.
var _dsn := {}
var _watch: Watch
var _sent := 0
var _next_send := 0.0
var _outbox: Array[PackedByteArray] = []
var _http: HTTPRequest
var _marker := ""
var _next_beat := 0.0
## Whether the second look for dead runs (one that died just before this
## launch, whose marker was still fresh) is still to come.
var _look_again := true
var _tags := {}


## Catches every error logged, from any thread: keeps a plain copy of the
## first of each spot for `CrashReport` to send from the main thread.
class Watch extends Logger:
	var mutex := Mutex.new()
	var seen := {}
	var queue: Array[Dictionary] = []
	## No more spots are kept once this many have been seen.
	var most := 25
	## Set while the reporter itself runs, so its own trouble is not reported.
	var quiet := false

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == 1 or quiet:  # ERROR_TYPE_WARNING
			return
		var key := "%s:%d:%s" % [file, line, code.left(80)]
		mutex.lock()
		var known := seen.has(key) or seen.size() >= most
		if not known:
			seen[key] = true
		mutex.unlock()
		if known:
			return
		var traces: Array = []
		for trace in script_backtraces:
			if trace == null or trace.is_empty():
				continue
			var frames: Array = []
			for index in trace.get_frame_count():
				frames.append({"function": trace.get_frame_function(index), "file": trace.get_frame_file(index),
						"line": trace.get_frame_line(index)})
			traces.append(frames)
		var error := {"function": function, "file": file, "line": line, "code": code, "rationale": rationale,
				"kind": error_type, "traces": traces, "time": Time.get_unix_time_from_system()}
		mutex.lock()
		queue.append(error)
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	## The errors kept since the last call.
	func take() -> Array[Dictionary]:
		mutex.lock()
		var out := queue
		queue = []
		mutex.unlock()
		return out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	environment = environment_for(OS.get_cmdline_user_args(), OS.has_feature("playtest"), OS.has_feature("template"))
	_dsn = parse_dsn(dsn_text())
	if _dsn.is_empty():
		return
	_tags = tags_for(OS.get_cmdline_user_args())
	_watch = Watch.new()
	_watch.most = max_events
	OS.add_logger(_watch)
	check_last_run()
	_marker = write_marker(run_dir)
	set_process(true)


func _exit_tree() -> void:
	# A clean exit: this run did not crash.
	if _marker != "":
		DirAccess.remove_absolute(_marker)
		_marker = ""
	if _watch != null:
		OS.remove_logger(_watch)
		_watch = null


## True when this build sends reports (it has a DSN).
func active() -> bool:
	return not _dsn.is_empty()


## The DSN for this run: the environment's, else the stamped one, else "".
static func dsn_text() -> String:
	var from_env := OS.get_environment(DSN_ENV).strip_edges()
	if from_env != "":
		return from_env
	return str(ProjectSettings.get_setting(DSN_SETTING, "")).strip_edges()


## A Sentry DSN (`https://<key>@<host>/<project>`) as the parts a report
## needs: "url" (where envelopes go), "key" and "dsn". Empty if it is not one.
static func parse_dsn(text: String) -> Dictionary:
	var scheme_end := text.find("://")
	if scheme_end <= 0:
		return {}
	var scheme := text.left(scheme_end)
	if scheme != "https" and scheme != "http":
		return {}
	var rest := text.substr(scheme_end + 3)
	var at := rest.find("@")
	var slash := rest.find("/")
	if at <= 0 or slash < at:
		return {}
	var key := rest.left(at).get_slice(":", 0)
	var host := rest.substr(at + 1, slash - at - 1)
	var path := rest.substr(slash + 1).trim_suffix("/")
	var project := path.get_file()
	var prefix := path.get_base_dir()
	if key == "" or host == "" or project == "" or not project.is_valid_int():
		return {}
	var base := "%s://%s/%s" % [scheme, host, (prefix + "/") if prefix != "" else ""]
	return {"url": "%sapi/%s/envelope/" % [base, project], "key": key, "dsn": text}


## Which kind of run this is, as Sentry's environment.
static func environment_for(args: PackedStringArray, playtest: bool, exported: bool) -> String:
	if "--account-service" in args:
		return "accounts"
	if "--server" in args:
		return "server"
	if not exported:
		return "local"
	return "playtest" if playtest else "dev"


## Tags every report of this run carries: the world a server runs.
static func tags_for(args: PackedStringArray) -> Dictionary:
	var tags := {}
	for flag in ["--only", "--world"]:
		var at := args.find(flag)
		if at >= 0 and at + 1 < args.size():
			tags["world"] = args[at + 1]
	if "--cluster" in args:
		tags["cluster"] = "yes"
	return tags


## Whether the player lets reports go: the phone's setting as saved, on
## unless they turned it off. A server always does.
func allowed() -> bool:
	if environment == "server" or environment == "accounts":
		return true
	return opted_in(settings_path)


static func opted_in(path: String) -> bool:
	if not SafeFile.exists(path):
		return true
	var data: Variant = SafeFile.read_json(path)
	if typeof(data) != TYPE_DICTIONARY:
		return true
	return bool((data as Dictionary).get(OPT_KEY, true))


func _process(_delta: float) -> void:
	if _watch != null:
		var errors := _watch.take()
		if not errors.is_empty():
			_watch.quiet = true
			for error: Dictionary in errors:
				if _sent < max_events and allowed():
					_queue(error_event(error, _context()), {"this-run.log": _log_tail(current_log(), ERROR_LOG_TAIL)})
			_watch.quiet = false
	var now := Time.get_ticks_msec() / 1000.0
	if _marker != "" and now >= _next_beat:
		_next_beat = now + heartbeat_every
		touch_marker(_marker)
		if _look_again and now > ALIVE_WINDOW + heartbeat_every:
			_look_again = false
			check_last_run()
	if _http == null and not _outbox.is_empty() and now >= _next_send:
		_post(_outbox.pop_front())
		_next_send = now + send_every


func _context() -> Dictionary:
	if not context_source.is_valid():
		return {}
	var context: Variant = context_source.call()
	if typeof(context) != TYPE_DICTIONARY:
		return {}
	var out := {}
	for key: Variant in (context as Dictionary).keys():
		if str(key) != "last_life":
			out[str(key)] = scrub(str(context[key]))
	return out


func _queue(event: Dictionary, attachments: Dictionary) -> void:
	_sent += 1
	event.merge(common(environment, _tags), false)
	_outbox.append(envelope(event, _dsn.get("dsn", ""), attachments))


func _post(body: PackedByteArray) -> void:
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	add_child(_http)
	_http.request_completed.connect(_on_posted)
	var headers := PackedStringArray(["Content-Type: application/x-sentry-envelope",
			"X-Sentry-Auth: Sentry sentry_version=7, sentry_client=%s, sentry_key=%s" % [CLIENT, _dsn.get("key", "")]])
	if _watch != null:
		_watch.quiet = true
	var error := _http.request_raw(str(_dsn.get("url", "")), headers, HTTPClient.METHOD_POST, body)
	if _watch != null:
		_watch.quiet = false
	if error != OK:
		_http.queue_free()
		_http = null


func _on_posted(result: int, code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 429:
		var wait := back_off
		for header in headers:
			if header.to_lower().begins_with("retry-after:"):
				wait = maxf(1.0, header.get_slice(":", 1).strip_edges().to_float())
		_next_send = Time.get_ticks_msec() / 1000.0 + wait


# --------------------------------------------------------------- crashes ----

## Looks for a run that never shut down and reports it. Each marker left by
## a process no longer running is removed; the newest is reported.
## `now` (Unix seconds) stands in for the time, for tests.
func check_last_run(now := -1.0) -> void:
	var stale := stale_markers(run_dir, OS.get_process_id(), _marker, now)
	if stale.is_empty():
		return
	var newest: Dictionary = stale[stale.size() - 1]
	for marker: Dictionary in stale:
		DirAccess.remove_absolute(marker["path"])
	if not allowed():
		return
	var log_path := log_of_run(float(newest.get("started", 0.0)))
	var text := ""
	if log_path != "":
		text = _log_tail(log_path, CRASH_LOG_TAIL).get_string_from_utf8()
	var crashed := text.contains(CRASH_BANNER)
	if not crashed and (environment == "server" or environment == "accounts"):
		return
	var event := crash_event(text, newest)
	var attachments := {}
	if text != "":
		attachments["crashed-run.log"] = text.to_utf8_buffer()
	_queue(event, attachments)


## This run's marker: what it is, and when it started. Returns its path.
static func write_marker(dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("run-%d.json" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify({"pid": OS.get_process_id(), "started": Time.get_unix_time_from_system(),
			"build": int(ProjectSettings.get_setting(BUILD_SETTING, 0)),
			"commit": str(ProjectSettings.get_setting(COMMIT_SETTING, "")),
			"args": " ".join(OS.get_cmdline_user_args())}))
	file.close()
	return path


## Tells later launches this run is still going: the marker's file is
## written again as it is, which moves its time.
static func touch_marker(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


## Markers under `dir` left by runs no longer going (untouched for
## `ALIVE_WINDOW` seconds at `now`), oldest first, each with its "path".
## `own_path`, this run's own marker, is never one. Before this run has
## written its own, a marker of `own_pid` is a dead run's however fresh (a
## container restarted at once reuses process ids).
static func stale_markers(dir: String, own_pid: int, own_path := "", now := -1.0) -> Array[Dictionary]:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for name in DirAccess.get_files_at(dir):
		if not name.begins_with("run-") or not name.ends_with(".json"):
			continue
		var path := dir.path_join(name)
		if path == own_path:
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var marker: Dictionary = data if typeof(data) == TYPE_DICTIONARY else {}
		var pid := int(marker.get("pid", name.trim_prefix("run-").trim_suffix(".json").to_int()))
		var fresh := float(FileAccess.get_modified_time(path)) >= now - ALIVE_WINDOW
		if fresh and (pid != own_pid or own_path != ""):
			continue
		marker["path"] = path
		out.append(marker)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("started", 0.0)) < float(b.get("started", 0.0)))
	return out


## The log Godot is writing for this run.
static func current_log() -> String:
	return str(ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"))


## The log of a run that started at `started` (Unix seconds): of the logs
## Godot moved aside (each launch renames the last one with a stamp), the
## first written to after that start with a crash in it, else the first.
static func log_of_run(started: float, current := "") -> String:
	if current == "":
		current = current_log()
	var dir := current.get_base_dir()
	var stem := current.get_file().get_basename()
	var candidates: Array[String] = []
	for name in DirAccess.get_files_at(dir):
		var path := dir.path_join(name)
		if path == current or not name.begins_with(stem) or not name.ends_with(".log"):
			continue
		if FileAccess.get_modified_time(path) + 2 >= int(started):
			candidates.append(path)
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(a) < FileAccess.get_modified_time(b))
	for path in candidates:
		if _log_tail(path, CRASH_LOG_TAIL).get_string_from_utf8().contains(CRASH_BANNER):
			return path
	return candidates[0] if not candidates.is_empty() else ""


static func _log_tail(path: String, most: int) -> PackedByteArray:
	if path == "" or not FileAccess.file_exists(path):
		return PackedByteArray()
	return scrub(BugReportScript.tail(path, most).get_string_from_utf8()).to_utf8_buffer()


## Godot's crash banner in a log, as its parts: "signal" (the line saying
## how it crashed), "engine" (the C++ frames as written) and "script" (the
## GDScript frames: function, file, line), each most recent first.
static func parse_crash(text: String) -> Dictionary:
	var out := {"signal": "", "engine": [], "script": []}
	var at := text.rfind(CRASH_BANNER)
	if at < 0:
		return out
	var lines := text.substr(text.rfind("\n", at) + 1).split("\n")
	out["signal"] = lines[0].strip_edges()
	var script_frame := RegEx.create_from_string("^\\s*\\[(\\d+)\\]\\s+(.+?)\\s+\\((.+):(\\d+)\\)\\s*$")
	var engine_frame := RegEx.create_from_string("^\\s*\\[(\\d+)\\]\\s+(.+)$")
	var section := ""
	for line in lines:
		if line.contains("Dumping the backtrace"):
			section = "engine"
		elif line.contains("GDScript backtrace"):
			section = "script"
		elif line.contains("END OF"):
			section = ""
		elif section == "script":
			var found := script_frame.search(line)
			if found != null:
				(out["script"] as Array).append({"function": found.get_string(2), "file": found.get_string(3),
						"line": found.get_string(4).to_int()})
		elif section == "engine":
			var found := engine_frame.search(line)
			if found != null:
				(out["engine"] as Array).append(found.get_string(2).strip_edges())
	return out


# ---------------------------------------------------------------- events ----

## A crashed (or never closed) run's report, from its log's text and marker.
static func crash_event(log_text: String, marker: Dictionary) -> Dictionary:
	var crash := parse_crash(log_text)
	var frames: Array = []
	var script: Array = crash["script"]
	for index in range(script.size() - 1, -1, -1):
		frames.append(_frame(script[index]["function"], script[index]["file"], script[index]["line"]))
	var engine: Array = crash["engine"]
	for index in range(engine.size() - 1, -1, -1):
		frames.append({"function": scrub(str(engine[index])), "in_app": false})
	var crashed: bool = crash["signal"] != ""
	var exception := {"type": "Crash" if crashed else "Closed without shutting down",
			"value": scrub(crash["signal"]) if crashed
					else "The last run ended without closing (a crash with no banner, a freeze that was killed, or the power).",
			"mechanism": {"type": "godot.crash", "handled": false}}
	if not frames.is_empty():
		exception["stacktrace"] = {"frames": frames}
	var event := new_event("fatal" if crashed else "warning")
	event["exception"] = {"values": [exception]}
	var build := int(marker.get("build", 0))
	if build > 0:
		event["release"] = "verge@%d" % build
	event["extra"] = {"crashed_run_started": Time.get_datetime_string_from_unix_time(int(marker.get("started", 0.0)), true),
			"crashed_run_args": scrub(str(marker.get("args", "")))}
	if not crashed:
		event["fingerprint"] = ["closed-without-shutting-down"]
	return event


## An error's report, from what `Watch` kept.
static func error_event(error: Dictionary, context: Dictionary) -> Dictionary:
	var kind := int(error.get("kind", 0))
	var file := str(error.get("file", ""))
	var line := int(error.get("line", 0))
	var function := str(error.get("function", ""))
	var frames: Array = []
	var traces: Array = error.get("traces", [])
	for trace: Array in traces:
		for index in range(trace.size() - 1, -1, -1):
			var frame: Dictionary = trace[index]
			frames.append(_frame(frame["function"], frame["file"], frame["line"]))
	# Where the engine raised it, when that is not already the last script frame.
	if not file.begins_with("res://") or frames.is_empty():
		frames.append(_frame(function, file, line))
	var rationale := str(error.get("rationale", "")).strip_edges()
	var code := str(error.get("code", "")).strip_edges()
	var value := rationale if rationale != "" else code
	var event := new_event("error")
	event["exception"] = {"values": [{"type": KINDS[clampi(kind, 0, KINDS.size() - 1)], "value": scrub(value).left(1000),
			"mechanism": {"type": "godot.logger", "handled": true},
			"stacktrace": {"frames": frames}}]}
	if code != "" and code != value:
		context["condition"] = scrub(code).left(500)
	if not context.is_empty():
		event["extra"] = context
	return event


static func _frame(function: Variant, file: Variant, line: Variant) -> Dictionary:
	var path := scrub(str(file))
	return {"function": str(function), "filename": path, "abs_path": path, "lineno": int(line),
			"in_app": path.begins_with("res://")}


static func new_event(level: String) -> Dictionary:
	# Never the global random numbers: a map laid out from them would shift.
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	return {"event_id": id, "timestamp": Time.get_unix_time_from_system(), "platform": "other",
			"level": level, "logger": "godot"}


## What every report of a run carries: the build, the kind of run and the
## machine (its system, processor and graphics, never its name).
static func common(environment: String, tags: Dictionary) -> Dictionary:
	var build := int(ProjectSettings.get_setting(BUILD_SETTING, 0))
	var commit := str(ProjectSettings.get_setting(COMMIT_SETTING, ""))
	var version: Dictionary = Engine.get_version_info()
	var all_tags := {"commit": commit if commit != "" else "none"}
	all_tags.merge(tags)
	var contexts := {
		"os": {"name": OS.get_name(), "version": OS.get_version()},
		"runtime": {"name": "Godot", "version": str(version.get("string", ""))},
		"device": {"processor_count": OS.get_processor_count(), "cpu_description": OS.get_processor_name(),
				"memory_size": int(OS.get_memory_info().get("physical", 0))},
	}
	var gpu := RenderingServer.get_video_adapter_name()
	if gpu != "":
		contexts["gpu"] = {"name": gpu, "vendor_name": RenderingServer.get_video_adapter_vendor(),
				"api_type": RenderingServer.get_current_rendering_method()}
	return {"release": "verge@%d" % build if build > 0 else "verge@local", "environment": environment,
			"tags": all_tags, "contexts": contexts}


## A report as Sentry's envelope: a header line, then the event and each
## attachment as an item (a header line with its length, then its bytes).
static func envelope(event: Dictionary, dsn: String, attachments: Dictionary) -> PackedByteArray:
	var body := PackedByteArray()
	var header := {"event_id": event.get("event_id", ""), "sent_at": Time.get_datetime_string_from_system(true) + "Z"}
	if dsn != "":
		header["dsn"] = dsn
	body.append_array((JSON.stringify(header) + "\n").to_utf8_buffer())
	var payload := JSON.stringify(event).to_utf8_buffer()
	body.append_array((JSON.stringify({"type": "event", "length": payload.size()}) + "\n").to_utf8_buffer())
	body.append_array(payload)
	body.append_array("\n".to_utf8_buffer())
	for name: String in attachments.keys():
		var data: PackedByteArray = attachments[name]
		if data.is_empty():
			continue
		body.append_array((JSON.stringify({"type": "attachment", "length": data.size(), "filename": name,
				"content_type": "text/plain"}) + "\n").to_utf8_buffer())
		body.append_array(data)
		body.append_array("\n".to_utf8_buffer())
	return body


# --------------------------------------------------------------- privacy ----

## `text` with nothing personal left in it: the player's home folder and
## the game's save folder become "~" and "user://", the account name in any
## other path is blanked, IP and email addresses are masked, and so is
## anything that could sign in as them (`BugReport.blank_secrets`).
static func scrub(text: String) -> String:
	if text == "":
		return text
	var data := OS.get_user_data_dir()
	for path in [data, data.replace("/", "\\")]:
		if path.length() > 3:
			text = text.replace(path, "user:/")
	for home in [OS.get_environment("USERPROFILE"), OS.get_environment("HOME")]:
		if home.length() > 3:
			for form in [home, home.replace("\\", "/")]:
				text = text.replace(form + "/", "~/").replace(form + "\\", "~\\")
	text = _user_dir_re.sub(text, "$1<user>", true)
	text = _email_re.sub(text, "<email>", true)
	text = _ipv4_re.sub(text, "<ip>", true)
	text = _ipv6_re.sub(text, "<ip>", true)
	return BugReportScript.blank_secrets(text)


static var _user_dir_re := RegEx.create_from_string("(?i)([\\\\/](?:Users|home)[\\\\/])[^\\\\/\\s\"']+")
static var _email_re := RegEx.create_from_string("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
static var _ipv4_re := RegEx.create_from_string("\\b(?:\\d{1,3}\\.){3}\\d{1,3}\\b")
static var _ipv6_re := RegEx.create_from_string("(?i)\\b(?:[0-9a-f]{1,4}:){3,7}[0-9a-f]{1,4}\\b")
