extends RefCounted
## `--chips-only`, a mode `visual_check.gd` finds by itself, on the Test
## Range: the ability chips at work (`ChipView`). Saves to `<dir>/chips/`:
## the port on the forearm close up (ready, and charging), Phase Step's
## afterimage, Kinetic Barrier's shell struck (third and first person) and
## Shock Pulse's rings and arcs.
##
##   visual_check.tscn -- <dir> --chips-only [--chip chip_blink,chip_pulse]

const RangeShots := preload("res://tests/visual/range.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("chips")
	DirAccess.make_dir_recursive_absolute(dir)
	var chips: Array = ["chip_blink", "chip_barrier", "chip_pulse"]
	var picked := args.find("--chip")
	if picked >= 0 and picked + 1 < args.size():
		chips = Array(args[picked + 1].split(",", false))
	for chip: String in chips:
		var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine", "blade_scrap", "plate_light", chip])
		var raid: Raid = staged.raid
		var p: Actor = staged.player
		var controller: PlayerController = staged.controller
		(staged.hud as CanvasLayer).visible = false
		var cam := Camera3D.new()
		cam.fov = 40.0
		raid.add_child(cam)
		var skeleton := p.find_child("*Skeleton*", true, false) as Skeleton3D
		# The port itself, where the arm is drawn (the bone's pose before the
		# arm's reach for the gun is not where it shows).
		var arm := func() -> Vector3:
			var port := p.find_child("ChipPort", true, false) as Node3D
			return port.get_child(0).global_position if port != null and port.get_child_count() > 0 \
					else p.global_position + Vector3(0, 1.2, 0)
		# The way the body faces (its model faces its own +Z).
		var ahead := Vector3(skeleton.global_basis.z.x, 0, skeleton.global_basis.z.z).normalized()
		var left := Vector3.UP.cross(ahead)
		p.set_physics_process(true)
		var tag := chip.trim_prefix("chip_")
		if chip == "chip_blink":
			# The port, ready, then charging (the wrist up).
			# From outside the arm, away from the chest, a little ahead.
			var out := func() -> Vector3:
				var o: Vector3 = arm.call() - (p.global_position + Vector3(0, 1.3, 0))
				o.y = 0.0
				return o.normalized()
			# Square on to the port's face.
			var face := func() -> Vector3:
				var port := p.find_child("ChipPort", true, false) as Node3D
				return (port.get_child(0) as Node3D).global_basis.y.normalized() if port != null else out.call()
			cam.global_position = arm.call() + face.call() * 0.4 + ahead * 0.1
			cam.look_at(arm.call())
			cam.make_current()
			await v._settle(40)
			await v._shot(dir.path_join("port_ready.png"))
			p.ability.windup = 30.0
			p.ability.activate()
			p.ability.windup_left = 6.0
			await v._settle(20)
			# Charging, the wrist comes up with the port turned to the eyes:
			# what its wearer sees.
			controller.view_mode = PlayerController.ViewMode.FIRST
			controller.camera.make_current()
			await v._settle(6)
			await v._shot(dir.path_join("port_charging.png"))
			cam.make_current()
			p.ability.windup_left = 0.0
			p.ability.cooldown_left = 0.0
			p.ability.windup = 0.12
			await v._settle(10)
			# The step, seen from the side.
			cam.fov = 55.0
			cam.global_position = p.global_position + left * 6.5 + ahead * 4.5 + Vector3(0, 1.8, 0)
			cam.look_at(p.global_position + ahead * 4.0 + Vector3(0, 1.0, 0))
			p.cmd.aim_dir = ahead
			p.ability.activate()
			# Slowed, so a slow software render still catches the afterimage.
			Engine.time_scale = 0.05
			await v._settle(30)
			await v._shot(dir.path_join("blink_side.png"))
			Engine.time_scale = 1.0
		elif chip == "chip_barrier":
			p.ability.duration = 600.0
			p.ability.activate()
			await v._settle(20)
			cam.fov = 50.0
			cam.global_position = p.global_position + ahead * 4.0 + left * 1.5 + Vector3(0, 1.7, 0)
			cam.look_at(p.global_position + Vector3(0, 1.0, 0))
			cam.make_current()
			p.ability.active_left = 300.0
			await v._settle(10)
			for at: Vector3 in [Vector3(0.3, 1.5, -0.6), Vector3(-0.4, 0.8, -0.7)]:
				ChipView.struck(p.global_position + p.global_basis * at)
			await v._settle(6)
			await v._shot(dir.path_join("barrier_third.png"))
			p.ability.active_left = 60.0
			controller.view_mode = PlayerController.ViewMode.FIRST
			controller.camera.make_current()
			await v._settle(20)
			ChipView.struck(p.global_position + p.global_basis * Vector3(0.2, 1.5, -0.8))
			await v._settle(5)
			await v._shot(dir.path_join("barrier_first.png"))
			cam.make_current()
			p.ability.active_left = 0.0
			Engine.time_scale = 0.05
			await v._settle(14)
			await v._shot(dir.path_join("barrier_break.png"))
			Engine.time_scale = 1.0
		else:
			var placed := 0
			for bot: Variant in raid.bots:
				if placed >= 3 or not is_instance_valid(bot) or (bot as Actor).is_dead:
					continue
				var a := TAU * placed / 3.0 + 0.4
				(bot as Actor).global_position = p.global_position + Vector3(cos(a), 0, sin(a)) * 3.5
				placed += 1
			await v._settle(10)
			cam.fov = 55.0
			cam.global_position = p.global_position + ahead * 7.0 + left * 3.0 + Vector3(0, 4.0, 0)
			cam.look_at(p.global_position + Vector3(0, 0.5, 0))
			cam.make_current()
			p.ability.windup = 30.0
			p.ability.activate()
			p.ability.windup_left = 6.0
			await v._settle(15)
			await v._shot(dir.path_join("pulse_charging.png"))
			var reached := []
			p.ability.pulsed.connect(func(at: PackedVector3Array) -> void: reached.append(at.size()))
			p.ability.windup_left = 0.01
			Engine.time_scale = 0.03
			await v._settle(12)
			print("chips: the pulse reached ", reached)
			await v._shot(dir.path_join("pulse_fired.png"))
			Engine.time_scale = 1.0
		raid.queue_free()
		await v._settle(3)
	print("chips: saved to ", dir)
