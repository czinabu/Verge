extends RefCounted
## `--rings-only`, a mode `visual_check.gd` finds by itself: the Concourse's
## ring races (`RingView`).
##
##   visual_check.tscn -- <dir> --rings-only [--course wings,jetpack,boots,bike]
##       [--views third,first] [--at 2.0,6.5] [--still] [--film 12]
##
## (run with `--fixed-fps 60`) saves to `<dir>/rings/`: `boards.png`, the
## flight club's front with a few laps on its boards; `start_<view>.png`, on
## the roof facing the start gate; and `<course>_<view>_<n>.png`, each course
## flown by the tests' pilot behind Wren's ghost, at `AT` seconds into the
## lap (or `--at`). `--still` stops after the boards and the start. `--film`
## keeps every other tick of the first so many seconds of the lap instead,
## numbered, in `<course>_<view>/`.

const RingFlight := preload("res://tests/ring_flight.gd")
const PlazaView := preload("res://core/social/plaza_view.gd")
const Drills := preload("res://tests/visual/drills.gd")
const AT := {"wings": [3.0, 10.5, 15.0], "jetpack": [2.0, 8.0, 14.0], "boots": [2.0, 7.0, 18.0], "bike": [3.0, 9.0]}
const WORN: Array[String] = ["helm_spotter", "frame_trooper"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	Profile.persist = false
	var dir := out_dir.path_join("rings")
	DirAccess.make_dir_recursive_absolute(dir)
	var kinds := _list(args, "--course", RingCourse.KINDS)
	var views := _list(args, "--views", ["third", "first"])
	# Only the kept frames are drawn in 3D: the city takes a second each
	# without a graphics card. (`render_loop_enabled` is no help here: the
	# engine draws anyway while anything waits to be sent to the card.)
	v.get_viewport().disable_3d = true
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5, ["blade_scrap", "wings_glide"] + WORN)
	var plaza := PlazaView.new()
	plaza.setup(raid)
	raid.add_child(plaza)
	while plaza.rings == null:
		await v.get_tree().process_frame
	var film := float(_list(args, "--film", [0])[0])
	if args.find("--at") < 0 and film <= 0.0:
		var seat := await _sit(v, raid)
		# A slow machine starts on a smaller picture, which blurs the boards.
		v.get_viewport().scaling_3d_scale = 1.0
		var controller: PlayerController = seat[0]
		var hud: Hud = seat[1]
		_fill(raid)
		var camera := Camera3D.new()
		camera.fov = 60.0
		raid.add_child(camera)
		camera.look_at_from_position(Vector3(-171.0, 1.8, 10.6), Vector3(-178.0, 2.6, 9.9))
		camera.make_current()
		hud.visible = false
		await _keep(v, dir.path_join("boards.png"))
		camera.look_at_from_position(Vector3(-160.0, 2.2, 0.0), Vector3(-178.0, 3.6, 0.0))
		await _keep(v, dir.path_join("club.png"))
		camera.queue_free()
		hud.visible = true
		var start := raid.ring_races.course_by_id("wings")
		raid.player.global_position = Vector3(start.centres[0].x, 12.3, start.centres[0].z + 13.0)
		for view: String in views:
			_look(controller, view, 0.0, 0.02)
			await v._settle(40)
			await _keep(v, dir.path_join("start_%s.png" % view))
		_get_up(seat)
	if "--still" not in args:
		for kind: String in kinds:
			var course := raid.ring_races.course_for(kind)
			# Wren flies just what the pilot does, so she is sent on ahead.
			plaza.rings.call("_unpack", course)
			Drills.lead(plaza.rings.get("coach")[course.id].tape, 6)
			for view: String in views:
				await _fly(v, raid, course, view, dir, _list(args, "--at", AT[kind]), film)
	v.get_viewport().disable_3d = false
	raid.queue_free()
	await v._settle(2)


## The camera and the visor of whoever plays now, as [controller, hud].
static func _sit(v: Node, raid: Raid) -> Array:
	var controller := PlayerController.new()
	controller.setup(raid.player)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await v._settle(20)
	controller.set_physics_process(false)
	return [controller, hud]


