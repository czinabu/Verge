extends RefCounted
## `--inspect-only`, a mode `visual_check.gd` finds by itself: things in the
## hand looked over with the inspect key, filmed on the Test Range from the
## player's own camera in both views and from outside.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --inspect-only \
##       [tag=before] [items=rifle_carbine,blade_scrap,toy] [views=first,third,front] \
##       [hold=1] [every=3] [to=300] [size=360] [kit=att_optic_dot,...]
##
## Each item is one actor's only weapon ("toy" is a vehicle off the watch).
## Saves `<dir>/<tag>/<item>/<view>/NNN.jpg`; the key is pressed on frame
## `PRESS` and nothing else is touched; with `hold=1` it is held down and the
## mouse taken across, up and down.

const RangeStage := preload("res://tests/visual/range.gd")
const PRESS := 6
const TOY := "bike_scrapper"
## Where each camera outside stands and looks, in the player's frame.
const CAMERAS := {
	"front": [Vector3(0.7, 1.45, -1.9), Vector3(0.0, 1.25, 0.0), 40.0],
	"side": [Vector3(2.1, 1.45, -0.5), Vector3(0.0, 1.25, -0.2), 40.0],
}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "items": "rifle_carbine,pistol_service,blade_scrap,toy", "views": "first,third,front",
			"every": "3", "to": "300", "size": "360", "kit": "", "hold": ""}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	for item: String in String(opts["items"]).split(",", false):
		var kit: Array = ["plate_light"] + Array(String(opts["kit"]).split(",", false))
		kit.push_front("rifle_carbine" if item == "toy" else item)
		await _film(v, out_dir.path_join(opts["tag"]).path_join(item), item, kit, opts)


## The key held down from `PRESS` to frame 280, the mouse with it.
static func _hold(controller: PlayerController, frame: int) -> void:
	if frame == PRESS:
		Input.action_press("inspect")
	elif frame == 280:
		Input.action_release("inspect")
	if not controller.inspect_turning:
		return
	if frame > 60 and frame <= 140:
		controller.turn_inspected(Vector2(6.0, 0.0))
	elif frame > 150 and frame <= 200:
		controller.turn_inspected(Vector2(-4.0, 3.0))
	elif frame > 210 and frame <= 270:
		controller.turn_inspected(Vector2(-4.0, -6.0))


static func _film(v: Node, dir: String, item: String, kit: Array, opts: Dictionary) -> void:
	var staged := await RangeStage.stage(v, kit)
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	controller.set_physics_process(true)
	if item == "toy":
		p.toy_in_hand = TOY
		raid.state_for(p).stowed.append(TOY)
		controller.held_toy = TOY
	for i in p.weapons.size():
		if p.weapons[i].item_id == item:
			p._draw_weapon(i)
	var cam := Camera3D.new()
	raid.add_child(cam)
	# A fill light on the camera, so dark armor reads.
	var fill := OmniLight3D.new()
	fill.omni_range = 6.0
	cam.add_child(fill)
	var size := int(opts["size"])
	for view: String in String(opts["views"]).split(",", false):
		var to := dir.path_join(view)
		DirAccess.make_dir_recursive_absolute(to)
		var own := view == "first" or view == "third"
		(staged.hud as CanvasLayer).visible = own
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		controller.stop_inspect()
		for i in 60:
			await v.get_tree().process_frame
		if own:
			controller.camera.make_current()
		else:
			var spot: Array = CAMERAS[view]
			cam.fov = spot[2]
			cam.global_position = p.global_position + (spot[0] as Vector3)
			cam.look_at(p.global_position + (spot[1] as Vector3))
			cam.make_current()
		for frame in int(opts["to"]):
			if opts["hold"] != "":
				_hold(controller, frame)
			elif frame == PRESS:
				controller.start_inspect()
			var keep := frame % int(opts["every"]) == 0
			RenderingServer.render_loop_enabled = keep
			await v.get_tree().process_frame
			if not keep:
				continue
			await RenderingServer.frame_post_draw
			var image := v.get_viewport().get_texture().get_image()
			image.resize(roundi(float(image.get_width()) * size / image.get_height()), size, Image.INTERPOLATE_BILINEAR)
			image.save_jpg(to.path_join("%03d.jpg" % frame), 0.9)
		RenderingServer.render_loop_enabled = true
		print("filmed ", to)
	raid.queue_free()
	await v._settle(3)
