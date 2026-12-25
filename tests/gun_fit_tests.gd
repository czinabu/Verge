extends RefCounted
## A long gun held clear of the arm that holds it, and aimed facing the
## target (Caleb circled both: the stock ran through the gun arm crouched,
## and in the sights the chest stood side-on with the head tipped over onto
## the stock). Each gun is held on the Test Range by the actor's own
## commands and read on the posed bones against the gun's real mesh
## (`tests/visual/gun_fit.gd`, `--gun-fit-only` shows the same holds):
##  - carried standing, jogging, crouched and crouch-walking, the gun arm
##    never goes more than `GRAZE` into the gun;
##  - in the sights, standing and crouched, the chest is turned no further
##    than `CHEST_TURN` off the aim, and the head tipped no further than `HEAD_TIP`;
##  - in all of them the off shoulder comes no further forward than
##    `OFF_SHOULDER` (Caleb: it stood out in front of the chest, reaching
##    for the fore end; stretched out once, it never came back).

const Fit := preload("res://tests/visual/gun_fit.gd")
const GUNS := ["rifle_carbine", "shotgun_breacher", "dmr_longshot", "launcher_flak"]
const CARRIED := ["stand", "jog", "crouch", "crouch_walk"]
const AIMED := ["aim", "crouch_aim"]
## How far (cm) the arm may sink into the gun: a sleeve brushing the stock (a
## crouched walk swings it a few millimetres either way). An arm the gun runs
## through reads its whole radius (3.6 or more).
const GRAZE := 2.5
## Degrees. (The hips stand turned 27 for the gun stance already.)
const CHEST_TURN := 45.0
const HEAD_TIP := 21.0
const OFF_SHOULDER := 26.0


static func run(t: Node) -> void:
	print("Long guns held clear of the arm, and aimed facing the target")
	Look.enabled = true
	for id: String in GUNS:
		await _check_gun(t, id)
	Look.enabled = false


static func _check_gun(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(60)
	var gun := p.get_active_weapon() as Gun
	var arm = p.get_node("Skin").arm
	# Turned to open ground, so a jog is a jog.
	p.cmd.yaw = p.rotation.y + PI
	var said := [{}]
	var read := func() -> void: said[0] = Fit.measure(p, arm, gun)
	for hold: String in CARRIED + AIMED:
		var how: Array = Fit.HOLDS[hold]
		for tick in 80:
			p.cmd.move = Vector2(how[1], -float(how[0]))
			p.cmd.crouch = how[2]
			p.cmd.secondary = how[3]
			if tick == 79:
				arm.skeleton.skeleton_updated.connect(read, CONNECT_ONE_SHOT)
			await t.get_tree().physics_frame
			await t.get_tree().process_frame
		var got: Dictionary = said[0]
		t.check(got["shoulder.L"] < OFF_SHOULDER, "%s, %s: the off shoulder stays back (%.0f deg forward)" % [id, hold, got["shoulder.L"]])
		if hold in CARRIED:
			var worst := minf(got["UpperArm.R"], got["LowerArm.R"])
			t.check(worst > -GRAZE, "%s, %s: the gun stays out of the arm that holds it (%.1f cm clear)" % [id, hold, worst])
		else:
			t.check(absf(got["chest"].x) < CHEST_TURN and absf(got["head"].z) < HEAD_TIP,
					"%s, %s: the body faces the aim, the head up (chest %.0f deg round, head %.0f over)" % [id, hold, got["chest"].x, got["head"].z])
	raid.queue_free()
	await t.frames(2)
