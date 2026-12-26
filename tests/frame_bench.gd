extends Node
## Measures what a big battle costs the player's game: frame rate, where the
## frame time goes, and what is drawn. Runs the real game (`Main`, with the
## camera, HUD and nameplates) on Ashfront with a full army, puts the player
## where the fighting is thickest, and samples every frame.
##
##   godot --path . res://tests/frame_bench.tscn -- --mode solo --bots 120
##   godot --path . res://tests/frame_bench.tscn -- --mode online --bots 120
##
## Online it starts a dedicated server process (its log in
## `user://frame_bench_server.log`), joins it as a client once it listens,
## waits for the war to warm up and drops in beside the fighting (the
## server's `ARES_FIGHT_DROP`), then reports the client's frame rate, what
## the server sends it each second, the link (round trip, packets lost),
## whether the server is still running, and every error or warning either
## side logged while measuring (none is the bar). Needs a display (or xvfb) to see rendering costs; it still
## runs headless, where only the game's own processing is measured.
## A run never touches the player's data: it keeps its profile, accounts,
## life log and server log in a folder of its own (`Boot.TEST_FOLDER`),
## and only copies in the player's settings.
## `--view third` measures third person; `--seconds` and `--warmup` set how
## long it measures and how long the armies march first. `--aa <0-4>` and
## `--ink 0|1` pick the edge smoothing and the far-shape outline
## (`GameSettings.ANTI_ALIASING`, `edge_ink`) for this run only, to measure
## what each costs; `--graphics <0-3>` a Graphics quality pick
## (`GameSettings.GRAPHICS`). `--look` dresses the bodies headless too (the art layer
## is off without a screen), to measure what posing them costs the game's
## own processing; `--seed <n>` starts the world from a fixed seed, so two
## builds can be compared on the same battle (with `--fixed-fps 60` the
## steadiest). `--helmet <id>` wears that helmet, so the visor is measured.
## `--world plaza` measures the Concourse with its crowd and `--players <n>`
## stand-ins (`_start_social`), touring its districts (`--spots 2`: only the
## arrival well's two).
## `--probe-arrival` holds the first two views toward the well and samples
## visitor clips, modifiers and gear motion separately (`--probe-frames`).
## Add `--reverse-arrival` to visit the second stop first. `--probe-gear`
## measures idle gear scripts separately, without stepping the scene.
## `--walk-plaza <folder>` replaces timing with a continuous walk under
## player control and checkpoint captures. Use solo, plaza and seed 7.
## `--no-view-budget` runs the view's upkeep every frame (`ViewBudget`), to
## measure what the shared budget saves; the result lists what it ran.
##
## `--outfit <id>` dresses the player and every stand-in in that outfit
## (`Human.OUTFITS`), a different build each in turn, and `--drawn` draws a
## modelled one on the suit instead (`Clothes.enabled`): the two together
## measure what modelled clothes cost. `--stand-ins <n>` puts that many still
## players in front of the player in a world with enemies.
## Pass lines: a hitch is a frame over `HITCH_MS`, and `--max-hitches <n>`
## fails the run (exit 1) on more than that. `--save <file.json>` keeps the
## result, and `--against <file.json>` fails the run when the median or the
## 1% worst frame is slower than that saved result by more than
## `--tolerance` (a share, 0.15 by default). Measure main with `--save`,
## then a change with `--against`, on the same machine and the same flags:
##
##   godot --headless --fixed-fps 60 --path . res://tests/frame_bench.tscn -- --look --seed 7 --save main.json
##   godot --headless --fixed-fps 60 --path . res://tests/frame_bench.tscn -- --look --seed 7 --against main.json

const Human := preload("res://core/visual/human.gd")
const PORT := 25790
## A frame this long or longer is a hitch the player feels (the
## checklist's bar: no hitch over 50 ms in a busy fight).
const HITCH_MS := 50.0
## The renderer's times are read one frame in this many while measuring.
const RENDER_SAMPLE_EVERY := 15
const MainScene := "res://scenes/main.tscn"

var _main: Node
## The world's seed for a solo run (`--seed`), -1 for a random one.
var _main_seed := -1
var _server_pid := -1
## The world measured (`--world`, Ashfront by default).
var _world_id := "ashfront"
## `--tour`: instead of standing by the fighting, the player is carried
## round the map's spots (player spawns, caches, depots) turning slowly, so
## a world with no army is measured everywhere it is played.
var _tour := false
## The last measurement (`_measure`): median and 1% worst frame in ms,
## frames a second and hitches.
var _result := {}
## How many frames each `--probe-process` sample takes (`--probe-frames`).
var _probe_frames := 120
## Every error and warning this game logs while it is measured (`ErrorCount`).
var _errors: ErrorCount
## The started server's log (`--log-file`), read back for its errors.
var _server_log := ""
## Bytes the client took in and sent while measured (`_take_stats`).
var _down_total := 0.0
## Errors and warnings from joining to the end of the drop-in.
var _join_errors: ErrorCount
## The drop-in: how long until the body was here, and the longest frame.
var _drop_took := 0
var _longest_drop_frame := 0
## How many lines the server's log held when the measuring began.
var _server_log_from := 0
var _up_total := 0.0


