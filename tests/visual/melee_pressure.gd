extends RefCounted
## A guard that breaks and the blow that finishes it (`MeleeWeapon.pressure`,
## `_finish_open`), filmed on the Test Range: two lights break a worn foe, it
## sinks down, and the next press ends it.
##   visual_check.tscn -- <dir> --melee-pressure-only [only=<item id>|fists,...] [foe=blades|gunners] [tough] [every=2] [view=side|first|third]
##       (run with --fixed-fps 60)
## Saves `<dir>/melee_pressure_<view>/<id>_<frame>.png`.

const RangeShots := preload("res://tests/visual/range.gd")
const ARMS := ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker", "spear_lancer",
		"blade_hook", "fists"]
## Ticks the broken guard is left to be seen, and ticks filmed after the finish.
const LOOK := 26
const AFTER := 70


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"only": "", "foe": "blades", "every": "2", "view": "side"}
	for arg in args:
		var pair := arg.split("=")
		if pair.size() == 2 and opts.has(pair[0]):
			opts[pair[0]] = pair[1]
	var s: Dictionary = await RangeShots.stage(v, ["blade_scrap"])
	var p: Actor = s.player
	var raid: Raid = s.raid
	(s.hud as CanvasLayer).visible = false
	var controller: PlayerController = s.controller
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST if opts.view == "first" else PlayerController.ViewMode.THIRD
	p.set_physics_process(true)
	var at := p.global_position
	var camera := Camera3D.new()
	camera.fov = 42.0
	raid.add_child(camera)
	camera.global_position = at + Vector3(6.2, 1.9, -0.4)
	camera.look_at(at + Vector3(0, 0.95, -1.7))
	(camera if opts.view == "side" else controller.camera).make_current()
	var dir := out_dir.path_join("melee_pressure_" + str(opts.view))
	DirAccess.make_dir_recursive_absolute(dir)
	for id: String in ARMS:
		if opts.only == "" or id in str(opts.only).split(","):
			await _film(v, raid, p, at, id, str(opts.foe), args.has("tough"), dir, int(opts.every))
	RenderingServer.render_loop_enabled = true


static func _film(v: Node, raid: Raid, p: Actor, at: Vector3, id: String, kind: String, tough: bool, dir: String,
		every: int) -> void:
	RenderingServer.render_loop_enabled = false
	if id == "fists":
		p.active_weapon_index = Actor.FISTS
	else:
		Loadout.refit(p, [id])
		p.active_weapon_index = 0
	p.velocity = Vector3.ZERO
	p.global_position = at
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	var foe := raid.spawn_bot("Foe", at + Vector3(0, 0, -2.3 if id == "spear_lancer" else -1.6), 3, false, kind, 1)
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	await v._settle(70)
	var blade := p.get_active_weapon() as MeleeWeapon
	foe.health.max_health = 260.0 if tough else 190.0
	foe.health.health = foe.health.max_health
	foe.stamina = blade.light_damage * blade.pressure * 1.5
	var broke := -1
	var ended := -1
	var frame := 0
	for tick in 420:
		if not is_instance_valid(foe):
			break
		foe.thin(1)
		foe._stamina_wait = 1.0
		foe.cmd.crouch = foe.broken_left > 0.0
		if broke < 0 and foe.broken_left > 0.0:
			broke = tick
		if broke >= 0 and ended < 0 and (foe.is_dead or foe.broken_left <= 0.0):
			ended = tick
		var press := tick % 6 == 0 and not blade.is_winding_up() if broke < 0 else tick == broke + LOOK
		p.cmd.primary_pressed = press
		p.cmd.primary = press
		var draw := tick % every == 0
		RenderingServer.render_loop_enabled = draw
		if draw:
			await RenderingServer.frame_post_draw
			v.get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%03d.png" % [id, frame]))
			frame += 1
		await v.get_tree().physics_frame
		if ended >= 0 and tick > ended + AFTER:
			break
	print("%s: broke at tick %d, finished at %d, %d frames" % [id, broke, ended, frame])
	p.cmd.primary = false
	p.cmd.primary_pressed = false
	if is_instance_valid(foe):
		raid._remove_actor(foe)
	await v._settle(5)
