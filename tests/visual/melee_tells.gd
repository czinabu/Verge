extends RefCounted
## What a blow on its way looks like on the attacker (`StrikeTell`), from
## the eyes of the one it is coming at: a light, a heavy, a kick and an axe's
## hook, each at a few moments of its windup, on the Test Range.
##   visual_check.tscn -- <dir> --melee-tells-only [view=third] [weapon=<id>]
##       [only=light,heavy,kick,hook]      (run with --fixed-fps 60)

const RangeShots := preload("res://tests/visual/range.gd")

## Ticks from the press each picture is taken at (a heavy's windup starts
## once the press has been held `hold_time`).
const MOMENTS := {"light": [5, 9, 13], "heavy": [21, 30, 38], "kick": [4, 11, 19], "hook": [4, 11, 19]}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var third := "view=third" in args
	var weapon := ""
	var only: PackedStringArray = []
	for arg in args:
		if arg.begins_with("weapon="):
			weapon = arg.trim_prefix("weapon=")
		elif arg.begins_with("only="):
			only = arg.trim_prefix("only=").split(",")
	var s: Dictionary = await RangeShots.stage(v, ["blade_scrap"])
	var raid: Raid = s.raid
	var p: Actor = s.player
	var controller: PlayerController = s.controller
	controller.view_mode = PlayerController.ViewMode.THIRD if third else PlayerController.ViewMode.FIRST
	p.active_weapon_index = 0
	p.set_physics_process(true)
	controller.set_physics_process(false)
	p.health.max_health = 9999.0
	p.health.health = 9999.0
	var at := p.global_position
	var foe := raid.spawn_bot("Foe", at + Vector3(0, 0, -2.0), 3, false, "blades", 1)
	await v._settle(3)
	var brain := foe.get_node_or_null("Brain")
	if brain != null:
		brain.queue_free()
	foe.protected_left = 0.0
	DirAccess.make_dir_recursive_absolute(out_dir)
	for move: String in MOMENTS:
		if not only.is_empty() and move not in only:
			continue
		if weapon != "fists":
			Loadout.refit(foe, [weapon if weapon != "" else ("axe_splitter" if move == "hook" else "blade_scrap")])
		foe.active_weapon_index = Actor.FISTS if weapon == "fists" else 0
		foe.cmd.yaw = PI
		foe.cmd.aim_dir = Vector3.BACK
		foe.stamina = foe.max_stamina
		await v._settle(70)
		p.global_position = at
		foe.global_position = at + Vector3(0, 0, -2.0)
		await v._settle(5)
		await v.get_tree().physics_frame
		var moments: Array = MOMENTS[move]
		for tick: int in int(moments[-1]) + 1:
			foe.thin(1)
			foe.cmd.kick_pressed = move == "kick" and tick == 0
			foe.cmd.weapon_ability_pressed = move == "hook" and tick == 0
			foe.cmd.primary_pressed = move in ["light", "heavy"] and tick == 0
			foe.cmd.primary = move == "light" and tick < 1 or move == "heavy" and tick < 20
			await v.get_tree().physics_frame
			if tick in moments:
				await RenderingServer.frame_post_draw
				v.get_viewport().get_texture().get_image().save_png(
						out_dir.path_join("tell_%s_%d.png" % [move, moments.find(tick) + 1]))
		foe.cmd.primary = false
		foe.cmd.primary_pressed = false
		foe.cmd.kick_pressed = false
		foe.cmd.weapon_ability_pressed = false
