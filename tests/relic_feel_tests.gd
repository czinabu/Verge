extends RefCounted
## The `relic_feel` checks: an artifact's relic is raised before it goes off
## (its windup, the tell others read), a stagger calls the raise off without
## spending it, the signals the relic's look follows (`RelicView`) say what
## happened, every artifact has a relic model whose parts open, and holding
## the chip key raises the artifact while a tap still fires the chip
## (`PlayerController.chip_key`). On the Test Range. The test runner finds
## this file by itself and calls `run(t)`.

const RELICS := ["artifact_rewind", "artifact_cloak", "artifact_overclock", "artifact_bloom"]


static func _range(t: Node, kit_extra: Array[String]) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	var kit: Array[String] = ["rifle_scrap", "blade_scrap", "plate_light", "jetpack_mk1"]
	kit.append_array(kit_extra)
	raid.start(Worlds.get_world("range"), 72, kit)
	for bot in raid.bots:
		var brain := bot.get_node_or_null("Brain")
		if brain != null:
			brain.set_physics_process(false)
	await t.frames(20)
	var p := raid.player
	p.global_position = raid.map.call("stage") + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.protected_left = 0.0
	await t.frames(5)
	return raid


static func _press(t: Node, p: Actor) -> void:
	p.cmd.artifact_pressed = true
	await t.frames(1)
	p.cmd.artifact_pressed = false