## Counts errors and warnings (`OS.add_logger`), keeping the first few.
class ErrorCount extends Logger:
	var count := 0
	var first: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		if first.size() < 3:
			var where := ""
			for trace in script_backtraces:
				if not trace.is_empty():
					where += " " + trace.format().strip_edges().replace("\n", " <")
			first.append("%s (%s:%d %s%s)" % [rationale if rationale != "" else code, file, line, function, where])

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := _arg(args, "--mode", "solo")
	var bots := int(_arg(args, "--bots", "120"))
	var seconds := float(_arg(args, "--seconds", "20"))
	var warmup := float(_arg(args, "--warmup", "20"))
	var third := _arg(args, "--view", "first") == "third"
	Profile.persist = false
	# `--no-view-budget`: the view's upkeep every frame, as before the
	# shared budget (`ViewBudget.enabled`), to measure what it saves.
	ViewBudget.enabled = "--no-view-budget" not in args
	# A fresh profile is still on the new player's tour, which keeps it out
	# of full-loot worlds (`Onboarding.locks`): the bench is past it.
	preload("res://core/progression/onboarding.gd").skip(Profile.onboarding)
	# Measured with the worlds' enemies unless `--no-enemies` (`Raid.enemies`),
	# here and in any server this starts.
	Raid.enemies = "--no-enemies" not in args
	OS.set_environment("ARES_ENEMIES", "1" if Raid.enemies else "0")
	# No enemy budget unless `--enemy-cap <n>` asks for one, to measure it.
	OS.set_environment("ARES_ENEMY_CAP", _arg(args, "--enemy-cap", "0"))
	if "--look" in args:
		Look.enabled = true
		# The firing effects too, so their cost is measured (`ShotFx`).
		ShotFx.enabled = true
	# In a window the bodies are dressed as the game does in play; headless
	# at once, so every run has the same battle in the same frames.
	Look.in_play = DisplayServer.get_name() != "headless"
	# `--helmet <id>` wears that helmet (a fresh profile has none), so the
	# visor's readouts are drawn and measured as on a player's own profile.
	var helmet := _arg(args, "--helmet", "")
	if helmet != "":
		Profile.stash.append(helmet)
		Profile.loadout["helmet"] = helmet
	var fixed_seed := int(_arg(args, "--seed", "-1"))
	if fixed_seed >= 0:
		seed(fixed_seed)
		_main_seed = fixed_seed
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(1600, 900))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_world_id = _arg(args, "--world", "ashfront")
	_tour = "--tour" in args or not Raid.enemies
	var world := Worlds.get_world(_world_id)
	if world == null:
		print("Frame bench: no world '%s'" % _world_id)
		_finish(1)
		return
	world.bot_count = bots
	# A steady army for a fair measurement: no war reinforcements on top.
	world.war_reinforcements = 0
	_main = load(MainScene).instantiate()
	add_child(_main)
	await _frames(5)
	var ok := false
	if mode == "online":
		ok = await _start_online(bots, warmup)
	else:
		ok = await _start_solo(warmup)
	if not ok:
		print("Frame bench: could not start (%s)" % mode)
		_finish(1)
		return
	var GameSettings: GDScript = load("res://core/settings/game_settings.gd")
	GameSettings.set("persist", false)
	# `--graphics <0-3>` picks a Graphics quality row (`GameSettings.GRAPHICS`)
	# for this run, before `--aa` and `--ink` change a part of it.
	if _arg(args, "--graphics", "") != "":
		GameSettings.call("set_value", "graphics", int(_arg(args, "--graphics", "")))
	if _arg(args, "--aa", "") != "":
		GameSettings.call("set_value", "anti_aliasing", int(_arg(args, "--aa", "")))
	if _arg(args, "--ink", "") != "":
		GameSettings.call("set_value", "edge_ink", _arg(args, "--ink", "") != "0")
	GameSettings.call("apply_graphics")
	print("Frame bench: viewport ", get_viewport().get_visible_rect().size)
	print("Frame bench: edge smoothing %s, outline %s" % [GameSettings.ANTI_ALIASING[GameSettings.get("anti_aliasing")][0],
			"on" if GameSettings.call("ink_shown") else "off"])
	# The view asked for, either way: online the game can arrive in third
	# person (the view a safe zone keeps), and solo and online must compare.
	if third != _main.controller.is_third_person():
		_main.controller.toggle_view()
	# `--storm` puts the player in the thick of an ash storm (solo), to
	# measure what the weather costs (DESIGN.md "Weather: ash storms").
	if "--storm" in args and mode != "online":
		var raid: Raid = _main.raid
		raid.weather.start()
		raid.weather.centre = Vector3(raid.player.global_position.x, 0.0, raid.player.global_position.z)
		raid.weather.velocity = Vector3(0.01, 0.0, 0.0)
		raid.weather.life = 100000.0
		raid.weather.age = 1000.0
		raid.weather.strength = 1.0
		print("Frame bench: in the thick of an ash storm")
		await _seconds(3.0)
	if "--walk-plaza" in args:
		if _world_id != "plaza" or mode != "solo":
			push_error("--walk-plaza needs --mode solo --world plaza")
			_finish(1)
			return
		var route := preload("res://tests/plaza_walk.gd")
		var passed: bool = await route.walk(_main, _arg(args, "--walk-plaza", ""), third)
		_finish(0 if passed else 1)
		return
	elif "--probe-visitors" in args or "--probe-arrival" in args or "--probe-gear" in args:
		if _visitors.is_empty():
			push_error("Visitor probes need --mode solo --world plaza --players 2 or more")
			_finish(1)
			return
		_probe_frames = maxi(int(_arg(args, "--probe-frames", "120")), 10)
		if not await _probe_visitors(args):
			_finish(1)
			return
	elif "--probe" in args:
		await _probe()
	elif "--probe-process" in args:
		_probe_frames = maxi(int(_arg(args, "--probe-frames", "120")), 10)
		await _probe_process()
	else:
		await _measure(mode, seconds)
		if not _judge(args):
			_finish(1)
			return
	# `--shot <file.png>` saves the last frame, to check the look by eye.
	var shot := _arg(args, "--shot", "")
	if shot != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	_finish(0)


func _start_solo(warmup: float) -> bool:
	_main.raid_seed = _main_seed
	_main.start_raid(_world_id)
	await _frames(5)
	var raid: Raid = _main.raid
	if raid == null or raid.player == null:
		return false
	_toughen(raid.player)
	if raid.world.safe_zone:
		return await _start_social(raid, warmup)
	print("Frame bench: solo, %d bots, marching for %.0f s" % [raid.bots.size(), warmup])
	await _seconds(warmup)
	if _tour:
		_tour_spots = _spots(raid)
		print("Frame bench: touring %d spots in %s" % [_tour_spots.size(), _world_id])
		return true
	# Drop the player beside the thickest fighting, facing it.
	var hot := _hot_spot(raid.bots)
	var out := Vector3(hot.x, 0, hot.z).normalized() if Vector3(hot.x, 0, hot.z).length() > 1.0 else Vector3.FORWARD
	var at := hot + out * 18.0
	if raid.map.has_method("ground_height"):
		at.y = raid.map.call("ground_height", at.x, at.z) + 0.2
	raid.player.global_position = at
	raid.player.velocity = Vector3.ZERO
	_face(hot)
	_stand_in(raid, out)
	await _seconds(2.0)
	return true


