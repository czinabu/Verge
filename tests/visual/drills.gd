extends RefCounted
## `--drills-only`, a mode `visual_check.gd` finds by itself: the base's
## flight drills (`FlightDrills`).
##
##   visual_check.tscn -- <dir> --drills-only [--drill burn,skip,kick,flip,chain,pull,over] [--ghost mark]
##       [--views third,first]
##
## (run with `--fixed-fps 60`) saves `drills/hall.png`, the lane from the
## hall's floor, `drills/<drill>_ready.png`, up on the lift by its panel, and
## `drills/<drill>_<view>_<n>.png`, the coach's own run flown again
## `BEHIND` seconds after its ghost, by the player's own camera. `--ghost mark` draws a
## small light in the ghost's place, the look it was picked over.

const Pilot := preload("res://tests/flight_drill_pilot.gd")
const AT := {"burn": [0.7, 1.4, 1.85], "skip": [1.4, 2.6, 3.3], "kick": [0.9, 1.9, 2.3], "flip": [1.8, 2.7, 3.4],
	"chain": [2.1, 3.0, 4.2], "pull": [1.0, 1.9, 2.4], "over": [1.6, 2.4, 3.2]}
## How far ahead the ghost flies, in samples (`RaceGhost.STEP`).
const BEHIND := 3


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("drills")
	DirAccess.make_dir_recursive_absolute(dir)
	var kinds: Array = Pilot.RIGS.keys()
	var at := args.find("--drill")
	if at >= 0:
		kinds = Array(args[at + 1].split(","))
	var mark: bool = args.find("--ghost") >= 0 and args[args.find("--ghost") + 1] == "mark"
	var views: Array = ["third", "first"]
	at = args.find("--views")
	if at >= 0:
		views = Array(args[at + 1].split(","))
	# Drawn only for the frames that are kept: a ride up is hundreds.
	RenderingServer.render_loop_enabled = false
	for kind: String in kinds:
		var base: HomeBase = await Pilot.ready_up(v, Pilot.RIGS[kind], Vector3.ZERO, {"helmet": "visor_scav", "frame": "frame_trooper"}, kind)
		if kind == kinds[0] and not mark:
			var cam := Camera3D.new()
			cam.fov = 75.0
			base.add_child(cam)
			cam.make_current()
			cam.look_at_from_position(base.to_global(Vector3(9, 5.0, base.drills.start_z + 3.0)), base.to_global(Vector3(-11, 6.0, base.drills.start_z - 22.0)))
			await _keep(v, dir.path_join("hall.png"))
			print("DRAWN hall: %d draws" % RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			cam.queue_free()
		# The run is always flown against the coach.
		base.drills.bests.clear()
		for view: String in views:
			var controller := PlayerController.new()
			controller.setup(base.player)
			base.add_child(controller)
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			controller.set_physics_process(false)
			_face(base.player, controller, 0.35 if view == "first" else 0.0, -0.25)
			if view == views[0] and not mark:
				controller.view_mode = PlayerController.ViewMode.FIRST
				_face(base.player, controller, 0.35, -0.25)
				await _keep(v, dir.path_join("%s_ready.png" % kind))
				controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			var state := {"shots": 0, "ahead": false}
			await Pilot.fly(base, kind, true, func(_tick: int) -> void:
				_face(base.player, controller, 0.0, -0.1)
				var drills := base.drills
				if drills.running != "" and not state.ahead:
					state.ahead = true
					lead(drills.ghost.tape, BEHIND)
				if mark:
					_mark(drills)
				var due: bool = drills.running != "" and state.shots < (AT[kind] as Array).size() and drills.time >= AT[kind][state.shots]
				if due:
					await _keep(v, dir.path_join("%s_%s%s_%d.png" % [kind, view, "_mark" if mark else "", state.shots]), 1)
					state.shots += 1)
			controller.queue_free()
			base.drills.bests.clear()
			base.drills._coach = FlightDrills._read((load(FlightDrills.COACH) as JSON).data)
			await Pilot.ride_up(base)
		base.queue_free()
		await v._settle(2)
	RenderingServer.render_loop_enabled = true
	print("saved drills")


static func _face(p: Actor, controller: PlayerController, yaw: float, pitch: float) -> void:
	controller.yaw = yaw
	controller.pitch = pitch
	p.cmd.yaw = yaw
	p.cmd.pitch = pitch
	p.cmd.aim_dir = Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)


static func _mark(drills: FlightDrills) -> void:
	if not is_instance_valid(drills.ghost.body) or drills.ghost.body.has_node("Mark"):
		return
	(drills.ghost.body.get_child(0) as MeshInstance3D).visible = false
	var hold := BoneAttachment3D.new()
	hold.name = "Mark"
	hold.bone_name = "Torso"
	drills.ghost.body.add_child(hold)
	var dot := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.12 / drills.ghost._size.x
	ball.height = ball.radius * 2.0
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = FlightGhost.INK
	ball.material = ink
	dot.mesh = ball
	hold.add_child(dot)


## Sends the flight on `tape` `by` samples ahead.
static func lead(tape: FlightTape, by: int) -> void:
	tape._poses = tape._poses.slice(by * FlightTape.POSE_BYTES)
	tape.path._points = tape.path._points.slice(by)
	tape.path._yaws = tape.path._yaws.slice(by)
	tape.path._times = tape.path._times.slice(by)
	for i in tape.path._times.size():
		tape.path._times[i] -= by * RaceGhost.STEP
	tape.hit_at -= by * RaceGhost.STEP


## Draws `frames` frames and keeps the last.
static func _keep(v: Node, file: String, frames := 6) -> void:
	RenderingServer.render_loop_enabled = true
	for i in frames:
		await RenderingServer.frame_post_draw
	v.get_viewport().get_texture().get_image().save_png(file)
	RenderingServer.render_loop_enabled = false