static func _get_up(seat: Array) -> void:
	for node: Node in seat:
		node.queue_free()


static func _fly(v: Node, raid: Raid, course: RingCourse, view: String, dir: String, at: Array, film: float) -> void:
	var flight := await RingFlight.set_off(v, raid, course, "You", true, WORN)
	var seat := await _sit(v, raid)
	var controller: PlayerController = seat[0]
	var hud: Hud = seat[1]
	flight.pilot.set_off()
	var shots := 0
	var ticks := 0
	DirAccess.make_dir_recursive_absolute(dir.path_join("%s_%s" % [course.id, view]) if film > 0.0 else dir)
	while flight.secs < 0.0 and (raid.ring_races.run_time() < film if film > 0.0 else shots < at.size()):
		flight.pilot.press()
		var p := flight.actor
		var ahead := flight.pilot.line[(flight.pilot.here + 30) % flight.pilot.line.size()] - RingCourse.middle(p)
		_look(controller, view, p.cmd.yaw, clampf(atan2(ahead.y, Vector2(ahead.x, ahead.z).length()), -0.5, 0.4))
		await v.get_tree().physics_frame
		ticks += 1
		if film > 0.0:
			if ticks % 2 == 0:
				await _keep(v, dir.path_join("%s_%s/%04d.jpg" % [course.id, view, ticks / 2]), 1)
		elif raid.ring_races.mine() != null and raid.ring_races.run_time() >= float(at[shots]):
			await _keep(v, dir.path_join("%s_%s_%d.png" % [course.id, view, shots]), 1)
			print("  %s at %.1f s: \"%s\", %d draws" % [course.id, raid.ring_races.run_time(), hud.race_line,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
			shots += 1
	_get_up(seat)
	flight.actor.cmd = ActorCommand.new()
	if flight.actor.vehicle != null:
		# Out of the next one's way.
		var bike := flight.actor.vehicle
		bike.dismount_all()
		raid.vehicles.erase(bike)
		bike.queue_free()


static func _look(controller: PlayerController, view: String, yaw: float, pitch: float) -> void:
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	controller.yaw = yaw
	controller.pitch = pitch
	var cmd := controller.actor.cmd
	cmd.yaw = yaw
	cmd.pitch = pitch
	cmd.aim_dir = Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)


## A few laps on every board.
static func _fill(raid: Raid) -> void:
	var boards := raid.ring_races.boards
	var secs := {"wings": 49.31, "jetpack": 25.86, "boots": 30.12, "bike": 39.75}
	var gear := {"wings": ["wings_glide_mk2", "wings_glide", "wings_glide_mk3"], "jetpack": ["jetpack_mk2", "jetpack_mk1", "jetpack_mk3"],
			"boots": ["boots_thruster_mk2", "boots_thruster", "boots_thruster_mk3"], "bike": ["bike_raider", "bike_scrapper"]}
	var names := ["Ada", "Marrow", "Kestrel Nine", "Bo", "Halcyon", "Dov"]
	for id: String in secs:
		for i in names.size():
			boards.enter(id, names[i], names[i], gear[id][i % gear[id].size()], secs[id] + i * 1.37 + i * i * 0.21)
	boards.enter("wings", raid.state_for(raid.player).owner, raid.player.display_name, "wings_glide", 58.02)
	raid.ring_races.boards_changed.emit()


static func _list(args: PackedStringArray, flag: String, otherwise: Array) -> Array:
	var at := args.find(flag)
	return Array(args[at + 1].split(",")) if at >= 0 else otherwise


## Draws `frames` frames and keeps the last.
static func _keep(v: Node, file: String, frames := 3) -> void:
	v.get_viewport().disable_3d = false
	for i in frames:
		await RenderingServer.frame_post_draw
	var picture := v.get_viewport().get_texture().get_image()
	if file.ends_with(".jpg"):
		picture.save_jpg(file, 0.92)
	else:
		picture.save_png(file)
		print("saved ", file)
	v.get_viewport().disable_3d = true
