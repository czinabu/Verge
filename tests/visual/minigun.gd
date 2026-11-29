extends RefCounted
## `--minigun-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --minigun-only [views=a,b] [gif] [walk]` (run it with
## `--fixed-fps 60`) holds the Storm Cannon braced at the hip and runs its
## barrels through a spin: at rest, spun up on the aim button, firing, then
## let go to run down. A still of each phase from each view goes in
## `minigun/<view>_<phase>.png`, and with `gif` every other frame under
## `minigun/<view>/`. Views: `close` (outside, near the gun), `side` (outside,
## the whole body), `third` (the third-person camera) and `first` (the eyes).
## `walk` jogs ahead through it all.

const VIEWS := ["close", "side", "third", "first"]
## [phase, seconds, aim button, trigger]
const PHASES := [
	["rest", 0.5, false, false],
	["spin_up", 1.0, true, false],
	["firing", 0.8, true, true],
	["spin_down", 1.4, false, false],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var views: Array = VIEWS
	var gif := false
	var walk := false
	for arg in args:
		if arg.begins_with("views="):
			views = Array(arg.trim_prefix("views=").split(","))
		elif arg == "gif":
			gif = true
		elif arg == "walk":
			walk = true
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("minigun"))
	for view: String in views:
		await _film(v, out_dir, view, gif, walk)


static func _film(v: Node, out_dir: String, view: String, gif: bool, walk: bool) -> void:
	var id := "power_storm_cannon"
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await v._settle(5)
	var p := raid.player
	Loadout.set_power(p, id)
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			gun = p.weapons[i]
			p.active_weapon_index = i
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
	cam.current = view in ["close", "side"]
	controller.camera.current = not cam.current
	var frames_dir := out_dir.path_join("minigun/%s" % view)
	if gif:
		DirAccess.make_dir_recursive_absolute(frames_dir)
	var frame := 0
	var tick := 0
	for phase: Array in PHASES:
		var t := 0.0
		while t < float(phase[1]):
			p.active_weapon_index = p.weapons.find(gun)
			p.velocity = p.global_basis * (Vector3(0, 0, -1) * p.walk_speed if walk else Vector3.ZERO)
			p.cmd.secondary = phase[2]
			p.cmd.primary = phase[3]
			gun.ammo_in_mag = maxi(gun.ammo_in_mag, 20)
			# The gun's own tick, as the actor runs it (physics is off).
			gun.handle_input(p.cmd, v.get_process_delta_time())
			var at := p.global_position + Vector3(0, 1.05, 0)
			if view == "close":
				cam.global_position = at + p.global_basis * Vector3(1.25, 0.15, -0.55)
				cam.look_at(at + p.global_basis * Vector3(0.1, -0.05, -0.35))
			else:
				cam.global_position = at + p.global_basis * Vector3(1.6, 0.2, -2.0)
				cam.look_at(at + Vector3(0, -0.1, 0))
			await v.get_tree().process_frame
			var dt := v.get_process_delta_time()
			t += dt
			p.global_position += p.velocity * dt
			tick += 1
			var last := t >= float(phase[1])
			if (gif and tick % 2 == 0) or last:
				await RenderingServer.frame_post_draw
				var img := v.get_viewport().get_texture().get_image()
				if gif and tick % 2 == 0:
					img.save_png(frames_dir.path_join("%04d.png" % frame))
					frame += 1
				if last:
					img.save_png(out_dir.path_join("minigun/%s_%s.png" % [view, phase[0]]))
	print("saved minigun/%s" % view)
	p.cmd.primary = false
	p.cmd.secondary = false
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)