## `--stand-ins <n>`: players standing in rows from 4 m in front of the
## player, `out` being the way from the fighting to the player.
func _stand_in(raid: Raid, out: Vector3) -> void:
	var count := int(_arg(OS.get_cmdline_user_args(), "--stand-ins", "0"))
	var side := out.cross(Vector3.UP)
	for i in count:
		var visitor := Actor.new()
		visitor.name = "Visitor%d" % (i + 1)
		visitor.display_name = "Visitor %d" % (i + 1)
		raid.add_child(visitor)
		var at := raid.player.global_position - out * (4.0 + 2.5 * (i / 4)) + side * (((i % 4) - 1.5) * 1.6)
		if raid.map.has_method("ground_height"):
			at.y = raid.map.call("ground_height", at.x, at.z) + 0.2
		visitor.global_position = at
		visitor.cmd.yaw = atan2(-out.x, -out.z)
		_toughen(visitor)
		Loadout.equip(visitor, raid.world.starter_loadout())
		_visitors.append(visitor)
	_dress(raid)


## `--outfit <id>` on the player and the stand-ins, `--drawn` or modelled.
func _dress(raid: Raid) -> void:
	var args := OS.get_cmdline_user_args()
	var outfit := _arg(args, "--outfit", "")
	if outfit == "":
		return
	Human.Clothes.enabled = "--drawn" not in args
	var modelled := 0
	var bodies: Array[Actor] = [raid.player]
	bodies.append_array(_visitors)
	for i in bodies.size():
		var builds: Array = Human.BUILDS.filter(func(b: String) -> bool: return Human.OUTFITS[b].has(outfit))
		var build: String = builds[i % builds.size()]
		Look.set_appearance(bodies[i], {"build": build, "head": outfit, "body": outfit, "legs": outfit, "feet": outfit,
				"skin": i % 6, "style": "parted"})
		modelled += 1 if Human.Clothes.has(outfit, build) else 0
	print("Frame bench: %d players in %s, %d of them modelled" % [bodies.size(), outfit, modelled])


## A safe zone (the Concourse) has no army: its load is its people. Solo
## it gets the view a client gets online (`PlazaView`, with the crowd of
## locals and the War Room) and `--players <n>` stand-ins (32 by default,
## `Main.PLAZA_PLAYERS`) standing where people arrive, stepped as a client
## steps far players, then the player tours its districts (`SOCIAL_SPOTS`).
func _start_social(raid: Raid, warmup: float) -> bool:
	var args := OS.get_cmdline_user_args()
	var view: CanvasLayer = _main.PlazaViewScript.new()
	view.name = "PlazaView"
	view.setup(raid)
	raid.add_child(view)
	_main.plaza_view = view
	var players := int(_arg(args, "--players", str(_main.PLAZA_PLAYERS)))
	# Solo a raid has one player (`add_player` replaces it), so the others
	# are bodies of their own, kitted and standing about the arrival well as
	# people who signed in do, which is what they cost a client's view.
	var well: Vector3 = raid.map.get("ARRIVAL") if raid.map.get("ARRIVAL") != null else Vector3.ZERO
	for i in maxi(players - 1, 0):
		var visitor := Actor.new()
		visitor.name = "Visitor%d" % (i + 1)
		visitor.display_name = "Visitor %d" % (i + 1)
		raid.add_child(visitor)
		var bearing := TAU * i / maxf(players - 1, 1)
		var reach := 12.0 + 6.0 * (i % 4)
		visitor.global_position = well + Vector3(sin(bearing) * reach, 0.5, cos(bearing) * reach)
		visitor.cmd.yaw = bearing
		Loadout.equip(visitor, raid.world.starter_loadout())
		Loadout.arrive_unarmed(visitor)
		visitor.weapons_locked = true
		_visitors.append(visitor)
	_dress(raid)
	# A client steps far players in longer steps (`NetSession._thin`).
	var thin := Timer.new()
	thin.wait_time = 0.5
	thin.autostart = true
	thin.timeout.connect(_thin_visitors.bind(raid))
	add_child(thin)
	print("Frame bench: %s with its locals and %d players, settling for %.0f s" % [raid.world.display_name,
			maxi(players, 1), warmup])
	await _seconds(warmup)
	_tour = true
	_tour_spots.assign(SOCIAL_SPOTS)
	# `--spots <n>`: tour only the first n (2: the arrival well, where the
	# stand-ins stand), to measure or profile the crowd's own cost.
	var spots := int(_arg(args, "--spots", "0"))
	if spots > 0:
		_tour_spots.resize(mini(spots, _tour_spots.size()))
	print("Frame bench: touring %d spots in %s" % [_tour_spots.size(), _world_id])
	return true


var _visitors: Array[Actor] = []


## The stand-ins thinned as a client thins far players (`NetSession._thin`).
func _thin_visitors(raid: Raid) -> void:
	var me := raid.player
	if me == null or not is_instance_valid(me):
		return
	for i in _visitors.size():
		var visitor: Variant = _visitors[i]
		if not is_instance_valid(visitor):
			continue
		var apart := me.global_position.distance_to((visitor as Actor).global_position)
		(visitor as Actor).thin(raid.world.thin_step(apart, (visitor as Actor).at_rest()), i)


## Where a tour of a safe zone stands: the Concourse's arrival well, the
## spire plaza, the fountain on the way to the gates, the gates, Market Row,
## the food court, the civic square and the residences.
const SOCIAL_SPOTS: Array[Vector3] = [Vector3(0, 1, 12), Vector3(9, 1, 30), Vector3(0, 1, -88), Vector3(0, 1, -160),
		Vector3(0, 1, 70), Vector3(70, 1, 8), Vector3(120, 1, 10), Vector3(-120, 1, 6)]


