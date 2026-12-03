extends RefCounted
## The firing effects (`ShotFx`, docs/systems/guns-and-feel.md "Firing
## effects"): every gun names an effect family, each family's Blender
## pieces load, a shot makes its flash, tracer, smoke and casing without a
## node a shot, the tracer flies from the muzzle to where the round
## stopped, far shots skip what nobody could see, layers keep to their caps
## and a headless server makes nothing at all.


static func run(t: Node) -> void:
	print("Firing effects")
	_check_families(t)
	_check_models(t)
	var was := ShotFx.enabled
	ShotFx.enabled = false
	var stage := Node3D.new()
	t.add_child(stage)
	t.check(ShotFx.of(stage) == null, "headless, a world gets no effects host")
	ShotFx.muzzle(stage, "rifle", Vector3.ZERO, Vector3.FORWARD, Color.WHITE, Vector3.ZERO, 0.0)
	t.check(stage.get_child_count() == 0, "and a shot leaves nothing behind")
	ShotFx.enabled = true
	await _check_shots(t, stage)
	await _check_ranges(t, stage)
	stage.queue_free()
	await _check_gun(t)
	ShotFx.enabled = was


static func _check_families(t: Node) -> void:
	var unknown: Array[String] = []
	for id: String in ItemDB.all_ids():
		if not ItemDB.has_tag(id, "firearm") and not ItemDB.has_tag(id, "mounted"):
			continue
		var fx := str(ItemDB.item_stats(id).get("fx", "rifle"))
		if not ShotFx.FAMILIES.has(fx):
			unknown.append("%s (%s)" % [id, fx])
	t.check(unknown.is_empty(), "every gun names a known effect family %s" % str(unknown))
	var gun := Gun.new()
	Loadout._setup_weapon(gun, "power_rail_lance", ItemDB.item_stats("power_rail_lance"))
	t.check(gun.fx == "rail", "a gun takes its family from its item (%s)" % gun.fx)
	gun.free()
	for name: String in ShotFx.FAMILIES:
		var fam: Dictionary = ShotFx.FAMILIES[name]
		for key: String in ["flash", "flash_len", "flash_width", "flash_life", "glow", "light", "smoke",
				"smoke_size", "casing", "tracer_width", "tracer_len", "tracer_speed", "core", "impact"]:
			if not fam.has(key):
				t.check(false, "family %s sets %s" % [name, key])


static func _check_models(t: Node) -> void:
	var missing: Array[String] = []
	for piece: String in ShotFx.FLASH_MODELS.values() + ShotFx.CASING_MODELS.values() + ShotFx.ROUND_MODELS.values():
		if ShotFx.model(piece) == null:
			missing.append(piece)
	t.check(missing.is_empty(), "every Blender effect piece loads %s" % str(missing))
	var rocket := ShotFx.model("round_rocket")
	if rocket != null:
		var box := rocket.get_aabb()
		t.check(box.size.z > 0.45 and box.size.z > box.size.x * 2.5, "the rocket lies along -Z, nose first (%.2f m long)" % box.size.z)
	var casing := ShotFx.model("casing_rifle")
	if casing != null:
		t.check(absf(casing.get_aabb().size.z - 0.045) < 0.005, "a rifle case is 45 mm long (%.3f m)" % casing.get_aabb().size.z)


static func _check_shots(t: Node, stage: Node3D) -> void:
	var host := ShotFx.of(stage)
	t.check(host != null, "with effects on, a world gets one effects host")
	if host == null:
		return
	t.check(ShotFx.of(stage) == host, "and only one")
	await t.frames(1)
	var from := Vector3(0, 1.4, 0)
	var to := Vector3(0, 1.4, -60)
	ShotFx.muzzle(stage, "rifle", from, Vector3.FORWARD, Color.WHITE, from + Vector3(0.05, 0.05, 0.2), 0.0, true)
	ShotFx.tracer(stage, "rifle", from, to, Color.WHITE)
	var streaks: ShotFx.Layer = host._layers["streak"]
	var smoke: ShotFx.Layer = host._layers["smoke"]
	var flash: ShotFx.Layer = host._layers.get("flash_star")
	var cases: Variant = host._layers.get("body_casing_rifle")
	t.check(flash != null and flash.count == 1, "a rifle shot makes a flash")
	t.check(smoke.count >= 1, "and smoke at the muzzle")
	t.check(cases != null and (cases as ShotFx.Layer).count == 1, "and throws out a case")
	t.check(streaks.count == 1 and streaks.mode[0] == 1, "and a tracer on its way")
	var children := host.get_child_count()
	for i in 200:
		ShotFx.muzzle(stage, "rifle", from, Vector3.FORWARD, Color.WHITE, from, 0.0)
		ShotFx.tracer(stage, "rifle", from, to, Color.WHITE)
		ShotFx.impact(stage, "rifle", to, Vector3.BACK, false, Color.WHITE)
	t.check(host.get_child_count() == children, "200 shots make no nodes (%d, then %d)" % [children, host.get_child_count()])
	t.check(streaks.count <= streaks.cap and smoke.count <= smoke.cap and flash.count <= flash.cap,
			"every layer keeps to its cap")
	# Let it all burn out, then follow one tracer.
	await t.frames(150)
	t.check(host.live == 0, "two seconds on, every effect has gone (%d left)" % host.live)
	ShotFx.tracer(stage, "rifle", from, to, Color.WHITE)
	var speed := float(ShotFx.FAMILIES["rifle"]["tracer_speed"])
	streaks.write()
	streaks.step(0.07)
	streaks.write()
	var k := ShotFx.Layer.STRIDE * 0
	var middle := Vector3(streaks.buffer[k + 3], streaks.buffer[k + 7], streaks.buffer[k + 11])
	var head_d := minf(0.07 * speed, 60.0)
	t.check(middle.z < -5.0 and middle.z > -60.0, "70 ms on, the tracer is out along its way (%.1f m)" % -middle.z)
	t.check(absf(-middle.z - (head_d - 3.5)) < 1.0, "its middle trails its head by half its length (%.1f m)" % -middle.z)
	streaks.step(0.5)
	streaks.write()
	t.check(streaks.count == 0, "and gone once it has arrived")
	# A beam hangs for its life, then fades.
	ShotFx.tracer(stage, "rail", from, to, Color.CYAN, 1.4)
	t.check(streaks.count == 2 and streaks.mode[0] == 2, "a rail beam is a core and a sheath, drawn at once")
	t.check((host._layers["glow"] as ShotFx.Layer).count > 20, "with motes winding round it")
	streaks.write()
	streaks.step(1.0)
	t.check(streaks.count == 1, "the sheath fades before the core")
	await t.frames(120)