static func run(t: Node) -> void:
	print("Relic feel")
	var colours := {}
	for id: String in RELICS:
		var windup := float(ItemDB.item_stats(id).get("windup", 0.0))
		t.check(windup >= 0.2 and windup <= 0.6, "%s is raised for a moment before it goes off (%.2f s)" % [id, windup])
		var path := RelicView.model_path(id)
		t.check(ResourceLoader.exists(path), "%s has its relic model" % id)
		var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
		var moving := 0
		var lit := false
		if scene != null:
			var root := scene.instantiate()
			for node in root.find_children("*", "", true, false):
				var kind := String(node.name).get_slice("_", 0)
				if kind in ["hinge", "slide"]:
					moving += 1
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				var mesh := (mi as MeshInstance3D).mesh
				for i in mesh.get_surface_count() if mesh != null else 0:
					var mat := mesh.surface_get_material(i)
					lit = lit or (mat != null and mat.resource_name.begins_with("Glow"))
			root.free()
		t.check(moving >= 1 and lit, "%s's relic has parts that open (%d) and lit parts" % [id, moving])
		colours[RelicView.color_of(String(ItemDB.item_stats(id).get("effect", "")))] = true
	t.check(colours.size() == RELICS.size(), "each relic has its own colour")

	# Phase Cloak: the press raises the relic, then the cloak goes on.
	var raid := await _range(t, ["artifact_cloak"])
	var p := raid.player
	var seen := {"charging": 0, "used": 0, "called_off": 0, "ended": 0, "recharged": 0}
	p.artifact.charging.connect(func(_e: String) -> void: seen["charging"] += 1)
	p.artifact.used.connect(func(_e: String) -> void: seen["used"] += 1)
	p.artifact.called_off.connect(func() -> void: seen["called_off"] += 1)
	p.artifact.ended.connect(func(_e: String) -> void: seen["ended"] += 1)
	p.artifact.recharged.connect(func() -> void: seen["recharged"] += 1)
	await _press(t, p)
	t.check(p.artifact.is_winding() and seen["charging"] == 1 and seen["used"] == 0 and not p.is_cloaked(),
			"a press first raises the relic")
	t.check(not p.artifact.is_ready(), "a second press while it is raised is not taken")
	t.check(p.artifact.status_text().contains("raising"), "the watch says it is being raised")
	await t.frames(ceili(p.artifact.windup * 60.0) + 2)
	t.check(not p.artifact.is_winding() and seen["used"] == 1 and p.is_cloaked(), "then it goes off")
	p.artifact.on_attack()
	t.check(seen["ended"] == 1 and not p.is_cloaked(), "a broken cloak says it ended")
	p.artifact.cooldown_left = 0.05
	await t.frames(6)
	t.check(seen["recharged"] == 1 and p.artifact.is_ready(), "the relic says when it is ready again")

	# A stagger while it is raised calls it off, costing no use.
	await _press(t, p)
	p.stagger(0.5)
	await t.frames(ceili(p.artifact.windup * 60.0) + 4)
	t.check(seen["called_off"] == 1 and seen["used"] == 1 and not p.is_cloaked(), "a stagger calls the raise off")
	t.check(p.artifact.cooldown_left > 0.0 and p.artifact.cooldown_left <= p.artifact.called_off_rest + 0.01,
			"a called-off relic rests only a moment")
	t.check(p.find_children("RelicView", "RelicView", true, false).is_empty(),
			"headless, nothing of the relic's look is made")

	# Hold G: a tap fires the chip as it is let go, a hold raises the artifact.
	var controller := PlayerController.new()
	controller.actor = p
	p.artifact.cooldown_left = 0.0
	p.stagger_left = 0.0
	t.check(p.artifact.is_ready(), "the cloak is ready again")
	t.check(controller.chip_key(true, true, 10.0) == "" and controller.chip_key(false, true, 10.1) == ""
			and controller.chip_key(false, false, 10.15) == "chip", "with an artifact ready, a tap of G fires the chip as it is let go")
	t.check(controller.chip_key(true, true, 20.0) == "" and controller.chip_key(false, true, 20.0 + controller.artifact_hold) == "artifact"
			and controller.chip_key(false, false, 20.5) == "", "and holding G raises the artifact, once")
	p.artifact.cooldown_left = 30.0
	t.check(controller.chip_key(true, true, 30.0) == "chip", "with none ready, G fires the chip as it goes down")
	controller.free()
	raid.queue_free()
	await t.frames(2)

	# Time Rewind: says the way back once it goes off.
	raid = await _range(t, ["artifact_rewind"])
	p = raid.player
	var trails := []
	p.artifact.rewound.connect(func(trail: PackedVector3Array) -> void: trails.append(trail))
	p.artifact.attune(p.artifact.item_id)
	var start := p.global_position
	await t.frames(40)
	p.global_position = start + Vector3(6, 0, 0)
	await t.frames(3)
	await _press(t, p)
	t.check(trails.is_empty() and p.global_position.distance_to(start) > 4.0, "the rewind waits for the raise")
	await t.frames(ceili(p.artifact.windup * 60.0) + 2)
	t.check(trails.size() == 1 and p.global_position.distance_to(start) < 1.5, "then snaps you back")
	var trail: PackedVector3Array = trails[0] if not trails.is_empty() else PackedVector3Array()
	t.check(trail.size() >= 2 and trail[trail.size() - 1].distance_to(start + Vector3(6, 0, 0)) < 1.0,
			"and says the way back, ending where you were")
	raid.queue_free()
	await t.frames(2)

	# Static Bloom: says whose rigs it shut off.
	raid = await _range(t, ["artifact_bloom"])
	p = raid.player
	var near: Actor = null
	for bot: Variant in raid.bots:
		if is_instance_valid(bot) and not (bot as Actor).is_dead:
			near = bot
			break
	var reached := []
	p.artifact.bloomed.connect(func(bodies: Array) -> void: reached.append(bodies))
	if near != null:
		near.flight.enabled = true
		near.global_position = p.global_position + Vector3(4, 0, 0)
	await t.frames(3)
	await _press(t, p)
	await t.frames(ceili(p.artifact.windup * 60.0) + 2)
	t.check(reached.size() == 1 and not p.flight.working(), "the bloom goes off once, after the raise, your rig too")
	if near != null and not reached.is_empty():
		t.check(near in (reached[0] as Array), "and says each body whose rig it shut off")
	raid.queue_free()
	await t.frames(2)
