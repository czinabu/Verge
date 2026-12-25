extends RefCounted
## `--phone-hold-only`, a mode `visual_check.gd` finds by itself: the phone
## taken out, held and put away again, filmed on the Test Range from the
## player's own camera in both views and from cameras round the body.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --phone-hold-only \
##       [tag=before] [views=front,side,close,first,third] [kit=id,id,...]
##       [every=2] [from=0] [to=110] [size=480] [build=rf] [ride=bike_scrapper]
##
## Saves `<dir>/<tag>/<view>/NNN.jpg`, a frame of the game each. The phone is
## called for on frame `OUT` and put away on frame `AWAY`.

const RangeStage := preload("res://tests/visual/range.gd")
const PhoneScript := preload("res://core/phone/phone.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const OUT := 6
const AWAY := 80
## Where each camera stands and looks, in the player's frame.
const CAMERAS := {
	"front": [Vector3(0.9, 1.35, -2.6), Vector3(0.0, 1.0, 0.0), 40.0],
	"side": [Vector3(2.7, 1.3, -0.5), Vector3(0.0, 1.0, -0.1), 40.0],
	"back": [Vector3(1.2, 1.5, 2.4), Vector3(0.0, 1.0, 0.0), 40.0],
	"close": [Vector3(0.75, 1.35, -0.85), Vector3(0.06, 1.2, -0.3), 34.0],
	"palm": [Vector3(-0.65, 1.3, -0.95), Vector3(0.06, 1.22, -0.3), 34.0],
	"pocket": [Vector3(1.1, 1.0, -0.6), Vector3(0.2, 0.9, 0.0), 40.0],
}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "views": "front,side,close,first,third", "kit": ",".join(RangeStage.KIT), "every": "2", "from": "0", "to": "110", "size": "480", "build": "", "ride": ""}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	var staged := await RangeStage.stage(v, Array(String(opts["kit"]).split(",", false)))
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	controller.set_physics_process(true)
	if opts["build"] != "":
		Look.set_appearance(p, {"build": opts["build"]})
	if opts["ride"] != "":
		var bike := VehicleScript.new()
		bike.setup(opts["ride"])
		raid.add_child(bike)
		bike.global_position = p.global_position + Vector3(0.0, 0.3, 0.0)
		await v._settle(20)
		p.set_physics_process(true)
		bike.mount(p)
		await v._settle(60)
	var phone: CanvasLayer = PhoneScript.new()
	v.add_child(phone)
	var cam := Camera3D.new()
	raid.add_child(cam)
	# A fill light on the camera, so dark armor reads.
	var fill := OmniLight3D.new()
	fill.omni_range = 6.0
	fill.light_energy = 1.2
	cam.add_child(fill)
	var start: Vector3 = p.global_position
	var size := int(opts["size"])
	for view: String in String(opts["views"]).split(",", false):
		var dir := out_dir.path_join(opts["tag"]).path_join(view)
		DirAccess.make_dir_recursive_absolute(dir)
		var own := view == "first" or view == "third"
		(staged.hud as CanvasLayer).visible = own
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		if p.vehicle == null:
			p.global_position = start
			p.velocity = Vector3.ZERO
		for i in 40:
			await v.get_tree().process_frame
		if own:
			controller.camera.make_current()
		else:
			var spot: Array = CAMERAS[view]
			cam.fov = spot[2]
			cam.global_position = start + (spot[0] as Vector3)
			cam.look_at(start + (spot[1] as Vector3))
			cam.make_current()
		for frame in int(opts["to"]):
			if frame == OUT:
				# From outside, as other players see it: no hologram in the way.
				if own:
					phone.open()
					phone.set_holder(p)
				controller.input_blocked = true
				controller.phone_out = true
			elif frame == AWAY:
				if own:
					phone.close()
				controller.input_blocked = false
				controller.phone_out = false
			var keep := frame >= int(opts["from"]) and (frame - int(opts["from"])) % int(opts["every"]) == 0
			RenderingServer.render_loop_enabled = keep
			await v.get_tree().process_frame
			if not keep:
				continue
			await RenderingServer.frame_post_draw
			var image := v.get_viewport().get_texture().get_image()
			image.resize(roundi(float(image.get_width()) * size / image.get_height()), size, Image.INTERPOLATE_BILINEAR)
			image.save_jpg(dir.path_join("%03d.jpg" % frame), 0.9)
		RenderingServer.render_loop_enabled = true
		if phone.is_open:
			phone.close()
			controller.input_blocked = false
			controller.phone_out = false
		print("filmed ", dir)
	phone.queue_free()
	raid.queue_free()
	await v._settle(3)
