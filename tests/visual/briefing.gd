extends RefCounted
## `--briefing-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --briefing-only` shoots the briefing room in each of its
## styles from the way in, with the war table's hologram and the world board
## showing made-up news, and the fabricator in the stores.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var news := {}
	var war := 0.2
	for id: String in HomeBase.board_worlds():
		news[id] = {"players": 3 + roundi(war * 10.0), "war": war, "level": "Heated" if war > 0.5 else "Skirmish",
				"bounty": 450 if war > 0.5 else 0, "event": "Supply drop inbound" if war > 0.6 else "", "storm": ""}
		war = fmod(war + 0.35, 1.0)
	for style: String in BasePlan.styles("briefing"):
		var plan := BasePlan.clean(null)
		plan["styles"]["briefing"] = style
		var base := HomeBase.new()
		base.world_status = news
		base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan)
		v.add_child(base)
		var camera := Camera3D.new()
		camera.fov = 70.0
		base.add_child(camera)
		camera.make_current()
		var room := base.room_transform("briefing")
		# Stand the player at the war table so a card shows over it.
		var table := room * base.style_station_spot("briefing", "table", style, true, Transform3D.IDENTITY)
		base.player.global_position = base.to_global(table * Vector3(0, 0.1, 2.0 if style != "theatre" else 1.8))
		await v._settle(30)
		camera.global_transform = base.global_transform * Transform3D(Basis.IDENTITY, room * Vector3(0, 2.6, 1.5))
		camera.look_at(base.to_global(room * Vector3(0, 2.0, -7.0)))
		await v._settle(4)
		await v._shot(out_dir.path_join("briefing_%s.png" % style))
		if style == BasePlan.default_style("briefing"):
			# The table in use: the wheel turned to a world, and the portal
			# it opens by the way in.
			base.use_war()
			camera.global_transform = base.global_transform * base.war_transform() * Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 2.7))
			camera.look_at(base.global_transform * base.war_transform() * Vector3(0, 1.7, 0))
			await v._settle(4)
			await v._shot(out_dir.path_join("briefing_war_table_pick.png"))
			base.leave_war()
			base.open_portal(HomeBase.board_worlds()[0], base.war_portal_spot(), true)
			camera.global_transform = base.global_transform * Transform3D(Basis.IDENTITY, room * Vector3(2.5, 2.2, -6.5))
			camera.look_at(base.to_global(room * Vector3(0, 1.4, -1.6)))
			await v._settle(20)
			await v._shot(out_dir.path_join("briefing_portal.png"))
		if style == "pit":
			camera.look_at(base.to_global(room * Vector3(-4.6, 2.6, -5.2)))
			await v._settle(2)
			await v._shot(out_dir.path_join("briefing_pit_board.png"))
		if style == BasePlan.default_style("briefing"):
			var stores := base.room_transform("stores")
			camera.global_transform = base.global_transform * Transform3D(Basis.IDENTITY, stores * Vector3(1.5, 2.2, 1.5))
			camera.look_at(base.global_transform * base.craft_transform() * Vector3(0, 1.0, 0))
			await v._settle(4)
			await v._shot(out_dir.path_join("stores_fabricator.png"))
		base.queue_free()
		await v._settle(2)
