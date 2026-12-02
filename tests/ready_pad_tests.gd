extends RefCounted
## Checks the Ready Room's pads (DESIGN.md "Home base"): one per squadmate
## in a row by the door in every hub shape, inside the hub and clear of the
## walk to the door, lit with a card while someone stands on one and dark
## again when they step off. Called from the test runner (`-- --only ready_pad`).

const BasePlan := preload("res://core/base/base_plan.gd")
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const SocialService := preload("res://core/social/social_service.gd")


static func run(t: Node) -> void:
	print("Ready pads")
	await _placed(t)
	await _standing(t)


## Every shape: a pad per squadmate, inside the hub, apart, and clear of the
## door's walk and the plan table.
static func _placed(t: Node) -> void:
	t.check(HomeBase.READY_PADS == SocialService.MAX_SQUAD, "a ready pad for every place in a squad")
	var base := HomeBase.new()
	base.show_gear([], {}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(3)
	for shape: String in BasePlan.SHAPES:
		var plan := BasePlan.clean(null)
		plan["shape"] = shape
		base.show_gear([], {}, BaseUpgrades.full(), plan)
		await t.frames(2)
		var spots := base.ready_pad_spots()
		t.check(base.ready_pads.size() == HomeBase.READY_PADS, "%s: every ready pad is built" % shape)
		var inside := true
		var apart := true
		for i in spots.size():
			var at: Vector3 = spots[i]
			for edge: Vector3 in [Vector3(HomeBase.READY_PAD_RADIUS, 0, 0), Vector3(-HomeBase.READY_PAD_RADIUS, 0, 0),
					Vector3(0, 0, HomeBase.READY_PAD_RADIUS), Vector3(0, 0, -HomeBase.READY_PAD_RADIUS)]:
				inside = inside and base.in_hub(at + edge + Vector3(0, 0.5, 0))
			if i > 0:
				apart = apart and spots[i].x - spots[i - 1].x >= HomeBase.READY_PAD_RADIUS * 2.0 + 0.2
		t.check(inside, "%s: every ready pad lies inside the hub" % shape)
		t.check(apart, "%s: the ready pads do not overlap" % shape)
		var lane := true
		for at: Vector3 in spots:
			lane = lane and absf(at.x) >= HomeBase.READY_PAD_RADIUS
		t.check(lane, "%s: the walk to the door runs between the pads" % shape)
		t.check(spots[0].z - HomeBase.READY_PAD_RADIUS > HomeBase.PLAN_RADIUS + 1.5, "%s: the pads stand clear of the plan table" % shape)
		t.check(base.ready_pads[0].get_parent() == base, "%s: the pads are part of the hub" % shape)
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