func _start_online(bots: int, warmup: float) -> bool:
	# A fresh account store: one left by an earlier run holds that run's secret.
	var accounts := OS.get_user_data_dir().path_join("frame_bench_accounts")
	if DirAccess.dir_exists_absolute(accounts):
		for file in DirAccess.get_files_at(accounts):
			DirAccess.remove_absolute(accounts.path_join(file))
	# Its log goes to a file of its own, read back after the run for its
	# errors (and its last lines, if it stopped).
	_server_log = OS.get_user_data_dir().path_join("frame_bench_server.log")
	DirAccess.remove_absolute(_server_log)
	# "Into the fight" lands right beside the thickest fighting on this
	# server, so the client measures a real battle (`Raid._fight_spot`).
	OS.set_environment("ARES_FIGHT_DROP", "1")
	# The same steady army as solo (`world.war_reinforcements = 0` above).
	OS.set_environment("ARES_STEADY_ARMY", "1")
	var args := PackedStringArray(["--headless", "--log-file", _server_log, "--path", ProjectSettings.globalize_path("res://"),
			"--", "--server", "--world", _world_id, "--no-plaza", "--no-arena", "--port", str(PORT),
			"--bots", str(bots), "--accounts", accounts])
	_server_pid = OS.create_process(OS.get_executable_path(), args)
	if _server_pid <= 0:
		return false
	# Joined only once the server says it is listening: knocking on a port
	# nobody answers yet logs a failed handshake each time.
	var waited := 0.0
	while waited < 60.0 and not "\nServer: running" in "\n" + "\n".join(_server_log_lines()):
		await _seconds(0.25)
		waited += 0.25
	# Errors while joining and dropping in count too (`_report_join`).
	_join_errors = ErrorCount.new()
	OS.add_logger(_join_errors)
	_main._begin_join("127.0.0.1", PORT, 20)
	waited = 0.0
	while (_main.net == null or _main.net.account.is_empty()) and waited < 60.0:
		await _seconds(0.25)
		waited += 0.25
	var net: NetSession = _main.net
	if net == null or net.account.is_empty():
		return false
	# Bots fighting bots warm the war up enough to offer a drop beside the
	# fighting; wait in the lobby for that, then take it.
	print("Frame bench: online, %d bots on the server, the armies march for %.0f s" % [bots, warmup])
	await _seconds(warmup)
	net.deploy("hot")
	# Frame by frame until the body is here: the longest frame is the
	# world being built (and, on a first run, its shaders compiled).
	var deployed_at := Time.get_ticks_msec()
	var last := deployed_at
	while (_main.raid == null or _main.raid.player == null) and Time.get_ticks_msec() - deployed_at < 40000:
		await get_tree().process_frame
		_longest_drop_frame = maxi(_longest_drop_frame, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
	_drop_took = Time.get_ticks_msec() - deployed_at
	if _main.raid == null or _main.raid.player == null:
		return false
	await _seconds(3.0)
	_take_stats(net)
	return true


## A body that does not fall over while it is being measured: god mode,
## with drop-in protection that never runs out (it never shoots, so it
## never ends it) on top of a huge health pool. Solo only: online the
## server decides.
func _toughen(actor: Actor) -> void:
	actor.health.max_health = 1.0e9
	actor.health.health = 1.0e9
	actor.protected_left = 1.0e9


var _tour_spots: Array[Vector3] = []
var _tour_at := -1


## Where a tour goes: the map's player spawns, depots and caches, at most a
## dozen spread over the list.
func _spots(raid: Raid) -> Array[Vector3]:
	var all: Array[Vector3] = []
	for group: String in ["spawn_player", "depot", "spawn_cache"]:
		for node in raid._map_nodes(group):
			all.append((node as Node3D).global_position)
	var out: Array[Vector3] = []
	var step := maxf(1.0, all.size() / 12.0)
	var i := 0.0
	while int(i) < all.size():
		out.append(all[int(i)])
		i += step
	return out


## Puts the player at the tour's spot for `done` (0..1 of the run), turning
## a full circle at each.
func _tour_step(raid: Raid, done: float) -> void:
	var player := raid.player
	if player == null or not is_instance_valid(player):
		return
	var share := done * _tour_spots.size()
	var index := mini(int(share), _tour_spots.size() - 1)
	if index != _tour_at:
		_tour_at = index
		var at := _tour_spots[index]
		if raid.map.has_method("ground_height"):
			at.y = maxf(at.y, raid.map.call("ground_height", at.x, at.z)) + 0.2
		player.global_position = at
		player.velocity = Vector3.ZERO
	(_main.controller as PlayerController).yaw = TAU * (share - index)
	(_main.controller as PlayerController).pitch = -0.05


## The bot with the most other bots within 50 m.
func _hot_spot(actors: Array) -> Vector3:
	var best := Vector3.ZERO
	var most := -1
	for a: Actor in actors:
		if not is_instance_valid(a) or a.is_dead:
			continue
		var near := 0
		for b: Actor in actors:
			if is_instance_valid(b) and not b.is_dead and a.global_position.distance_squared_to(b.global_position) < 2500.0:
				near += 1
		if near > most:
			most = near
			best = a.global_position
	return best


func _face(point: Vector3) -> void:
	var controller: PlayerController = _main.controller
	var player: Actor = _main.raid.player
	var dir := point - player.global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		return
	controller.yaw = atan2(-dir.x, -dir.z)
	controller.pitch = 0.0


func _measure(mode: String, seconds: float) -> void:
	var raid: Raid = _main.raid
	var vp := get_viewport().get_viewport_rid()
	var frame_ms: Array[float] = []
	var process_ms := 0.0
	var physics_ms := 0.0
	var nav_ms := 0.0
	var render_cpu := 0.0
	var render_gpu := 0.0
	var render_samples := 0
	var draws := 0.0
	var objects := 0.0
	var primitives := 0.0
	var near_sum := 0.0
	var samples := 0
	var net: NetSession = _main.net
	_take_stats(net)
	_down_total = 0.0
	_up_total = 0.0
	var cpu_began := _cpu_seconds(-1)
	var server_began := _cpu_seconds(_server_pid)
	var prof_began: Dictionary = (Engine.get_meta("prof") as Dictionary).duplicate() if Engine.has_meta("prof") else {}
	if _join_errors != null:
		OS.remove_logger(_join_errors)
	_errors = ErrorCount.new()
	OS.add_logger(_errors)
	# Bodies that arrive while measured: each is dressed in the frame after
	# it arrives (`Look._dress_actor`), the commonest hitch in a battle.
	var arrived := {"count": 0}
	var count_arrival := func(node: Node) -> void:
		if node is Actor:
			arrived.count += 1
	get_tree().node_added.connect(count_arrival)
	_server_log_from = _server_log_lines().size()
	# What came down in each second online: a server that stops sending
	# shows as zeros from the second it stopped.
	var each_second: Array[String] = []
	var second_began := Time.get_ticks_usec()
	# `tools/profile/profile.gd` profiles only what is measured.
	if EngineDebugger.is_active():
		EngineDebugger.send_message("ares_bench:measure", [])
	ViewBudget.reset_stats()
	var districts: Array[Dictionary] = []
	if _world_id == "plaza" and _tour:
		for spot in _tour_spots:
			districts.append({"at": str(spot), "times": [], "peak_draws": 0, "errors": 0})
	var reported := 0
	var began := Time.get_ticks_usec()
	var last := began
	while Time.get_ticks_usec() - began < seconds * 1000000.0:
		if _tour and not _tour_spots.is_empty():
			_tour_step(raid, (Time.get_ticks_usec() - began) / (seconds * 1000000.0))
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		last = now
		process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		nav_ms += Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0
		# The renderer's own times are read one frame in `RENDER_SAMPLE_EVERY`:
		# with the renderer on its own thread every read waits for it, and
		# reading each frame held a 93 fps game to 48 (Caleb's PC).
		if samples % RENDER_SAMPLE_EVERY == 0:
			render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) \
					+ RenderingServer.get_frame_setup_time_cpu()
			render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			render_samples += 1
		var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		draws += calls
		if _tour_at >= 0 and _tour_at < districts.size():
			var district := districts[_tour_at]
			district.times.append(frame_ms[-1])
			district.peak_draws = maxi(district.peak_draws, calls)
			var logged := _errors.count
			district.errors += logged - reported
			reported = logged
		objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if raid.player != null and is_instance_valid(raid.player):
			near_sum += _count_near(raid, raid.player.global_position, 70.0)
		samples += 1
		if now - second_began >= 1000000 and net != null and is_instance_valid(net):
			var before := _down_total
			_take_stats(net)
			each_second.append("%.1f" % ((_down_total - before) / 1024.0 / ((now - second_began) / 1000000.0)))
			second_began = now
	if EngineDebugger.is_active():
		EngineDebugger.send_message("ares_bench:done", [])
	OS.remove_logger(_errors)
	get_tree().node_added.disconnect(count_arrival)
	var wall := (Time.get_ticks_usec() - began) / 1000000.0
	var n := maxi(samples, 1)
	if Engine.has_meta("prof"):
		var prof: Dictionary = Engine.get_meta("prof")
		var keys := prof.keys()
		keys.sort_custom(func(a, b) -> bool: return prof[a] > prof[b])
		for key in keys:
			var spent: float = (prof[key] - prof_began.get(key, 0)) / 1000.0
			print("  prof %-40s %7.2f ms a second, %6.2f ms a frame" % [key, spent / wall, spent / n])
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var p99: float = sorted[mini(int(sorted.size() * 0.99), sorted.size() - 1)] if not sorted.is_empty() else 0.0
	var p50: float = sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	print("Frame bench result (%s, %s, %d actors in the world, %.0f within 70 m)" % [mode,
			"third person" if _main.controller.is_third_person() else "first person",
			_count_near(raid, Vector3.ZERO, INF), near_sum / n])
	var hitches := frame_ms.filter(func(ms: float) -> bool: return ms >= HITCH_MS).size()
	print("  frames: %d in %.1f s -> %.1f fps average, median %.2f ms, 1%% worst %.2f ms, %d over %.0f ms; %d bodies arrived" % [samples,
			wall, samples / wall, p50, p99, hitches, HITCH_MS, arrived.count])
	_result = {"median_ms": p50, "worst_ms": p99, "fps": samples / wall, "hitches": hitches}
	_result["viewport"] = str(get_viewport().get_visible_rect().size)
	for district in districts:
		var times: Array = district.times
		district.erase("times")
		district.frames = times.size()
		if times.is_empty():
			continue
		times.sort()
		district.median_ms = times[times.size() / 2]
		district.p99_ms = times[int(times.size() * 0.99)]
		print("  district ", district)
	if not districts.is_empty():
		_result["districts"] = districts
	# Godot reports the slowest frame and tick of each second for these.
	print("  slowest each second: process %.2f ms, physics tick %.2f ms (navigation %.2f ms)"
			% [process_ms / n, physics_ms / n, nav_ms / n])
	print("  rendering: cpu %.2f ms, gpu %.2f ms, %.0f draw calls, %.0f objects, %.0fk primitives" % [render_cpu / maxi(render_samples, 1),
			render_gpu / maxi(render_samples, 1), draws / n, objects / n, primitives / n / 1000.0])
	var cpu := _cpu_seconds(-1) - cpu_began
	print("  this process: %.0f%% of one core" % (cpu / wall * 100.0))
	# The view's shared upkeep (`ViewBudget`): what each kind of job cost a
	# frame, how often it ran and how often the frame's cap held it back.
	var budget := ViewBudget.stats()
	var rows: Array[String] = []
	for key: String in budget:
		rows.append("%s %.3f ms (%.1f runs, %.1f held)" % [key, budget[key].ms / samples,
				float(budget[key].runs) / samples, float(budget[key].held) / samples])
	print("  view budget a frame%s: %s" % ["" if ViewBudget.enabled else " (off)", ", ".join(rows) if not rows.is_empty() else "nothing"])
	if _server_pid > 0:
		print("  server process: %.0f%% of one core" % ((_cpu_seconds(_server_pid) - server_began) / wall * 100.0))
	if net != null and is_instance_valid(net):
		_take_stats(net)
		print("  network: %.1f KB/s down, %.1f KB/s up; down each second (KB/s): %s" % [_down_total / 1024.0 / wall,
				_up_total / 1024.0 / wall, ", ".join(each_second)])
		_report_link(net)
	if _join_errors != null:
		print("  dropping in: the body arrived %.1f s after asking, longest frame %d ms; errors and warnings from joining until measuring: %s"
				% [_drop_took / 1000.0, _longest_drop_frame, "none" if _join_errors.count == 0
				else "%d, first: %s" % [_join_errors.count, "; ".join(_join_errors.first)]])
	print("  errors and warnings logged here while measured: %s" % ("none" if _errors.count == 0
			else "%d, first: %s" % [_errors.count, "; ".join(_errors.first)]))
	_result["errors"] = _errors.count
	if _server_pid > 0:
		_report_server()


