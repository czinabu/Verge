extends RefCounted
## A gun leans with the way the body moves (`ActionPose.lean`, Caleb's
## stance pass), the same body in both views: strafing it cants toward the
## way you go and trails to the far side, backpedalling it comes in toward
## the chest, less in the sights than at the hip, and held up it still
## points where it shoots. Measured on the drawn gun inside the skeleton's
## update.

## [name, local velocity in walk speeds (x right, z back), shooting, aiming]
const MOVES := [
	["hip still", Vector3.ZERO, true, false],
	["hip strafe right", Vector3(1, 0, 0), true, false],
	["hip strafe left", Vector3(-1, 0, 0), true, false],
	["sights still", Vector3.ZERO, false, true],
	["sights strafe right", Vector3(0.5, 0, 0), false, true],
	["carry jog", Vector3(0, 0, -1), false, false],
	["carry strafe right", Vector3(1, 0, 0), false, false],
]


static func run(t: Node) -> void:
	print("Guns lean with the way the body moves")
	_check_lean_numbers(t)
	Look.enabled = true
	await _check_drawn(t, "rifle_carbine")
	Look.enabled = false


## The pose's own numbers, with no body: the lean follows velocity in the
## actor's frame, eased, and turns it into a cant, a trail and a pull in.
static func _check_lean_numbers(t: Node) -> void:
	var actor := Actor.new()
	actor.cmd = ActorCommand.new()
	var pose := ActionPose.new()
	pose.actor = actor
	pose.lean = Vector3(1, 0, 0)
	t.check(pose.lean_turn().z < -0.05 and pose.lean_offset().x < -0.01,
			"strafing right, the gun cants its top to the right and trails left (roll %.3f, x %.3f)" % [pose.lean_turn().z, pose.lean_offset().x])
	pose.lean = Vector3(-1, 0, 0)
	t.check(pose.lean_turn().z > 0.05 and pose.lean_offset().x > 0.01, "strafing left, the other way")
	pose.lean = Vector3(0, 0, 1)
	t.check(pose.lean_offset().z > 0.01 and pose.lean_offset().y > 0.0,
			"backpedalling, the gun comes up and in toward the chest (%s)" % pose.lean_offset())
	pose.lean = Vector3(0, 0, -1)
	t.check(pose.lean_offset().y < 0.0 and absf(pose.lean_turn().z) < 0.001, "going ahead, it rides a touch low, uncanted")
	pose.lean = Vector3(1, 0, 0)
	var hip := absf(pose.lean_cant(pose.hip_lean_share).get_euler().z)
	var ads := absf(pose.lean_cant(pose.ads_lean_share).get_euler().z)
	t.check(ads > 0.0 and ads < hip * 0.6, "in the sights the cant is a fraction of the hip's (%.3f against %.3f)" % [ads, hip])
	pose.free()
	actor.free()


static func _check_drawn(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, [id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await t.frames(5)
	var p := raid.player
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			p._draw_weapon(i)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await t.frames(60)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.pitch = -0.1
	p.cmd.pitch = controller.pitch
	p.cmd.yaw = controller.yaw
	var gun := p.get_active_weapon() as Gun
	var skel: Skeleton3D = p.get_node("Skin").arm.skeleton
	var roll := {}
	for move: Array in MOVES:
		var name: String = move[0]
		var hold := func() -> void:
			p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
			p.cmd.primary = move[2]
			p.cmd.secondary = move[3]
			gun._aiming = move[3]
			gun.ammo_in_mag = maxi(gun.ammo_in_mag, 5)
		var waited := 0.0
		while waited < 1.5:
			hold.call()
			await t.get_tree().process_frame
			waited += t.get_process_delta_time()
		var seen := {}
		var catch := func() -> void:
			var basis := p.global_basis.orthonormalized().inverse() * gun.visual.global_basis.orthonormalized()
			seen["up_x"] = seen.get("up_x", 0.0) + basis.y.x
			seen["ahead"] = -gun.visual.global_basis.z.normalized()
			seen["n"] = seen.get("n", 0) + 1
		skel.skeleton_updated.connect(catch)
		# Over a whole stride, so the bob averages out.
		waited = 0.0
		while waited < 0.6:
			hold.call()
			await t.get_tree().process_frame
			waited += t.get_process_delta_time()
		skel.skeleton_updated.disconnect(catch)
		if not seen.has("n"):
			t.check(false, "%s, %s: posed" % [id, name])
			continue
		roll[name] = float(seen["up_x"]) / int(seen["n"])
		if move[2] or move[3]:
			var aim := p.global_basis * Basis(Vector3.RIGHT, p.cmd.pitch) * Vector3.FORWARD
			var off_aim := rad_to_deg((seen["ahead"] as Vector3).angle_to(aim))
			t.check(off_aim < 8.0, "%s, %s: the gun still points where it shoots (%.1f deg off)" % [id, name, off_aim])
	var hip_right: float = roll["hip strafe right"] - roll["hip still"]
	var hip_left: float = roll["hip strafe left"] - roll["hip still"]
	t.check(hip_right > 0.03 and hip_left < -0.03,
			"%s at the hip: strafing cants the gun toward the way you go (%.3f right, %.3f left)" % [id, hip_right, hip_left])
	var sights: float = roll["sights strafe right"] - roll["sights still"]
	t.check(sights > 0.0 and sights < hip_right,
			"%s in the sights: a strafe cants it less than at the hip (%.3f against %.3f)" % [id, sights, hip_right])
	var carry: float = roll["carry strafe right"]
	t.check(carry > roll["carry jog"] + 0.03, "%s carried: a strafe cants it the way you go (%.3f against %.3f)" % [id, carry, roll["carry jog"]])
	controller.queue_free()
	raid.queue_free()
	await t.frames(3)
