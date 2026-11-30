extends RefCounted
## `--heavy-weight-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --heavy-weight-only [guns=a,b] [views=a,b]` (run it
## with `--fixed-fps 60`) shows how much a gun weighs in the hands: a jog
## ahead, a sharp stop, a quick turn, then standing still, every other frame
## saved under `heavy_weight/<gun>/<view>/` and a still of each step as
## `heavy_weight/<gun>_<view>_<step>.png`. Views: `side` (outside) and
## `first` (the eyes). Default guns: a rifle beside the Storm Cannon and
## the Rail Lance, so the heavy ones can be set against it.

const GUNS := ["rifle_carbine", "power_storm_cannon", "power_rail_lance"]
const VIEWS := ["side", "first"]
## [step, seconds, walk speeds ahead, turn (radians a second)]
const STEPS := [
	["jog", 1.0, 1.0, 0.0],
	["stop", 0.9, 0.0, 0.0],
	["turn", 0.3, 0.0, 3.0],
	["settle", 0.9, 0.0, 0.0],
	["still", 1.5, 0.0, 0.0],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var guns: Array = GUNS
	var views: Array = VIEWS
	for arg in args:
		if arg.begins_with("guns="):
			guns = Array(arg.trim_prefix("guns=").split(","))
		elif arg.begins_with("views="):
			views = Array(arg.trim_prefix("views=").split(","))
	for id: String in guns:
		for view: String in views:
			await _film(v, out_dir, id, view)


static func _film(v: Node, out_dir: String, id: String, view: String) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	var power := ItemDB.has_tag(id, "power")
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine" if power else id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await v._settle(5)
	var p := raid.player
	if power:
		Loadout.set_power(p, id)
	var gun: Gun = null
	for weapon in p.weapons:
		if weapon is Gun and weapon.item_id == id:
			gun = weapon
	if gun == null:
		push_warning("heavy_weight: no %s" % id)
		raid.queue_free()
		return
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	for i in 60:
		p.active_weapon_index = p.weapons.find(gun)
		await v.get_tree().process_frame
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	controller.yaw = 1.57
	p.rotation.y = 1.57
	controller.pitch = -0.05
	p.cmd.pitch = controller.pitch
	p.cmd.yaw = controller.yaw
	var cam := Camera3D.new()
	cam.fov = 40.0
	raid.add_child(cam)
	cam.current = view == "side"
	controller.camera.current = not cam.current
	var frames_dir := out_dir.path_join("heavy_weight/%s/%s" % [id, view])
	DirAccess.make_dir_recursive_absolute(frames_dir)
	var frame := 0
	var tick := 0
	# Held up as in a fight (the hip), not carried at ease.
	p.cmd.primary = false
	for step: Array in STEPS:
		var t := 0.0
		while t < float(step[1]):
			p.active_weapon_index = p.weapons.find(gun)
			p.velocity = p.global_basis * (Vector3(0, 0, -1) * p.walk_speed * float(step[2]))
			var dt := v.get_process_delta_time()
			p.rotation.y += float(step[3]) * dt
			controller.yaw = p.rotation.y
			p.cmd.yaw = controller.yaw
			var at := p.global_position + Vector3(0, 1.05, 0)
			cam.global_position = at + p.global_basis * Vector3(2.2, 0.15, -0.9)
			cam.look_at(at + p.global_basis * Vector3(0.0, -0.1, -0.3))
			await v.get_tree().process_frame
			t += dt
			p.global_position += p.velocity * dt
			tick += 1
			var last := t >= float(step[1])
			if tick % 2 == 0 or last:
				await RenderingServer.frame_post_draw
				var img := v.get_viewport().get_texture().get_image()
				if tick % 2 == 0:
					img.save_png(frames_dir.path_join("%04d.png" % frame))
					frame += 1
				if last:
					img.save_png(out_dir.path_join("heavy_weight/%s_%s_%s.png" % [id, view, step[0]]))
	print("saved heavy_weight/%s/%s" % [id, view])
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)