## The pass lines (see the top of this file): prints one line for each
## asked for and returns false if any failed.
func _judge(args: PackedStringArray) -> bool:
	var passed := true
	var max_hitches := _arg(args, "--max-hitches", "")
	if max_hitches != "":
		var ok: bool = int(_result.hitches) <= int(max_hitches)
		print("%s: %d hitches over %.0f ms, %s allowed" % ["PASS" if ok else "FAIL", _result.hitches, HITCH_MS, max_hitches])
		passed = passed and ok
	var against := _arg(args, "--against", "")
	if against != "":
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(against))
		if not saved is Dictionary or not (saved as Dictionary).has("median_ms"):
			print("FAIL: no saved result to compare against in %s" % against)
			return false
		var tolerance := float(_arg(args, "--tolerance", "0.15"))
		for key: String in ["median_ms", "worst_ms"]:
			var was := float(saved[key])
			var now := float(_result[key])
			var ok := now <= was * (1.0 + tolerance)
			print("%s: %s %.2f ms against %.2f ms saved (%+.0f%%, %.0f%% allowed)" % ["PASS" if ok else "FAIL",
					"median" if key == "median_ms" else "1% worst", now, was,
					(now / maxf(was, 0.001) - 1.0) * 100.0, tolerance * 100.0])
			passed = passed and ok
	var save := _arg(args, "--save", "")
	if save != "":
		var file := FileAccess.open(save, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_result, "\t"))
			file.close()
			print("Frame bench: saved the result to %s" % save)
	return passed


