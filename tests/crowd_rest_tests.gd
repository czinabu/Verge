extends RefCounted
## Other people standing about in a safe zone cost a client less: stepped
## every few ticks however near (`WorldDef.thin_step`, `Actor.at_rest`) and
## posed every few frames (`ActorSkin.rest_pose_step`), back to full the
## moment they move. A heading that reads back wrapped (a yaw of 4.9 as
## -1.4) is not written again every tick, which dirtied the whole body.

const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	_check_schedules(t)
	_check_pose_pacing(t)
	await _check_rest(t)


static func _check_schedules(t: Node) -> void:
	var world := WorldDef.new()
	t.check(world.thin_step(10.0, false) == 1 and world.thin_step(10.0, true) == 1,
			"a war world steps a near body every tick, standing or not")
	t.check(world.thin_step(100.0, false) == 2 and world.thin_step(200.0, true) == 4,
			"a war world thins only by distance")
	var plaza := Worlds.get_world("plaza")
	t.check(plaza != null and plaza.safe_zone, "the Concourse is a safe zone")
	if plaza == null:
		return
	t.check(plaza.thin_step(5.0, false) == 1, "someone walking close by in the Concourse steps every tick")
	t.check(plaza.thin_step(5.0, true) == 4, "someone standing close by in the Concourse steps every fourth tick")
	t.check(plaza.thin_step(30.0, false) == 2 and plaza.thin_step(60.0, false) == 4,
			"the Concourse thins other players by distance as it thins its locals")
	t.check(plaza.thin_step(200.0, false) == 6 and plaza.thin_step(200.0, true) == 6,
			"far off, standing still never steps more often than distance says")


static func _check_pose_pacing(t: Node) -> void:
	var skin: Node3D = SkinScript.new()
	t.check(skin.rest_pose_step(3.0) == 2, "someone standing close by is posed every other frame, so a breath stays smooth")
	t.check(skin.rest_pose_step(10.0) == 6, "standing a few metres off, every sixth frame")
	t.check(skin.rest_pose_step(40.0) == 24, "standing past 15 m, where a breath is under a pixel, rarely")
	skin.free()


static func _check_rest(t: Node) -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	floor_body.add_child(shape)
	t.add_child(floor_body)
	floor_body.global_position = Vector3(0.0, -0.5, 0.0)
	var actor := Actor.new()
	t.add_child(actor)
	actor.global_position = Vector3(0.0, 0.3, 0.0)
	actor.cmd.yaw = 4.9
	await t.frames(40)
	t.check(actor.at_rest(), "a body standing on a plain floor facing past half a turn is at rest")
	t.check(absf(angle_difference(actor.rotation.y, 4.9)) < 0.001, "it faces where it was told")
	# Setting the whole transform (as `ShownMotion` puts a body back each
	# tick) leaves the heading read back wrapped; the next tick must not
	# write it again, which would tell every node under the body.
	actor.global_transform = actor.global_transform
	var wrapped := actor.rotation.y
	await t.frames(3)
	t.check(wrapped < 0.0 and actor.rotation.y == wrapped,
			"a heading read back wrapped is not written again (%.3f, %.3f)" % [wrapped, actor.rotation.y])
	actor.cmd.move = Vector2(0.0, 1.0)
	t.check(not actor.at_rest(), "told to walk, it is no longer at rest")
	actor.cmd.move = Vector2.ZERO
	actor.cmd.yaw = 5.4
	t.check(not actor.at_rest(), "told to turn, it is no longer at rest")
	actor.cmd.yaw = 4.9
	await t.frames(5)
	t.check(actor.at_rest(), "facing where it was again, it is at rest")
	actor.cmd.emote = 1
	t.check(not actor.at_rest(), "an emote is not at rest, so it is posed smoothly")
	actor.cmd.emote = 0
	actor.cmd.phone = true
	t.check(not actor.at_rest(), "looking at the phone is not at rest")
	actor.cmd.phone = false
	actor.toy_in_hand = "ball"
	t.check(not actor.at_rest(), "holding a toy is not at rest")
	actor.toy_in_hand = ""
	actor.queue_free()
	floor_body.queue_free()
