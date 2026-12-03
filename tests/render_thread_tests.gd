extends RefCounted
## Godot's renderer runs on a thread of its own by default
## (`rendering/driver/threads/thread_model`), and the phone's Settings ›
## View can switch it off for the next start: `GameSettings` writes the
## project's settings override (`RENDER_THREAD_PATH`), which Godot reads
## before it starts the renderer. `-- --groups render_thread`.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	print("Render thread: on by default, off from the phone")
	var project := ConfigFile.new()
	project.load("res://project.godot")
	t.check(int(project.get_value("rendering", "driver/threads/thread_model.template", 1)) == GameSettings.THREAD_SEPARATE,
			"the shipped game starts the renderer on its own thread")
	t.check(int(project.get_value("rendering", "driver/threads/thread_model", 1)) == GameSettings.THREAD_SAFE
			and int(project.get_value("rendering", "driver/threads/thread_model.dedicated_server", 2)) == GameSettings.THREAD_SAFE,
			"the dedicated server and the editor's program (tests, headless) keep one thread")
	var keys: PackedStringArray = project.get_section_keys("rendering")
	t.check(keys.find("driver/threads/thread_model.dedicated_server") < keys.find("driver/threads/thread_model.template"),
			"the server's setting comes first, so it wins on a server build")
	t.check(str(project.get_value("application", "config/project_settings_override", "")) == GameSettings.RENDER_THREAD_PATH,
			"and reads the phone's choice from the settings override")
	var row := GameSettings.row_of("render_thread")
	t.check(not row.is_empty() and row["tab"] == "view" and row["kind"] == "toggle" and row["default"] == true,
			"Settings › View has the switch, on to start with")
	for on: bool in [true, false]:
		var cfg := ConfigFile.new()
		var parsed := cfg.parse(GameSettings.render_thread_override(on))
		t.check(parsed == OK and int(cfg.get_value("rendering", "driver/threads/thread_model.template", -1)) \
				== (GameSettings.THREAD_SEPARATE if on else GameSettings.THREAD_SAFE),
				"switched %s, the override %s" % ["on" if on else "off", "keeps the thread" if on else "goes back to one thread"])
