extends RefCounted
## Checks the Ready Room's pads (DESIGN.md "Home base"): one per squadmate
## in a row before the briefing room's war table in every style, lit with a card while someone stands on one and dark
## again when they step off. Called from the test runner (`-- --only ready_pad`).

const BasePlan := preload("res://core/base/base_plan.gd")
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const SocialService := preload("res://core/social/social_service.gd")


static func run(t: Node) -> void:
	print("Ready pads")
	await _placed(t)
	await _standing(t)


## Every briefing room style, wherever the room stands: a pad per
## squadmate in a row before the war table, inside the room, apart, clear of
## the table and of where the portal opens.
static func _placed(t: Node) -> void:
	t.check(HomeBase.READY_PADS == SocialService.MAX_SQUAD, "a ready pad for every place in a squad")
	var base := HomeBase.new()
	base.show_gear([], {}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(3)
	for style: String in BasePlan.styles("briefing"):
		for shape: String in ["hall", "spine"]:
			var plan := BasePlan.clean(null)
			plan["shape"] = shape
			plan["styles"]["briefing"] = style
			if shape == "spine":
				# The briefing room in another socket.
				plan = BasePlan.place(plan, "E1", "briefing")
				plan["shape"] = shape
				plan["styles"]["briefing"] = style
			base.show_gear([], {}, BaseUpgrades.full(), plan)
			await t.frames(2)
			var tag := "%s, %s" % [style, shape]
			var spots := base.ready_pad_spots()
			t.check(base.ready_pads.size() == HomeBase.READY_PADS, "%s: every ready pad is built" % tag)
			var inside := true
			var apart := true
			var clear := true
			var table := base.war_transform()
			var size := base.war_table_size(style)
			var portal := base.war_portal_spot().origin
			for i in spots.size():
				var at: Vector3 = spots[i]
				for edge: Vector3 in [Vector3(HomeBase.READY_PAD_RADIUS, 0, 0), Vector3(-HomeBase.READY_PAD_RADIUS, 0, 0),
						Vector3(0, 0, HomeBase.READY_PAD_RADIUS), Vector3(0, 0, -HomeBase.READY_PAD_RADIUS)]:
					inside = inside and base.in_briefing(at + edge + Vector3(0, 0.5, 0))
				if i > 0:
					apart = apart and spots[i].distance_to(spots[i - 1]) >= HomeBase.READY_PAD_RADIUS * 2.0 + 0.05
				var local := table.affine_inverse() * at
				# The portal stands across the way in: the pads keep clear of
				# its depth (half a metre either side of it).
				var room_at := base.room_transform("briefing").affine_inverse()
				var off_table := local.z - HomeBase.READY_PAD_RADIUS > size.y * 0.5
				if HomeBase.war_table_round(style):
					off_table = local.z > 0.0 and Vector2(local.x, local.z).length() - HomeBase.READY_PAD_RADIUS > size.x * 0.5
				clear = clear and off_table \
						and (room_at * at).z + HomeBase.READY_PAD_RADIUS < (room_at * portal).z - 0.8
			t.check(inside, "%s: every ready pad lies inside the briefing room" % tag)
			t.check(apart, "%s: the ready pads do not overlap" % tag)
			t.check(clear, "%s: the pads stand before the war table, clear of it and of the portal" % tag)
			t.check(base.ready_pads[0].get_parent() == base, "%s: the pads are part of the base" % tag)
	base.queue_free()
	await t.frames(2)


## Stepping on a pad lights it and shows the player's card; stepping off puts
## it out. No pad is lit at the spawn point.
static func _standing(t: Node) -> void:
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "frame_trooper"], {"primary": "rifle_carbine", "frame": "frame_trooper"})
	t.add_child(base)
	await t.frames(6)
	t.check(base.on_pads().is_empty(), "nobody stands on a pad at the spawn point")
	var spot: Vector3 = base.ready_pad_spots()[1]
	base.player.global_position = base.to_global(spot + Vector3(0, 0.1, 0))
	base.player.velocity = Vector3.ZERO
	await t.frames(3)
	var pad: Node3D = base.ready_pads[1]
	var card := pad.get_node("Card") as Label3D
	t.check(base.pad_of(base.player) == 1, "the player stands on the pad they stepped on")
	t.check(pad.get_node("Lit").visible and not pad.get_node("Dim").visible, "a pad lights while someone stands on it")
	t.check(card.visible and card.text.begins_with("You"), "the pad's card names you")
	t.check("READY" in card.text and base.player.frame_name in card.text, "the card shows your armor and that you are ready")
	t.check(not base.ready_pads[0].get_node("Lit").visible, "the other pads stay dark")
	base.player.global_position = base.to_global(base.spawn_point)
	await t.frames(3)
	t.check(base.pad_of(base.player) == -1 and not pad.get_node("Lit").visible and not card.visible,
			"stepping off puts the pad out")
	base.queue_free()
	await t.frames(2)
