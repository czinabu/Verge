extends RefCounted
## How a string of blows ends (`MeleeWeapon.ending`), filmed from the side on
## the Test Range against a foe who holds the guard or stands open, frame by
## frame for a clip.
##   visual_check.tscn -- <dir> --melee-endings-only [only=<name>,...] [every=2] [view=side|first|third]
##       (run with --fixed-fps 60)
## Saves `<dir>/melee_endings/<name>_<frame>.png`, a frame each `every` ticks.

const RangeShots := preload("res://tests/visual/range.gd")
## Name: [weapon, taps before the last blow, the last blow is held, a pause
## before it, the foe holds the guard].
const SHOTS := {
	"sword_opener": ["blade_scrap", 1, true, false, true],
	"sword_late": ["blade_scrap", 1, false, true, true],
	"sword_finish": ["blade_scrap", 2, true, false, false],
	"knife_finish": ["knife_gutter", 2, true, false, true],
	"axe_finish": ["axe_splitter", 2, true, false, true],
	"hammer_finish": ["hammer_breaker", 2, true, false, false],
	"katana_finish": ["blade_arc", 2, true, false, false],
	"spear_finish": ["spear_lancer", 2, true, false, false],
	"hook_finish": ["blade_hook", 2, true, false, false],
	"fists_finish": ["fists", 2, true, false, false],
}
## Ticks filmed after the last blow lands.
const AFTER := 44


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var only: PackedStringArray = []
	var every := 2
	var view := "side"
	for arg in args:
		if arg.begins_with("only="):
			only = arg.trim_prefix("only=").split(",")
		elif arg.begins_with("every="):
			every = maxi(int(arg.trim_prefix("every=")), 1)
		elif arg.begins_with("view="):
			view = arg.trim_prefix("view=")
	var s: Dictionary = await RangeShots.stage(v, ["blade_scrap"])
	var p: Actor = s.player
	(s.hud as CanvasLayer).visible = false
	(s.controller as PlayerController).set_physics_process(false)
	(s.controller as PlayerController).view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	p.set_physics_process(true)
	var at := p.global_position
	var foe: Actor = (s.raid as Raid).spawn_bot("Foe", at + Vector3(0, 0, -1.7), 3, false, "blades", 1)
	await v._settle(3)
	var brain := foe.get_node_or_null("Brain")
	if brain != null:
		brain.queue_free()
	Loadout.refit(foe, ["blade_scrap"])
	foe.active_weapon_index = 0
	var camera := Camera3D.new()
	camera.fov = 42.0
	(s.raid as Raid).add_child(camera)
	camera.global_position = at + Vector3(6.2, 1.9, -0.4)
	camera.look_at(at + Vector3(0, 0.95, -1.7))
	if view == "side":
		camera.make_current()
	else:
		(s.controller as PlayerController).camera.make_current()
	var dir := out_dir.path_join("melee_endings" if view == "side" else "melee_endings_" + view)
	DirAccess.make_dir_recursive_absolute(dir)
	for shot: String in SHOTS:
		if only.is_empty() or shot in only:
			await _film(v, p, foe, at, shot, dir, every)
	RenderingServer.render_loop_enabled = true


static func _film(v: Node, p: Actor, foe: Actor, at: Vector3, shot: String, dir: String, every: int) -> void:
	var plan: Array = SHOTS[shot]
	RenderingServer.render_loop_enabled = false
	if plan[0] == "fists":
		p.active_weapon_index = Actor.FISTS
	else:
		Loadout.refit(p, [plan[0]])
		p.active_weapon_index = 0
	for who: Actor in [p, foe]:
		who.velocity = Vector3.ZERO
		who.cmd.primary = false
		who.cmd.secondary = false
		who.protected_left = 0.0
		who.health.max_health = 9999.0
		who.health.health = 9999.0
	await v._settle(70)
	p.global_position = at
	foe.global_position = at + Vector3(0, 0, -2.3 if plan[0] == "spear_lancer" else -1.6)
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	p.turn_request = NAN
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	var blade := p.get_active_weapon() as MeleeWeapon
	blade.combo_step = 0
	var struck := {"n": 0}
	var count := func(kind: String) -> void:
		if kind in ["light", "heavy"]:
			struck["n"] += 1
	blade.swung.connect(count)
	var blows := int(plan[1]) + 1
	var wait := 0
	var after := 0
	var pressed := 0
	var frame := 0
	foe.cmd.secondary = plan[4]
	await v._settle(30)
	for tick in 420:
		foe.thin(1)
		foe.stamina = foe.max_stamina
		p.stamina = p.max_stamina
		if not is_nan(p.turn_request):
			p.cmd.yaw = p.turn_request
			p.cmd.aim_dir = Basis(Vector3.UP, p.cmd.yaw) * Vector3.FORWARD
			p.turn_request = NAN
		var last := int(struck["n"]) == blows - 1
		if last and plan[3]:
			wait = wait + 1 if not blade.is_busy() else 0
		var may: bool = int(struck["n"]) < blows and not (last and plan[3] and wait < int(blade.late_after * 60.0) + 3 and pressed == 0)
		if last and plan[2]:
			p.cmd.primary_pressed = may and pressed == 0
			p.cmd.primary = may
			pressed += 1
		else:
			p.cmd.primary_pressed = may and tick % 6 == 0 and not blade.is_winding_up()
			p.cmd.primary = p.cmd.primary_pressed
		var draw := tick % every == 0
		RenderingServer.render_loop_enabled = draw
		if draw:
			# Drawn at the end of this tick, and back at the start of the
			# next, before the bodies step: a one-tick press lasts one tick.
			await RenderingServer.frame_post_draw
			v.get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%03d.png" % [shot, frame]))
			frame += 1
		await v.get_tree().physics_frame
		if int(struck["n"]) >= blows:
			after += 1
			if after >= AFTER:
				break
	blade.swung.disconnect(count)
	foe.cmd.secondary = false
	print("%s: %d frames, ended as %s" % [shot, frame, blade.ending])