## Draw counts with parts of the scene switched off in turn, to see what
## the frame is spent on.
func _probe() -> void:
	var raid: Raid = _main.raid
	var skins: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("actors"):
		if node != raid.player and Raid.together(node, raid):
			skins.append(node)
	var sun: DirectionalLight3D = null
	for node in raid.find_children("*", "DirectionalLight3D", true, false):
		sun = node
	await _probe_line("everything")
	# Where the bodies' draws come from: shapes showing, by what holds them.
	var per_holder := {}
	var shapes := 0
	for skin in skins:
		for node in skin.find_children("*", "GeometryInstance3D", true, false):
			var shape := node as GeometryInstance3D
			if not shape.is_visible_in_tree():
				continue
			shapes += 1
			var key := "%s under %s" % [shape.get_class(), shape.get_parent().name.rstrip("0123456789@")]
			per_holder[key] = per_holder.get(key, 0) + 1
	print("  bodies: %d shapes showing, %.1f a body" % [shapes, float(shapes) / maxf(1.0, skins.size())])
	var holders := per_holder.keys()
	holders.sort_custom(func(a: String, b: String) -> bool: return per_holder[a] > per_holder[b])
	for key: String in holders.slice(0, 8):
		print("    %5d  %s" % [per_holder[key], key])
	# What casts the bodies' sun shadows: each surface is a draw in every
	# shadow split it falls in.
	var casters := {}
	var surfaces := 0
	var real := 0
	for skin in skins:
		var own_skin := skin.get_node_or_null("Skin")
		if own_skin != null and own_skin.get("far") != true and (own_skin as Node3D).is_visible_in_tree():
			real += 1
		for node in skin.find_children("*", "GeometryInstance3D", true, false):
			var shape := node as GeometryInstance3D
			if not shape.is_visible_in_tree() or shape.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				continue
			var mesh: Mesh = (shape as MeshInstance3D).mesh if shape is MeshInstance3D else null
			if shape is MeshInstance3D and mesh == null:
				continue
			var n := mesh.get_surface_count() if mesh != null else 1
			surfaces += n
			var key := "%s %s under %s" % [shape.get_class(), str(shape.name).rstrip("0123456789@"), shape.get_parent().name.rstrip("0123456789@")]
			casters[key] = casters.get(key, 0) + n
	print("  body shadow casters: %d surfaces, %d real bodies of %d" % [surfaces, real, skins.size()])
	var caster_keys := casters.keys()
	caster_keys.sort_custom(func(a: String, b: String) -> bool: return casters[a] > casters[b])
	for key: String in caster_keys.slice(0, 12):
		print("    %5d  %s" % [casters[key], key])
	var far_nodes: Array[GeometryInstance3D] = []
	var far_bodies := FarBodies.of(raid)
	if far_bodies != null:
		for node in far_bodies.find_children("*", "GeometryInstance3D", true, false):
			var shape := node as GeometryInstance3D
			if shape.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				far_nodes.append(shape)
				shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		await _probe_line("far copies no shadow")
		for shape in far_nodes:
			if is_instance_valid(shape):
				shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shadowed := {}
	var shadows_only: Array[GeometryInstance3D] = []
	for skin in skins:
		for node in skin.find_children("*", "GeometryInstance3D", true, false):
			var shape := node as GeometryInstance3D
			# OFF would turn a shadow-only copy into a visible second mesh.
			if shape.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				if shape.visible:
					shadows_only.append(shape)
					shape.hide()
			elif shape.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadowed[shape] = shape.cast_shadow
				shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _probe_line("bodies cast no shadow")
	for shape in shadows_only:
		if is_instance_valid(shape):
			shape.show()
	for shape: Variant in shadowed:
		if is_instance_valid(shape):
			(shape as GeometryInstance3D).cast_shadow = shadowed[shape]
	for skin in skins:
		if is_instance_valid(skin):
			skin.visible = false
	await _probe_line("bot bodies hidden")
	for skin in skins:
		if is_instance_valid(skin):
			skin.visible = true
	if sun:
		sun.shadow_enabled = false
		await _probe_line("no sun shadows")
		sun.shadow_enabled = true
	raid.map.visible = false
	await _probe_line("map hidden")
	raid.map.visible = true
	# What each big part of the map costs, hidden one at a time (the battle
	# moves on meanwhile, so read these against each other roughly).
	var parts: Array[Node] = []
	for child in raid.map.get_children():
		if child is Node3D and not child is DirectionalLight3D and not child is WorldEnvironment:
			parts.append(child)
			if child.name == "Dressing":
				for sub in child.get_children():
					if sub is Node3D and sub.find_children("*", "GeometryInstance3D", true, false).size() >= 20:
						parts.append(sub)
	for part: Node3D in parts:
		var geometry := part.find_children("*", "GeometryInstance3D", true, false).size() + (1 if part is GeometryInstance3D else 0)
		if geometry < 10 or not part.visible:
			continue
		part.visible = false
		await _probe_line("  without %s (%d)" % [part.name, geometry])
		part.visible = true


