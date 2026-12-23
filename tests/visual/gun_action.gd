extends RefCounted
## `--gun-action-only`, a mode `visual_check.gd` finds by itself: a gun's
## moving parts and its reload on the Test Range, filmed close from beside
## the gun or from the eyes. Only the frames kept are drawn, so a gun takes
## about a minute in the cloud.
##
##   visual_check.tscn -- <dir> --gun-action-only [--guns id,id]
##       [--views left,right,first] [--what shot,reload,empty] [--every 1]
##       [--tag before]
##
## saves `<dir>/gun_action/<tag>/<gun>_<what>_<view>/NNN.jpg`, one picture
## every `--every` frames, and prints what the reload is heard doing when.

const RangeShots := preload("res://tests/visual/range.gd")
const GUNS := ["pistol_service", "shotgun_breacher", "pistol_hand_cannon", "rifle_carbine"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var guns := Array(RangeShots._arg(args, "--guns", ",".join(GUNS)).split(",", false))
	var views := Array(RangeShots._arg(args, "--views", "left").split(",", false))
	var whats := Array(RangeShots._arg(args, "--what", "shot,empty").split(",", false))
	var every := maxi(int(RangeShots._arg(args, "--every", "1")), 1)
	var dir := out_dir.path_join("gun_action").path_join(tag)
	for id: String in guns:
		RenderingServer.render_loop_enabled = false
		var staged: Dictionary = await RangeShots.stage(v, [id])
		var p: Actor = staged.player
		# The gun's clock runs with the body (the stage stands it still).
		p.set_physics_process(true)
		(staged.hud as CanvasLayer).visible = false
		var controller: PlayerController = staged.controller
		var gun := p.get_active_weapon() as Gun
		if gun == null:
			print("gun action: %s drew no gun" % id)
			continue
		var cam := Camera3D.new()
		cam.fov = 45.0
		cam.near = 0.02
		(staged.raid as Node).add_child(cam)
		for view: String in views:
			for what: String in whats:
				await _film(v, p, gun, controller, cam, view, what, every, dir.path_join("%s_%s_%s" % [id, what, view]))
		RenderingServer.render_loop_enabled = true
		(staged.raid as Node).queue_free()
		await v._settle(2)


static func _film(v: Node, p: Actor, gun: Gun, controller: PlayerController, cam: Camera3D, view: String,
		what: String, every: int, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	gun._reload_left = 0.0
	gun.ammo_in_mag = {"shot": 3, "empty": 0}.get(what, maxi(gun.mag_size - 3, 1))
	p.ammo_from_pack = false
	gun.reserve_ammo = 60
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	if view == "first":
		controller.camera.make_current()
	else:
		cam.make_current()
	await v._settle(40)
	var clock := [0]
	var said := func(step: String) -> void: print("heard %s %s %d" % [dir.get_file(), step, clock[0]])
	gun.reload_step.connect(said)
	var frames := int(gun.fire_interval * 60.0) + 12
	if what == "shot":
		gun._fire()
	else:
		gun.start_reload()
		frames = int(gun.reload_time * 60.0) + 12
	for i in frames:
		clock[0] = i
		if view != "first":
			# Beside the gun, and with it as it comes in and goes back out.
			# (`Gun.muzzle_point` knows where the gun is drawn, not parked.)
			var side := -1.0 if view == "left" else 1.0
			var muzzle := gun.muzzle_point(gun.visual.global_position)
			var at := gun.ejection_point(muzzle, -p.global_basis.z) + Vector3(0, -0.06, 0)
			cam.global_position = at + p.global_basis * Vector3(0.55 * side, 0.12, -0.3)
			cam.look_at(at)
		RenderingServer.render_loop_enabled = i % every == 0
		await v.get_tree().process_frame
		if i % every == 0:
			await RenderingServer.frame_post_draw
			v.get_viewport().get_texture().get_image().save_jpg(dir.path_join("%03d.jpg" % (i / every)), 0.9)
	RenderingServer.render_loop_enabled = false
	gun.reload_step.disconnect(said)
	await v._settle(30)
