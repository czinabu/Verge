extends RefCounted
## What being shot does to armor (`PlateWear`): a round on a plate is told
## from one on cloth, hits leave marks where they landed, a break is seen
## once by whoever watches, and whole armor is drawn as it always was.

const GearShapes := preload("res://core/visual/gear_shapes.gd")


static func run(t: Node) -> void:
	print("Plate wear: struck kinds, marks, the break")
	_check_voices(t)
	_check_stutter(t)
	await _check_body(t)


static func _check_voices(t: Node) -> void:
	t.check(Sfx.impact_voice(null, true, Vector3.ZERO, "plate") == "impact_plate", "a round on a plate clacks")
	t.check(Sfx.impact_voice(null, true, Vector3.ZERO, "cloth") == "impact_pad", "a round soaked by padding is dull")
	t.check(Sfx.impact_voice(null, true, Vector3.ZERO, "flesh") == "impact_flesh", "a round in a body stays a thud")
	for voice: String in ["impact_plate", "impact_pad", "plate_break", "armor_lost"]:
		t.check(voice in Sfx.WORLD_VOICES and ResourceLoader.exists("res://assets/sounds/world/%s_1.ogg" % voice),
				voice + " has its takes")


static func _check_stutter(t: Node) -> void:
	var visor := VisorHud.new()
	t.check(visor.steady() == 1.0, "a visor is steady")
	visor._on_armor_broke()
	var dips := 0
	var low := false
	while visor.stutter > 0.0:
		var dark := visor.steady() < 0.5
		if dark and not low:
			dips += 1
		low = dark
		visor.stutter -= 0.01
	t.check(dips == 2 and visor.steady() == 1.0, "armor breaking makes it dip twice and come back")
	visor.free()


static func _check_body(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	await t.frames(3)
	var p := raid.player
	Loadout.wear_frame(p, "frame_bulwark")
	var skin: Node = p.get_node_or_null("Skin")
	t.check(skin != null, "the body is dressed")
	if skin == null:
		Look.enabled = was
		return
	# Its trunk is laid on the body by a worker.
	for k in 400:
		skin._process(1.0 / 60.0)
		await t.frames(1)
		if skin._lay_jobs.is_empty() and not skin._frame_laid.is_empty():
			break
	var wear: RefCounted = skin.plate_wear
	var broke := [0]
	p.armor_broke.connect(func() -> void: broke[0] += 1)
	p.health.set_armor(100.0)
	skin._process(1.0 / 60.0)
	var plain := func() -> bool:
		return wear._drawn().all(func(m: MeshInstance3D) -> bool:
			return range(m.mesh.get_surface_count()).all(func(s: int) -> bool: return m.get_active_material(s) != GearShapes.hit_surface()))
	t.check(plain.call(), "whole armor is drawn in the surface all worn gear shares")

	# A round into the chest plate, and one past it.
	var ahead := -p.global_basis.z
	var chest := p.global_position + Vector3.UP * p.eye_height * 0.78
	t.check(ShotFx.struck_on(p, "flesh", chest, -ahead) == "flesh", "a bare hit is left as it is")
	t.check(wear.struck(chest + ahead * 0.15, -ahead) == "plate", "a round at the chest meets its plate")
	t.check(wear.struck(chest + Vector3.UP * 3.0, -ahead) == "", "one over the head meets nothing")

	var hit := func(amount: float) -> void:
		var info := DamageInfo.make(amount, null, "bullet", chest + ahead * 0.15)
		p.health.apply_damage(info)
	wear.struck(chest + ahead * 0.15, -ahead)
	hit.call(30.0)
	skin._process(1.0 / 60.0)
	t.check(wear._marks.size() == 1 and not plain.call(), "a hit leaves a mark on the armor")
	if wear._marks.size() == 1:
		var at: Vector3 = (wear._marks[0][0] as Node3D).global_transform * (wear._marks[0][1] as Vector3)
		t.check(at.distance_to(chest) < 0.4 and absf(at.y - chest.y) < 0.05, "where the round landed")
	for k in 6:
		hit.call(5.0)
		skin._process(1.0 / 60.0)
	t.check(wear._marks.size() <= wear.MARKS, "never more marks than are drawn")
	t.check(broke[0] == 0, "armor that holds has not broken")
	p.health.armor = 1.0
	hit.call(5.0)
	skin._process(1.0 / 60.0)
	skin._process(1.0 / 60.0)
	t.check(p.health.armor <= 0.0 and broke[0] == 1, "armor gone breaks once")
	t.check(wear._hurt_drawn == 1.0, "and is drawn ruined")

	# Whole again, then taken off: neither is a break.
	p.health.set_armor(100.0)
	skin._process(1.0 / 60.0)
	t.check(plain.call() and wear._marks.is_empty(), "whole again it is as it was built")
	Loadout.wear_frame(p, "")
	p.health.armor = 0.0
	skin._process(1.0 / 60.0)
	t.check(broke[0] == 1, "taking a frame off breaks nothing")
	raid.queue_free()
	await t.frames(2)
	Look.enabled = was