## `--probe-process`: where the frame's processing goes. Every node that
## processes is grouped by its script (or its class, for an engine node such
## as an AnimationPlayer); each group is switched off for a moment in turn
## and what the frame and the process time drop by is printed, biggest
## first. Read the drops against each other roughly: the world goes on
## meanwhile, and a group switched off can stall what reads from it.
func _probe_process() -> void:
	var groups := {}
	for node in get_tree().root.find_children("*", "", true, false):
		if not (node.is_processing() or node.is_physics_processing() or node.is_processing_internal() \
				or node.is_physics_processing_internal()):
			continue
		if node == self or node.get_tree() == null:
			continue
		var script: Script = node.get_script()
		var key := script.resource_path.get_file() if script != null and script.resource_path != "" else node.get_class()
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(node)
	var keys := groups.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return (groups[a] as Array).size() > (groups[b] as Array).size())
	var base := await _process_sample()
	print("  process probe: frame %.2f ms, process %.2f ms, physics %.2f ms with everything on" % [base.x, base.y, base.z])
	var rows := []
	for key: String in keys.slice(0, 40):
		var nodes: Array = groups[key]
		var was := []
		for n: Variant in nodes:
			if not is_instance_valid(n):
				was.append(null)
				continue
			var node := n as Node
			was.append([node.is_processing(), node.is_physics_processing(), node.process_mode])
			# A script's own callbacks only, so its children carry on; an
			# engine node (an AnimationPlayer, particles) by its mode.
			if node.get_script() != null:
				node.set_process(false)
				node.set_physics_process(false)
			else:
				node.process_mode = Node.PROCESS_MODE_DISABLED
		var off := await _process_sample()
		for i in nodes.size():
			if was[i] != null and is_instance_valid(nodes[i]):
				var node := nodes[i] as Node
				node.set_process(was[i][0])
				node.set_physics_process(was[i][1])
				node.process_mode = was[i][2]
		await _frames(10)
		var again := await _process_sample()
		var ref := (base + again) * 0.5
		base = again
		rows.append([ref.x - off.x, ref.y - off.y, ref.z - off.z, key, nodes.size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for row: Array in rows:
		print("    %-38s x%-4d frame %+.2f ms, process %+.2f ms, physics %+.2f ms" % [row[3], row[4], -row[0], -row[1], -row[2]])


## The middle frame, process and physics time over a stretch of
## `_probe_frames` frames, in ms: the median, so a hitch or a frame that ran
## two physics ticks does not swing a row (a mean over 30 frames read
## several ms either way, Caleb's PC run).
func _process_sample() -> Vector3:
	await _frames(5)
	var frames: Array[float] = []
	var processes: Array[float] = []
	var physics: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in _probe_frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		processes.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	return Vector3(_middle(frames), _middle(processes), _middle(physics))


## At the fixed arrival view, separate the cost of drawing worn gear from
## the cost of updating the same visitors. Keep the actors simulating.
func _probe_visitors(args: PackedStringArray) -> bool:
	var skins := {}
	var meshes: Array[GeometryInstance3D] = []
	for visitor: Variant in _visitors:
		if not is_instance_valid(visitor):
			return false
		var skin: Node = visitor.get_node_or_null("Skin")
		if skin == null:
			continue
		skins[skin] = skin.process_mode
		var roots: Array = skin._stowed.values()
		roots.append_array(skin._rig_holders)
		roots.append_array(skin._frame_parts)
		roots.append_array(skin._pack_extra)
		roots.append_array([skin._pack_part, skin._helmet, skin._helmet_clip])
		for root: Variant in roots:
			if not is_instance_valid(root):
				continue
			for node in root.find_children("*", "GeometryInstance3D", true, false):
				if node.is_visible_in_tree() and not meshes.has(node):
					meshes.append(node)
	print("Visitor probe: %d skins, %d visible gear nodes" % [skins.size(), meshes.size()])
	if skins.size() != _visitors.size() or meshes.is_empty():
		push_error("Expected equipped visitor skins. Check --look and warmup.")
		return false
	if "--probe-arrival" in args:
		if not await _probe_arrival(skins, meshes, "--reverse-arrival" in args):
			return false
	if "--probe-gear" in args:
		_probe_gear(skins.keys())
		return true
	if "--probe-arrival" in args:
		return true
	for phase in ["normal", "gear hidden", "normal", "poses paused", "normal"]:
		if phase == "gear hidden":
			for mesh in meshes:
				mesh.hide()
		elif phase == "poses paused":
			for skin: Node in skins:
				skin.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(15)
		var sample := await _process_sample()
		print("Visitor probe: %s %.2f ms median, %d draws at end" % [phase, sample.x,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		if phase == "gear hidden":
			for mesh in meshes:
				if is_instance_valid(mesh):
					mesh.show()
		elif phase == "poses paused":
			for skin: Node in skins:
				skin.process_mode = skins[skin]
	return true


## Keep the same equipped stand-ins and look back at the well from each
## tour stop. Each change has a normal sample on either side. The savings
## overlap (e.g. pausing clips may also reduce attachment movement).
func _probe_arrival(skins: Dictionary, meshes: Array[GeometryInstance3D], reverse: bool) -> bool:
	var players: Array[AnimationPlayer] = []
	var modifiers: Array[SkeletonModifier3D] = []
	var limits := {}
	for skin: Node in skins:
		if skin._player == null or skin._skeleton == null:
			push_error("Expected animated visitor skeletons")
			return false
		players.append(skin._player)
		limits[skin] = skin.joint_limits
		for child in skin._skeleton.get_children():
			if child is SkeletonModifier3D and child.active:
				modifiers.append(child)
	if modifiers.is_empty():
		push_error("No active skeleton modifiers to measure")
		return false
	print("Arrival: %d players, %d modifiers, %d frames per sample" % [
			players.size(), modifiers.size(), _probe_frames])
	_main.controller.set_process_unhandled_input(false)
	for stop: int in ([1, 0] if reverse else [0, 1]):
		_tour_step(_main.raid, float(stop) / _tour_spots.size())
		var at := _tour_spots[stop]
		_main.controller.yaw = atan2(at.x, at.z)
		await _seconds(3.0)
		var camera := get_viewport().get_camera_3d()
		var start := camera.global_transform
		print("Arrival stop ", stop + 1, " at ", at, " yaw ", _main.controller.yaw)
		for phase in ["normal", "clips paused", "normal", "modifiers off", "normal", "gear fixed", "normal"]:
			var local := {}
			match phase:
				"clips paused":
					for player in players:
						player.pause()
				"modifiers off":
					# ActorSkin normally re-enables joint limits on every pose.
					for skin: Node in skins:
						skin.joint_limits = null
					for modifier in modifiers:
						modifier.active = false
				"gear fixed":
					# Keep the draw load. Stop bone motion propagating to
					# the meshes while the equipment scripts keep running.
					for mesh: Variant in meshes:
						if not is_instance_valid(mesh):
							push_error("Visitor gear changed during probe")
							return false
						if not mesh.top_level:
							local[mesh] = mesh.transform
							mesh.top_level = true
			await _frames(15)
			var sample := await _process_sample()
			print("Arrival %d %s: %.3f ms, %d draws at end" % [stop + 1, phase, sample.x,
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			match phase:
				"clips paused":
					for player in players:
						if player.is_playing():
							push_error("Visitor resumed animation during sample")
							return false
						player.play()
				"modifiers off":
					for modifier in modifiers:
						modifier.active = true
					for skin: Node in skins:
						skin.joint_limits = limits[skin]
				"gear fixed":
					for mesh: Variant in local:
						if not is_instance_valid(mesh):
							push_error("Visitor gear changed during probe")
							return false
						mesh.top_level = false
						mesh.transform = local[mesh]
			if camera.global_position.distance_to(start.origin) > 0.1 or camera.global_basis.z.dot(start.basis.z) < 0.9999:
				push_error("Camera moved during arrival probe")
				return false
	return true


## Measure synchronous work on the same settled kit. No frame advances,
## bone animation or drawing between calls. One batch visits every skin
## once, even the ones that would normally skip this frame.
func _probe_gear(skins: Array) -> void:
	var times := {"weapons": [], "worn": [], "visor": [], "rig": [], "attitude": []}
	for i in 32:
		var start := Time.get_ticks_usec()
		for skin: Node in skins:
			skin._update_stowed()
			skin._update_switch(0.0)
			skin._carry_moving()
		var weapons := Time.get_ticks_usec()
		for skin: Node in skins:
			skin._update_frame()
			skin._update_pack()
			skin._update_suit_gear()
			skin._fit_worn()
		var worn := Time.get_ticks_usec()
		for skin: Node in skins:
			skin._update_helmet()
			skin._update_lamp()
			skin._update_vitals()
		var visor := Time.get_ticks_usec()
		for skin: Node in skins:
			skin._update_rig(0.0)
		var rig := Time.get_ticks_usec()
		for skin: Node in skins:
			skin._update_glide(0.0)
		var end := Time.get_ticks_usec()
		if i > 0:
			times.weapons.append(weapons - start)
			times.worn.append(worn - weapons)
			times.visor.append(visor - worn)
			times.rig.append(rig - visor)
			times.attitude.append(end - rig)
	for part: String in times:
		var samples: Array = times[part]
		samples.sort()
		print("Gear scripts: %s %d us median for %d idle skins" % [part, samples[samples.size() / 2], skins.size()])


static func _middle(values: Array[float]) -> float:
	values.sort()
	return values[values.size() / 2] if not values.is_empty() else 0.0


func _probe_line(what: String) -> void:
	await _frames(3)
	var draws := 0.0
	var objects := 0.0
	var prims := 0.0
	for i in 5:
		await get_tree().process_frame
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	print("  %-22s %5.0f draw calls, %5.0f objects, %5.0fk primitives" % [what, draws / 5, objects / 5, prims / 5000.0])


func _count_near(raid: Raid, at: Vector3, reach: float) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("actors"):
		var actor := node as Actor
		if actor and Raid.together(actor, raid) and not actor.is_dead \
				and (reach == INF or actor.global_position.distance_to(at) <= reach):
			count += 1
	return count


## Bytes received and sent by the client since the last call.
## Bytes received and sent since the last call (ENet's counters reset as
## they are read), also added to `_down_total` and `_up_total`.
func _take_stats(net: NetSession) -> Vector2:
	if net == null or not is_instance_valid(net) or net._api == null:
		return Vector2.ZERO
	var peer := net._api.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or peer.host == null:
		return Vector2.ZERO
	var got := Vector2(peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA),
			peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
	_down_total += got.x
	_up_total += got.y
	return got


## The client's link to the server at the end of the run: still connected,
## the round trip and the share of packets ENet counts as lost.
func _report_link(net: NetSession) -> void:
	var peer := net._api.multiplayer_peer as ENetMultiplayerPeer
	if peer == null:
		print("  link: no connection")
		return
	var status: String = ["disconnected", "connecting", "connected"][peer.get_connection_status()]
	var server := peer.get_peer(1)
	if server == null:
		print("  link: %s, no server peer" % status)
		return
	print("  link: %s, round trip %.0f ms, %.1f%% of packets lost" % [status,
			server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
			server.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE) * 100.0])


func _server_log_lines() -> PackedStringArray:
	if _server_log == "" or not FileAccess.file_exists(_server_log):
		return PackedStringArray()
	return FileAccess.get_file_as_string(_server_log).split("\n", false)


## Whether the server is still running, the errors and warnings its log
## holds, and its last lines if it stopped.
func _report_server() -> void:
	var running := OS.is_process_running(_server_pid)
	var lines := _server_log_lines()
	var errors := 0
	var first: Array[String] = []
	for line in lines.slice(_server_log_from):
		if line.begins_with("ERROR") or line.begins_with("WARNING") or line.begins_with("SCRIPT ERROR"):
			errors += 1
			if first.size() < 3 and line not in first:
				first.append(line.strip_edges())
	print("  server: %s, %d errors and warnings in its log while measured (%s)%s" % ["running" if running else "STOPPED",
			errors, _server_log, "" if first.is_empty() else ", first: " + "; ".join(first)])
	_result["server_running"] = running
	if not running:
		print("  the server's last lines:")
		for i in range(maxi(lines.size() - 25, 0), lines.size()):
			print("    " + lines[i])


func _finish(code: int) -> void:
	# Under `tools/profile/profile.gd` the output goes through the debugger,
	# which flushes once a frame: a few frames more so the result gets out.
	if EngineDebugger.is_active():
		await _frames(10)
	# The game leaves the server before the server stops: sending a goodbye
	# to a port nobody listens on any more is an error.
	if _main != null and is_instance_valid(_main) and _main.net != null and is_instance_valid(_main.net):
		_main.net.close()
	if _server_pid > 0:
		await _seconds(0.2)
		OS.kill(_server_pid)
	get_tree().quit(code)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback


## Processor time a process has used so far (this one with -1), in seconds,
## or -1 where the system does not say (anything but Linux).
func _cpu_seconds(pid: int) -> float:
	var stat := FileAccess.open("/proc/%s/stat" % ("self" if pid < 0 else str(pid)), FileAccess.READ)
	if stat == null:
		return -1.0
	var fields := stat.get_buffer(1024).get_string_from_ascii().get_slice(") ", 1).split(" ")
	if fields.size() < 13:
		return -1.0
	return (float(fields[11]) + float(fields[12])) / 100.0