static func _check_ranges(t: Node, stage: Node3D) -> void:
	var host := ShotFx.of(stage)
	if host == null:
		return
	host.set_process(false)
	host._has_cam = true
	host._cam = Vector3.ZERO
	var smoke: ShotFx.Layer = host._layers["smoke"]
	var glows: ShotFx.Layer = host._layers["glow"]
	var before_smoke := smoke.count
	var before_glow := glows.count
	var far := Vector3(0, 1, -200)
	ShotFx.muzzle(stage, "shotgun", far, Vector3.FORWARD, Color.WHITE, far, 0.0)
	t.check(smoke.count == before_smoke, "a shot 200 m off leaves no smoke")
	t.check(host._layers.get("body_casing_shell") == null or (host._layers["body_casing_shell"] as ShotFx.Layer).count == 0,
			"and throws no case anyone could see")
	t.check(glows.count == before_glow + 1, "but its flash still glows, so a far fight still shows")
	ShotFx.impact(stage, "rifle", far, Vector3.BACK, false, Color.WHITE)
	t.check(smoke.count == before_smoke and glows.count == before_glow + 1, "and a round landing that far makes nothing")
	ShotFx.muzzle(stage, "rifle", Vector3(0, 1, -2), Vector3.FORWARD, Color.WHITE, Vector3(0, 1, -2), 0.0, false, true)
	var flash: ShotFx.Layer = host._layers["flash_star"]
	var lit := host._lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()
	t.check(flash.count == 0 or flash.age[flash.count - 1] > 0.0, "a suppressed shot shows no flash")
	var lights_before := lit
	ShotFx.muzzle(stage, "rifle", Vector3(0, 1, -2), Vector3.FORWARD, Color.WHITE, Vector3(0, 1, -2), 0.0, true)
	lit = host._lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()
	t.check(lit >= 1 and lit <= ShotFx.LIGHTS, "an own shot near the camera lights its flash (%d of %d lights)" % [lit, ShotFx.LIGHTS])
	for i in 30:
		ShotFx.muzzle(stage, "rifle", Vector3(i, 1, -5), Vector3.FORWARD, Color.WHITE, Vector3.ZERO, 0.0, true)
	lit = host._lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()
	t.check(lit <= ShotFx.LIGHTS and lights_before <= ShotFx.LIGHTS, "never more than %d flash lights" % ShotFx.LIGHTS)
	host.set_process(true)


## A real gun on the Test Range: its shot runs the effects from its muzzle.
static func _check_gun(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	await t.frames(5)
	var p := raid.player
	if p.get_active_weapon() == null:
		p._draw_weapon(p.weapon_for_key(1))
	await t.frames(30)
	var gun := p.get_active_weapon() as Gun
	t.check(gun != null and gun.fx == "rifle", "the carbine fires as a rifle")
	if gun == null:
		raid.queue_free()
		await t.frames(2)
		return
	gun._fire()
	var host := raid.get_node_or_null("ShotFx") as ShotFx
	t.check(host != null, "a shot in a world makes its effects host there")
	if host != null:
		var streak: ShotFx.Layer = host._layers["streak"]
		var aim := p.get_aim_dir()
		var muzzle := gun.muzzle_point(p.get_eye_position() + aim * 0.8 - Vector3(0, 0.15, 0))
		var tracer := -1
		for i in streak.count:
			if streak.mode[i] == 1:
				tracer = i
		t.check(tracer >= 0 and streak.pos[tracer].distance_to(muzzle) < 0.05, "starting at the gun's muzzle")
		var eject := gun.ejection_point(muzzle, aim)
		t.check(eject.distance_to(p.get_eye_position()) < 1.2, "the case leaves the gun, near the shooter")
	Loadout.set_power(p, "power_helion")
	await t.frames(30)
	var launcher := p.get_active_weapon() as Gun
	if launcher != null and launcher.projectile != "":
		launcher._fire()
		await t.frames(2)
		var rounds := raid.find_children("*", "Node3D", true, false).filter(
				func(n: Node) -> bool: return n.get_script() != null and n.has_method("_face_along"))
		t.check(not rounds.is_empty(), "the Helion's round is in flight")
		if not rounds.is_empty():
			var body: Variant = (rounds[0] as Node).get("_body")
			t.check(body is MeshInstance3D, "drawn as the Blender rocket")
	raid.queue_free()
	await t.frames(3)
