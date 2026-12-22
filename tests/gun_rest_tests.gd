extends RefCounted
## One resting place for a gun held ready. The hold is moved by two running
## corrections (`WeaponArm._reach_pull`, the off arm's reach, and
## `_head_clear`, the stock off the head); whatever a slow frame, a sprint or
## a look over left in them, the gun must come to rest in the same spot.
## Each start below is put in by hand, so nothing here hangs on how fast
## the machine draws.

const GUNS := ["rifle_carbine", "pistol_service", "dmr_longshot", "shotgun_breacher"]
## What is left in the corrections: [the pull, the head clearance], metres in
## the actor's frame, and how long each frame takes on the way to rest, s.
const STARTS := [
	[Vector3.ZERO, Vector3.ZERO, 1.0 / 60.0],
	[Vector3.ZERO, Vector3.ZERO, 0.07],
	[Vector3(-0.15, 0.04, 0.15), Vector3.ZERO, 1.0 / 60.0],
	[Vector3(0.12, -0.05, -0.1), Vector3.ZERO, 1.0 / 60.0],
	[Vector3.ZERO, Vector3(0.06, 0.1, -0.06), 1.0 / 60.0],
	[Vector3(-0.1, 0.0, 0.1), Vector3(0.06, 0.1, -0.06), 0.07],
	[Vector3(-0.1, 0.0, 0.1), Vector3(-0.08, 0.05, -0.08), 1.0 / 60.0],
]
## Time to come to rest, s.
const SETTLE := 2.5
## How far apart the resting places may be, m (a breath moves it up to a centimetre).
const APART := 0.015


static func run(t: Node) -> void:
	print("A gun held ready has one resting place")
	Look.enabled = true
	for id: String in GUNS:
		await _check_gun(t, id)
	Look.enabled = false


static func _check_gun(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	p.set_physics_process(false)
	await t.frames(60)
	var gun := p.get_active_weapon() as Gun
	var skin = p.get_node_or_null("Skin")
	var arm = skin.arm if skin != null else null
	t.check(gun != null and gun.item_id == id and arm != null, "%s: held by a posed arm" % id)
	if gun != null and arm != null:
		var rests: Array[Vector3] = []
		for start: Array in STARTS:
			arm._reach_pull = start[0]
			arm._head_clear = start[1]
			# The body is posed by the drawn frame: the time is passed to it
			# in even steps, so a slow machine settles as a quick one does.
			skin.set_process(false)
			for i in ceili(SETTLE / float(start[2])):
				skin._process(start[2])
				await t.get_tree().process_frame
			var at := Vector3.ZERO
			for i in 60:
				skin._process(1.0 / 60.0)
				await t.get_tree().process_frame
				var now: Vector3 = p.global_basis.inverse() * (gun.visual.global_position - p.global_position)
				at += now / 60.0
			rests.append(at)
			skin.set_process(true)
		var apart := 0.0
		for a in rests:
			for b in rests:
				apart = maxf(apart, a.distance_to(b))
		t.check(apart < APART, "%s: comes to rest in one place wherever its corrections started (%.3f m apart at most)" % [id, apart])
	raid.queue_free()
	await t.frames(2)
