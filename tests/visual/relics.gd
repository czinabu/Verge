extends RefCounted
## `--relics-only`, a mode `visual_check.gd` finds by itself, on the Test
## Range: the artifacts' relics at work (`RelicView`). Saves to
## `<dir>/relics/`, for each relic: on the hip, raised and open in the hand
## (first and third person), and what it does: Time Rewind's ghost running
## back, Phase Cloak's haze (first and third person), Overclock Core's blue
## rig and its burnout, Static Bloom's dome and arcs.
##
##   visual_check.tscn -- <dir> --relics-only [--relic artifact_cloak,artifact_bloom]

const RangeShots := preload("res://tests/visual/range.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("relics")
	DirAccess.make_dir_recursive_absolute(dir)
	var relics: Array = ["artifact_rewind", "artifact_cloak", "artifact_overclock", "artifact_bloom"]
	var picked := args.find("--relic")
	if picked >= 0 and picked + 1 < args.size():
		relics = Array(args[picked + 1].split(",", false))
	for relic: String in relics:
		var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine", "blade_scrap", "plate_light", "jetpack_mk1", relic])
		var raid: Raid = staged.raid
		var p: Actor = staged.player
		var controller: PlayerController = staged.controller
		(staged.hud as CanvasLayer).visible = false
		var cam := Camera3D.new()
		cam.fov = 40.0
		raid.add_child(cam)
		var skeleton := p.find_child("*Skeleton*", true, false) as Skeleton3D
		var ahead := Vector3(skeleton.global_basis.z.x, 0, skeleton.global_basis.z.z).normalized()
		var left := Vector3.UP.cross(ahead)
		p.set_physics_process(true)
		# Long enough for a rewind to have somewhere to go back to.
		await v._settle(20)
		var tag := relic.trim_prefix("artifact_")
		var relic_at := func() -> Vector3:
			var node := p.find_child("Relic", true, false) as Node3D
			return node.global_position if node != null else p.global_position + Vector3(0, 1.0, 0)

		# On the hip, from the left and a little ahead.
		cam.global_position = relic_at.call() + left * 0.9 + ahead * 0.5 + Vector3(0, 0.25, 0)
		cam.look_at(relic_at.call())
		cam.make_current()
		await v._settle(20)
		await v._shot(dir.path_join(tag + "_belt.png"))

		# Raised and open: held at the top of a long raise.
		p.artifact.windup = 600.0
		p.artifact.activate()
		# Near the top of the raise (a slow software render runs many ticks a frame).
		p.artifact.windup_left = 30.0
		await v._settle(30)
		cam.fov = 50.0
		cam.global_position = p.global_position + ahead * 1.6 + left * 0.9 + Vector3(0, 1.75, 0)
		cam.look_at(p.global_position + Vector3(0, 1.4, 0))
		await v._settle(4)
		await v._shot(dir.path_join(tag + "_raised_third.png"))
		cam.global_position = relic_at.call() + ahead * 0.35 + left * 0.15 + Vector3(0, 0.12, 0)
		cam.look_at(relic_at.call())
		await v._settle(3)
		await v._shot(dir.path_join(tag + "_raised_close.png"))
		controller.view_mode = PlayerController.ViewMode.FIRST
		controller.camera.make_current()
		await v._settle(8)
		await v._shot(dir.path_join(tag + "_raised_first.png"))
		cam.make_current()
		cam.fov = 55.0

		match tag:
			"rewind":
				p.artifact.windup_left = 0.0
				p.artifact.windup = 0.3
				p.artifact.attune(relic)
				p.artifact.windup = 0.3
				var start := p.global_position
				for i in 50:
					p.global_position = start + ahead * (0.12 * i) + left * (0.05 * i)
					p.velocity = ahead * 7.0
					await v.get_tree().physics_frame
				cam.global_position = start + ahead * 3.0 - left * 7.0 + Vector3(0, 2.4, 0)
				cam.look_at(start + ahead * 3.0 + Vector3(0, 0.9, 0))
				p.artifact.activate()
				p.artifact.windup_left = 0.01
				Engine.time_scale = 0.08
				await v._settle(14)
				await v._shot(dir.path_join("rewind_ghost.png"))
				Engine.time_scale = 1.0
			"cloak":
				p.artifact.windup_left = 0.01
				p.artifact.duration = 600.0
				await v._settle(10)
				p.artifact.active_left = 300.0
				cam.global_position = p.global_position + ahead * 3.0 + left * 1.2 + Vector3(0, 1.6, 0)
				cam.look_at(p.global_position + Vector3(0, 1.0, 0))
				await v._settle(20)
				await v._shot(dir.path_join("cloak_third.png"))
				p.velocity = ahead * 12.0
				p.global_position += Vector3(0, 0, 0)
				await v._settle(3)
				await v._shot(dir.path_join("cloak_third_flicker.png"))
				controller.view_mode = PlayerController.ViewMode.FIRST
				controller.camera.make_current()
				await v._settle(10)
				await v._shot(dir.path_join("cloak_first.png"))
				cam.make_current()
				p.artifact.active_left = 0.0
			"overclock":
				p.artifact.windup_left = 0.0
				p.artifact.cooldown_left = 0.0
				p.artifact.windup = 0.2
				p.cmd.jump_pressed = true
				await v._settle(1)
				p.cmd.jump_pressed = false
				p.cmd.jump = true
				await v._settle(40)
				p.artifact.duration = 600.0
				p.artifact.activate()
				await v._settle(20)
				p.artifact.active_left = 300.0
				cam.global_position = p.global_position - ahead * 3.0 + left * 1.5 + Vector3(0, 0.6, 0)
				cam.look_at(p.global_position + Vector3(0, 1.1, 0))
				await v._settle(10)
				await v._shot(dir.path_join("overclock_rig.png"))
				p.artifact.active_left = 0.02
				Engine.time_scale = 0.08
				await v._settle(8)
				await v._shot(dir.path_join("overclock_burnout.png"))
				Engine.time_scale = 1.0
				p.cmd.jump = false
			"bloom":
				p.artifact.windup_left = 0.0
				var placed := 0
				for bot: Variant in raid.bots:
					if placed >= 3 or not is_instance_valid(bot) or (bot as Actor).is_dead:
						continue
					var a := TAU * placed / 3.0 + 0.4
					(bot as Actor).flight.enabled = true
					(bot as Actor).global_position = p.global_position + Vector3(cos(a), 0, sin(a)) * 5.0
					placed += 1
				await v._settle(10)
				cam.global_position = p.global_position + ahead * 12.0 + left * 6.0 + Vector3(0, 6.0, 0)
				cam.look_at(p.global_position + Vector3(0, 1.0, 0))
				var reached := []
				p.artifact.bloomed.connect(func(bodies: Array) -> void: reached.append(bodies.size()))
				p.artifact.cooldown_left = 0.0
				p.artifact.windup = 0.3
				p.artifact.activate()
				p.artifact.windup_left = 0.01
				Engine.time_scale = 0.05
				await v._settle(6)
				print("relics: the bloom reached ", reached)
				await v._shot(dir.path_join("bloom_dome.png"))
				await v._settle(6)
				await v._shot(dir.path_join("bloom_dome_late.png"))
				Engine.time_scale = 1.0
		raid.queue_free()
		await v._settle(3)
	print("relics: saved to ", dir)
