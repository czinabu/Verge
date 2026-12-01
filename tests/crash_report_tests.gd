extends RefCounted
## Crash reporting (`core/report/crash_report.gd`, the `CrashReport`
## autoload): reading the address, what a report carries and how it is
## packed for Sentry, nothing personal in it, a crashed run found on the next
## launch, errors kept once a spot, the phone's switch, and the release
## build's wiring. Nothing leaves this machine: no test build has an address.

const CrashReportScript := preload("res://core/report/crash_report.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const DIR := "user://test_crash"
const LOGS := "user://test_crash_logs"
## A process id no test machine is running.
const DEAD_PID := 2000000000

const CRASH_LOG := """Godot Engine v4.7.stable.official - https://godotengine.org
Loading the plaza
================================================================
handle_crash: Program crashed with signal 11
Engine version: Godot Engine v4.7.stable.official (abc123)
Dumping the backtrace. Please include this when reporting the bug to the project developer.
[1] /lib/x86_64-linux-gnu/libc.so.6(+0x42520) [0x7f0000042520]
[2] Verge(+0x1234) [0x550000001234]
-- END OF C++ BACKTRACE --
================================================================
GDScript backtrace (most recent call first):
    [0] _boom (res://core/raid/raid.gd:120)
    [1] _process (res://core/main.gd:300)
-- END OF GDSCRIPT BACKTRACE --
================================================================
"""


static func run(t: Node) -> void:
	print("Crash reports: address, contents, privacy, crashed runs")
	_check_address(t)
	_check_envelope(t)
	_check_privacy(t)
	_check_crash(t)
	_check_errors(t)
	_check_last_run(t)
	_check_switch_and_wiring(t)


static func _check_address(t: Node) -> void:
	var dsn: Dictionary = CrashReportScript.parse_dsn("https://abc123@o45.ingest.us.sentry.io/678")
	t.check(dsn.get("url", "") == "https://o45.ingest.us.sentry.io/api/678/envelope/" and dsn.get("key", "") == "abc123",
			"a Sentry address gives where reports go and the key they carry")
	var prefixed: Dictionary = CrashReportScript.parse_dsn("http://key@localhost:9000/sub/9")
	t.check(prefixed.get("url", "") == "http://localhost:9000/sub/api/9/envelope/",
			"an address with a port and a path keeps them")
	var bad := 0
	for text in ["", "nonsense", "https://o45.ingest.sentry.io/678", "https://k@host/not-a-number", "ftp://k@h/1"]:
		if not CrashReportScript.parse_dsn(text).is_empty():
			bad += 1
	t.check(bad == 0, "anything that is not a Sentry address turns reports off")
	t.check(CrashReportScript.environment_for(PackedStringArray(["--server", "--only", "plaza"]), true, true) == "server"
			and CrashReportScript.environment_for(PackedStringArray(["--account-service"]), false, true) == "accounts"
			and CrashReportScript.environment_for(PackedStringArray(), true, true) == "playtest"
			and CrashReportScript.environment_for(PackedStringArray(), false, true) == "dev"
			and CrashReportScript.environment_for(PackedStringArray(), false, false) == "local",
			"each report says which kind of run sent it")
	t.check(CrashReportScript.tags_for(PackedStringArray(["--server", "--only", "ashfront", "--cluster"]))
			== {"world": "ashfront", "cluster": "yes"}, "a server's reports say which world it runs")


static func _check_envelope(t: Node) -> void:
	var event: Dictionary = CrashReportScript.new_event("error")
	event.merge(CrashReportScript.common("playtest", {"world": "plaza"}))
	t.check(str(event.event_id).length() == 32 and event.level == "error" and event.environment == "playtest"
			and event.tags.get("world", "") == "plaza" and event.contexts.has("os") and event.contexts.has("runtime")
			and str(event.release).begins_with("verge@"),
			"a report carries its id, level, build, kind of run and the machine")
	t.check(not event.has("user") and not event.has("server_name"),
			"a report names no player and no computer")
	var log_text := "line one\nline two\n"
	var body: PackedByteArray = CrashReportScript.envelope(event, "https://k@h/1",
			{"this-run.log": log_text.to_utf8_buffer(), "empty.log": PackedByteArray()})
	var text := body.get_string_from_utf8()
	var lines := text.split("\n")
	var header: Variant = JSON.parse_string(lines[0])
	var item: Variant = JSON.parse_string(lines[1])
	t.check(header is Dictionary and header.get("event_id", "") == event.event_id and header.get("dsn", "") == "https://k@h/1"
			and item is Dictionary and item.get("type", "") == "event"
			and int(item.get("length", -1)) == lines[2].to_utf8_buffer().size()
			and JSON.parse_string(lines[2]) is Dictionary,
			"the envelope is a header, then the event with its length in bytes")
	var attach := RegEx.create_from_string("\\{[^\\n]*\"type\":\"attachment\"[^\\n]*\\}\\n")
	var found := attach.search(text)
	var attach_head: Variant = JSON.parse_string(found.get_string().strip_edges()) if found != null else null
	t.check(attach_head is Dictionary and attach_head.get("filename", "") == "this-run.log"
			and int(attach_head.get("length", -1)) == log_text.to_utf8_buffer().size()
			and text.contains(log_text) and not text.contains("empty.log"),
			"a log goes with it as an attachment of its own length, and an empty one is left out")


static func _check_privacy(t: Node) -> void:
	var data := OS.get_user_data_dir()
	t.check(CrashReportScript.scrub(data + "/logs/godot.log") == "user://logs/godot.log",
			"the save folder's path is written as user://")
	var windows: String = CrashReportScript.scrub("Could not open C:\\Users\\someone\\Desktop\\Verge\\Verge.pck")
	var unix: String = CrashReportScript.scrub("open /home/someone/games/verge failed")
	t.check(not windows.contains("someone") and windows.contains("<user>")
			and not unix.contains("someone") and unix.contains("<user>"),
			"the account name in a path is blanked")
	var home := OS.get_environment("HOME")
	if home.length() > 3:
		t.check(not CrashReportScript.scrub("at " + home + "/x").contains(home), "the home folder is blanked")
	var net: String = CrashReportScript.scrub("peer 4 joined from 192.168.1.20:24565, mail pat@example.com, v6 fe80:0:0:0:1ff:fe23:4567:890a")
	t.check(not net.contains("192.168") and not net.contains("pat@example.com") and not net.contains("fe80")
			and net.contains("<ip>") and net.contains("<email>") and net.contains("24565"),
			"IP and email addresses are masked")
	t.check(CrashReportScript.scrub("res://core/main.gd:300 at 20:26:23, Godot 4.7.stable")
			== "res://core/main.gd:300 at 20:26:23, Godot 4.7.stable",
			"game paths, times and versions are left as they are")


static func _check_crash(t: Node) -> void:
	var crash: Dictionary = CrashReportScript.parse_crash(CRASH_LOG)
	t.check(str(crash.signal).contains("signal 11") and crash.engine.size() == 2 and crash.script.size() == 2
			and crash.script[0].file == "res://core/raid/raid.gd" and crash.script[0].line == 120,
			"Godot's crash banner gives how it crashed, the engine's frames and the script's")
	var event: Dictionary = CrashReportScript.crash_event(CRASH_LOG, {"build": 412, "started": 1700000000.0})
	var exception: Dictionary = event.exception.values[0]
	var frames: Array = exception.stacktrace.frames
	t.check(event.level == "fatal" and exception.type == "Crash" and event.release == "verge@412"
			and frames.size() == 4 and frames[0].filename == "res://core/main.gd" and frames[1].lineno == 120
			and frames[1].in_app and not frames[3].in_app and str(frames[3].function).contains("libc"),
			"a crash is a fatal report of the crashed build, its frames oldest first, the engine's last")
	var closed: Dictionary = CrashReportScript.crash_event("", {})
	t.check(closed.level == "warning" and closed.get("fingerprint", []) == ["closed-without-shutting-down"]
			and not closed.exception.values[0].has("stacktrace"),
			"a run that only failed to close is one warning, all such runs grouped together")
	t.check(CrashReportScript.parse_crash("all quiet").signal == "", "a log with no crash gives no crash")


static func _check_errors(t: Node) -> void:
	var error := {"function": "get_node", "file": "scene/main/node.cpp", "line": 1800, "code": "",
			"rationale": "Node not found: \"Hud\" (relative to \"/root/Main\").", "kind": 0,
			"traces": [[{"function": "_boom", "file": "res://a.gd", "line": 5},
					{"function": "_process", "file": "res://b.gd", "line": 9}]]}
	var event: Dictionary = CrashReportScript.error_event(error, {"place": "home base"})
	var exception: Dictionary = event.exception.values[0]
	var frames: Array = exception.stacktrace.frames
	t.check(event.level == "error" and exception.type == "Engine error" and str(exception.value).contains("Node not found")
			and frames.size() == 3 and frames[0].filename == "res://b.gd" and frames[1].filename == "res://a.gd"
			and frames[2].filename == "scene/main/node.cpp" and not frames[2].in_app
			and event.extra.get("place", "") == "home base",
			"an error carries its message, the script's frames and where the engine raised it, and the place")
	var script_error := {"function": "_boom", "file": "res://a.gd", "line": 5, "code": "", "rationale": "Invalid call",
			"kind": 2, "traces": [[{"function": "_boom", "file": "res://a.gd", "line": 5}]]}
	var script_frames: Array = CrashReportScript.error_event(script_error, {}).exception.values[0].stacktrace.frames
	t.check(script_frames.size() == 1, "a script's own error is not given its line twice")

	var watch := CrashReportScript.Watch.new()
	watch.most = 3
	var none: Array[ScriptBacktrace] = []
	for i in 50:
		watch._log_error("f", "res://spam.gd", 10, "", "every frame", false, 0, none)
	watch._log_error("f", "res://spam.gd", 11, "", "another spot", false, 2, none)
	watch._log_error("f", "res://spam.gd", 12, "", "only a warning", false, 1, none)
	var kept := watch.take()
	t.check(kept.size() == 2 and watch.take().is_empty(), "an error that repeats is kept once, and warnings are not kept")
	for line in [20, 21, 22, 23]:
		watch._log_error("f", "res://spam.gd", line, "", "new spot", false, 0, none)
	t.check(watch.take().size() == 1, "no more spots are kept past a run's most")
	watch.quiet = true
	watch._log_error("f", "res://other.gd", 1, "", "while sending", false, 0, none)
	t.check(watch.take().is_empty(), "the reporter's own trouble while it sends is not reported")


static func _check_last_run(t: Node) -> void:
	_clear(DIR)
	_clear(LOGS)
	DirAccess.make_dir_recursive_absolute(DIR)
	DirAccess.make_dir_recursive_absolute(LOGS)
	var own: String = CrashReportScript.write_marker(DIR)
	t.check(FileAccess.file_exists(own) and own.ends_with("run-%d.json" % OS.get_process_id()),
			"a running game leaves a marker of its own")
	var now := Time.get_unix_time_from_system()
	t.check(CrashReportScript.stale_markers(DIR, -1).is_empty(),
			"a marker touched lately is a run still going, not a crash")
	t.check(CrashReportScript.stale_markers(DIR, -1, "", now + 3600.0).size() == 1,
			"a marker nobody touched for a while is a dead run's")
	t.check(CrashReportScript.stale_markers(DIR, OS.get_process_id()).size() == 1,
			"before this run writes its own, a marker under its process id is an earlier, dead run's")
	t.check(CrashReportScript.stale_markers(DIR, OS.get_process_id(), own, now + 3600.0).is_empty(),
			"this run's own marker is never taken for a dead one")
	DirAccess.remove_absolute(own)
	_write(DIR.path_join("run-%d.json" % DEAD_PID), JSON.stringify({"pid": DEAD_PID, "started": 20.0, "build": 7}))
	_write(DIR.path_join("run-%d.json" % (DEAD_PID + 1)), JSON.stringify({"pid": DEAD_PID + 1, "started": 10.0}))
	var stale: Array[Dictionary] = CrashReportScript.stale_markers(DIR, -1, "", now + 3600.0)
	t.check(stale.size() == 2 and stale[1].get("build", 0) == 7, "dead runs' markers are found, newest last")

	var current := LOGS.path_join("godot.log")
	_write(current, "this run")
	_write(LOGS.path_join("godot2026-01-01T00.00.00.log"), "a quiet run")
	_write(LOGS.path_join("godot2026-01-01T00.10.00.log"), CRASH_LOG)
	t.check(CrashReportScript.log_of_run(0.0, current).ends_with("godot2026-01-01T00.10.00.log"),
			"the crashed run's log is the one with Godot's crash banner")
	t.check(CrashReportScript.log_of_run(Time.get_unix_time_from_system() + 3600.0, current) == "",
			"a log older than the run is not its log")

	var settings := DIR.path_join("settings.json")
	var reporter: Node = CrashReportScript.new()
	reporter.run_dir = DIR
	reporter.settings_path = settings
	reporter.environment = "playtest"
	reporter._dsn = CrashReportScript.parse_dsn("http://k@127.0.0.1:9/1")
	reporter.check_last_run(now + 3600.0)
	t.check(reporter._outbox.size() == 1 and CrashReportScript.stale_markers(DIR, OS.get_process_id()).is_empty(),
			"the next launch reports the dead run once and clears its markers")
	_write(DIR.path_join("run-%d.json" % DEAD_PID), JSON.stringify({"pid": DEAD_PID, "started": 20.0}))
	_write(settings, JSON.stringify({"crash_reports": false}))
	reporter.check_last_run(now + 3600.0)
	t.check(reporter._outbox.size() == 1 and CrashReportScript.stale_markers(DIR, OS.get_process_id()).is_empty(),
			"a player who turned reports off sends nothing, and the marker still goes")
	reporter.environment = "server"
	_write(DIR.path_join("run-%d.json" % DEAD_PID), JSON.stringify({"pid": DEAD_PID, "started": Time.get_unix_time_from_system() + 3600.0}))
	reporter.check_last_run(now + 3600.0)
	t.check(reporter._outbox.size() == 1, "a server stopped without a crash sends nothing")
	reporter.free()
	_clear(DIR)
	_clear(LOGS)


static func _check_switch_and_wiring(t: Node) -> void:
	var path := DIR.path_join("switch.json")
	DirAccess.make_dir_recursive_absolute(DIR)
	t.check(CrashReportScript.opted_in(path), "with no settings saved, reports are on")
	_write(path, JSON.stringify({"crash_reports": false}))
	var off := not CrashReportScript.opted_in(path)
	_write(path, JSON.stringify({"master_volume": 0.5}))
	t.check(off and CrashReportScript.opted_in(path), "the phone's switch, saved off, turns reports off")
	_clear(DIR)
	var row: Dictionary = GameSettings.row_of(CrashReportScript.OPT_KEY)
	t.check(row.get("tab", "") == "system" and row.get("kind", "") == "toggle" and row.get("default", false) == true
			and GameSettings.SAVE_PATH == CrashReportScript.SETTINGS_PATH,
			"the switch is on the phone's System tab, on at first, in the file the reporter reads")
	var project := FileAccess.get_file_as_string("res://project.godot")
	t.check(project.find("Updater=") < project.find("CrashReport=") and project.find("CrashReport=") < project.find("InputSetup="),
			"the reporter starts right after the updater, before the rest of the game")
	t.check(bool(ProjectSettings.get_setting("debug/settings/gdscript/always_track_call_stacks", false)),
			"a release build keeps script stacks, so its reports say where")
	var reporter := t.get_node_or_null("/root/CrashReport")
	if CrashReportScript.dsn_text() == "":
		t.check(reporter != null and not reporter.active() and not reporter.is_processing(),
				"a build without an address reports nothing and watches nothing")
	var workflow := FileAccess.get_file_as_string("res://.github/workflows/windows-client.yml")
	t.check(workflow.contains("secrets.SENTRY_DSN") and workflow.contains("report/sentry_dsn="),
			"the release build stamps the address from the repository secret")
	t.check(not project.contains("sentry_dsn"), "no address is ever written into the project")


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
