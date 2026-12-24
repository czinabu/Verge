extends RefCounted
## The wrists of the hands on a gun stay in a person's range
## (`WristEase`): each gun held through the moves that used to bend one
## past it, with the easing off and then on. Eased, a wrist is in range but
## for a moment here and there; the hand's fist stays where it held the
## gun, the gun points the same way, and aiming down sights the gun arm's
## elbow is no higher than the reach has it (it came up into the view).
## Crouched, both elbows hang below their shoulders (they winged out level
## with them, reaching for spots set for a body stood up).

## [label, velocity in walk speeds (x right, z back), aim, crouch, slide]
const MOVES := [
	["slide", Vector3(0, 0, -1.8), false, false, true],
	["crouch", Vector3.ZERO, false, true, false],
	["crouch walk", Vector3(0, 0, -0.5), false, true, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false],
	["sprint", Vector3(0, 0, -1.6), false, false, false],
	["strafe in the sights", Vector3(-0.5, 0, 0), true, false, false],
]
## Bent past its range with the easing off, by this many degrees (typical,
## the median over the move): what the easing is for.
const BENT := {
	"rifle_carbine, strafe in the sights": "Wrist.R",
	"pistol_service, strafe in the sights": "Wrist.R",
}
const SETTLE := 45
## Three whole strides of the sprint (28 ticks each).
const FRAMES := 84


static func run(t: Node) -> void:
	print("Wrists on a gun")
	Look.enabled = true
	for id: String in ["rifle_carbine", "pistol_service"]:
		await _check(t, id)
	Look.enabled = false


static func _check(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(60)
	p.set_physics_process(false)
	var skin = p.get_node("Skin")
	var limits: JointLimits = skin.joint_limits
	var skeleton := limits.get_skeleton()
	var gun := p.get_active_weapon() as Gun
	var seen := {}
	var read := func() -> void:
		var arm = skin.arm
		var hand := skeleton.global_transform * skeleton.get_bone_global_pose(arm._off_wrist)
		seen["fist"] = gun.visual.global_transform.affine_inverse() * (hand * (arm._off_hold_point as Vector3))
		seen["held"] = arm.off_hand_on_gun()
		seen["aim"] = p.global_basis.inverse() * -gun.visual.global_basis.z.normalized()
		var up: Array = []
		for bones: Array in [[arm._upper, arm._forearm], [arm._off_upper, arm._off_forearm]]:
			var from := skeleton.global_transform * skeleton.get_bone_global_pose(bones[0]).origin
			var to := skeleton.global_transform * skeleton.get_bone_global_pose(bones[1]).origin
			up.append((from.y - to.y) / from.distance_to(to))
		seen["hang"] = minf(up[0], up[1])
		seen["elbow"] = (skeleton.global_transform * skeleton.get_bone_global_pose(arm._forearm)).origin.y
	skeleton.skeleton_updated.connect(read)
	limits.watch = true
	for move: Array in MOVES:
		var key := "%s, %s" % [id, move[0]]
		var off := await _hold(t, p, gun, skin, limits, move, false, seen)
		var on := await _hold(t, p, gun, skin, limits, move, true, seen)
		if BENT.has(key):
			t.check(float(off[BENT[key]]) > 8.0, "%s: without the easing the reach bends a wrist too far (%s, %.1f deg)"
					% [key, BENT[key], off[BENT[key]]])
		for wrist: String in ["Wrist.L", "Wrist.R"]:
			t.check(float(on[wrist]) < 4.0, "%s: %s stays in a person's range (%.1f deg past it, %.1f without the easing)"
					% [key, wrist, on[wrist], off[wrist]])
		# A sprinting sidearm's off hand swings free of the gun: there is no
		# hold to keep, and where it is on average depends on the stride.
		if on["held"]:
			var slid := (on["fist"] as Vector3).distance_to(off["fist"])
			t.check(slid < 0.03, "%s: the off hand holds the gun in the same place (%.1f cm off)" % [key, slid * 100.0])
		var turned := rad_to_deg((on["aim"] as Vector3).angle_to(off["aim"]))
		t.check(turned < 2.0, "%s: the gun points the same way (%.1f deg off)" % [key, turned])
		if move[3]:
			t.check(float(on["hang"]) > 0.4, "%s: both elbows hang below the shoulders (at least %.0f deg down)"
					% [key, rad_to_deg(asin(clampf(on["hang"], -1.0, 1.0)))])
		if move[2]:
			var up: float = on["elbow"] - off["elbow"]
			t.check(up < 0.02, "%s: the gun arm's elbow does not come up into the view (%.1f cm)" % [key, up * 100.0])
	limits.watch = false
	skeleton.skeleton_updated.disconnect(read)
	raid.queue_free()
	await t.frames(2)


## Holds a move and answers how far each wrist typically is past its range,
## and the fist, the gun's way and the gun arm's elbow averaged over it.
static func _hold(t: Node, p: Actor, gun: Gun, skin: Node, limits: JointLimits, move: Array, eased: bool, seen: Dictionary) -> Dictionary:
	skin.arm.wrist_ease.enabled = eased
	var past := {"Wrist.L": [], "Wrist.R": []}
	var fist := Vector3.ZERO
	var aim := Vector3.ZERO
	var elbow := 0.0
	var hang := 0.0
	for f in SETTLE + FRAMES:
		p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
		p.cmd.secondary = move[2]
		gun._aiming = move[2]
		p.cmd.crouch = move[3]
		p.crouched = move[3]
		p.crouch = 1.0 if move[3] else 0.0
		p.slide_left = 0.5 if move[4] else 0.0
		p.slide_low = 1.0 if move[4] else 0.0
		limits.reset_watch()
		await t.get_tree().process_frame
		if f < SETTLE:
			continue
		for wrist: String in past:
			var worst: Array = limits.worst.get(wrist, [0.0, ""])
			(past[wrist] as Array).append(float(worst[0]) if worst[1] != "stretch" else 0.0)
		fist += seen["fist"] / FRAMES
		aim += seen["aim"]
		elbow += float(seen["elbow"]) / FRAMES
		hang += float(seen["hang"]) / FRAMES
	var out := {"fist": fist, "aim": aim.normalized(), "elbow": elbow, "hang": hang, "held": seen["held"]}
	for wrist: String in past:
		(past[wrist] as Array).sort()
		out[wrist] = past[wrist][FRAMES / 2]
	return out
