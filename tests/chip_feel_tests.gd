extends RefCounted
## The `chip_feel` checks: an ability chip charges before it fires (its
## windup, the tell others read), a stagger calls the charge off, and the
## signals the chip's look follows (`ChipView`) say what happened. On the
## Test Range. The test runner finds this file by itself and calls `run(t)`.


static func _range(t: Node, chip: String) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	var kit: Array[String] = ["rifle_scrap", "blade_scrap", "plate_light", chip]
	raid.start(Worlds.get_world("range"), 71, kit)
	for bot in raid.bots:
		var brain := bot.get_node_or_null("Brain")
		if brain != null:
			brain.set_physics_process(false)
	await t.frames(20)
	var p := raid.player
	p.global_position = raid.map.call("stage") + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	await t.frames(5)
	return raid


static func _press(t: Node, p: Actor) -> void:
	p.cmd.ability_pressed = true
	await t.frames(1)
	p.cmd.ability_pressed = false


static func run(t: Node) -> void:
	print("Chip feel")
	for id: String in ["chip_blink", "chip_barrier", "chip_pulse"]:
		var windup := float(ItemDB.item_stats(id).get("windup", 0.0))
		t.check(windup > 0.05 and windup <= 0.35, "%s charges for a moment before it fires (%.2f s)" % [id, windup])
		t.check(ResourceLoader.exists(ChipView.MODEL_DIR + id + ".glb"), "%s has its model" % id)
	t.check(ResourceLoader.exists(ChipView.MODEL_DIR + "chip_port.glb")
			and ResourceLoader.exists(ChipView.MODEL_DIR + "chip_shell.glb"), "the port and the shell have models")
	t.check(ChipView.color_of("blink") != ChipView.color_of("barrier") and ChipView.color_of("barrier") != ChipView.color_of("pulse"),
			"each chip has its own colour")

	# Phase Step: the press charges, then the step fires, with where it went.
	var raid := await _range(t, "chip_blink")
	var p := raid.player
	var seen := {"charging": 0, "fired": 0, "blinked": [], "recharged": 0, "called_off": 0}
	p.ability.charging.connect(func(_e: String) -> void: seen["charging"] += 1)
	p.ability.activated.connect(func(_e: String) -> void: seen["fired"] += 1)
	p.ability.blinked.connect(func(a: Vector3, b: Vector3) -> void: seen["blinked"] = [a, b])
	p.ability.recharged.connect(func() -> void: seen["recharged"] += 1)
	p.ability.called_off.connect(func() -> void: seen["called_off"] += 1)
	var start := p.global_position
	await _press(t, p)
	t.check(p.ability.is_winding() and seen["charging"] == 1 and seen["fired"] == 0, "a press first charges the chip")
	t.check(start.distance_to(p.global_position) < 0.5, "nothing happens while it charges")
	t.check(not p.ability.is_ready(), "a second press while it charges is not taken")
	await t.frames(ceili(p.ability.windup * 60.0) + 2)
	t.check(not p.ability.is_winding() and seen["fired"] == 1, "then it fires")
	t.check(start.distance_to(p.global_position) > 2.0, "and the step carries you")
	var went: Array = seen["blinked"]
	t.check(went.size() == 2 and (went[0] as Vector3).distance_to(start) < 0.5
			and (went[1] as Vector3).distance_to(p.global_position) < 0.5, "the step says where it left and landed")
	p.ability.cooldown_left = 0.05
	await t.frames(6)
	t.check(seen["recharged"] == 1 and p.ability.is_ready(), "the chip says when it is ready again")

	# A stagger while it charges calls it off, with a short rest.
	start = p.global_position
	await _press(t, p)
	p.stagger(0.5)
	await t.frames(ceili(p.ability.windup * 60.0) + 4)
	t.check(seen["called_off"] == 1 and seen["fired"] == 1, "a stagger calls the charge off")
	t.check(start.distance_to(p.global_position) < 0.5, "a called-off step goes nowhere")
	t.check(p.ability.cooldown_left > 0.0 and p.ability.cooldown_left <= p.ability.called_off_rest,
			"a called-off chip rests only a moment")
	t.check(p.find_children("ChipView", "ChipView", true, false).is_empty(),
			"headless, nothing of the chip's look is made")
	raid.queue_free()
	await t.frames(2)

	# Kinetic Barrier: a hit it softens is told.
	raid = await _range(t, "chip_barrier")
	p = raid.player
	var shield_at := []
	p.ability.shielded.connect(func(at: Vector3) -> void: shield_at.append(at))
	await _press(t, p)
	await t.frames(ceili(p.ability.windup * 60.0) + 2)
	t.check(p.ability.is_active(), "the barrier comes up after its charge")
	var hit := DamageInfo.make(20.0, raid.bots[0] if not raid.bots.is_empty() else null, "bullet", p.global_position + Vector3(0, 1.2, 0))
	Combat.deal(p, hit)
	t.check(shield_at.size() == 1 and (shield_at[0] as Vector3).distance_to(p.global_position + Vector3(0, 1.2, 0)) < 0.01,
			"the barrier says where it took a hit")
	raid.queue_free()
	await t.frames(2)

	# Shock Pulse: says where everyone it reached stood.
	raid = await _range(t, "chip_pulse")
	p = raid.player
	var reached := []
	p.ability.pulsed.connect(func(at: PackedVector3Array) -> void: reached.append(at))
	var near: Actor = null
	for bot: Variant in raid.bots:
		if is_instance_valid(bot) and not (bot as Actor).is_dead:
			near = bot
			break
	if near != null:
		near.global_position = p.global_position + Vector3(2.5, 0, 0)
	await t.frames(3)
	await _press(t, p)
	await t.frames(ceili(p.ability.windup * 60.0) + 2)
	t.check(reached.size() == 1, "the pulse goes off once, after its charge")
	if near != null:
		var list: PackedVector3Array = reached[0] if not reached.is_empty() else PackedVector3Array()
		var found := false
		for at in list:
			found = found or at.distance_to(near.global_position) < 1.0
		t.check(found, "the pulse says where each body it reached stood")
	raid.queue_free()
	await t.frames(2)
