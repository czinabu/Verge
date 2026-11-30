extends RefCounted
## The `opening_view` checks: the first frame after pressing Start. The start
## screen changes scene after this frame's process step, so the game's camera
## must stand where it belongs from the moment it is made, and the start
## screen's flare covers the change until it does (Caleb's "broken first
## frame": a frame drawn from the base's floor, through the plan table).

const StartScript := preload("res://core/start.gd")


static func run(t: Node) -> void:
	print("Opening view")
	# A camera made in the middle of a frame stands at the eyes at once, with
	# the head left out of it, before any process step has run.
	var holder := Node3D.new()
	t.add_child(holder)
	var actor := Actor.new()
	actor.position = Vector3(3.0, 0.1, 6.0)
	holder.add_child(actor)
	await t.frames(2)
	var controller := PlayerController.new()
	controller.setup(actor)
	holder.add_child(controller)
	var cam := controller.camera
	t.check(cam.global_position.distance_to(actor.get_eye_position()) < 0.4,
			"a new player camera stands at the eyes the moment it is made (%s, eyes %s)" % [cam.global_position, actor.get_eye_position()])
	t.check(cam.cull_mask & (1 << (PlayerController.MirrorScript.HEAD_LAYER - 1)) == 0,
			"and leaves the head out from the first frame")
	# The settings arrive just after it is made; the first frames take them
	# as they are. (The mouse capture's warp, ignored over the same frames,
	# needs a real window to capture the mouse.)
	controller.base_fov = cam.fov + 20.0
	await t.frames(1)
	t.check(is_equal_approx(cam.fov, controller.wanted_base_fov()),
			"the first frame takes the field of view as set, not easing into it (%.1f, wanted %.1f)" % [cam.fov, controller.wanted_base_fov()])
	await t.frames(4)
	controller.base_fov = cam.fov - 20.0
	await t.frames(1)
	t.check(not is_equal_approx(cam.fov, controller.wanted_base_fov()) and controller._settle_frames == 0,
			"once settled a change of view eases in as before")
	holder.queue_free()
	await t.frames(2)

	# The start screen's flare stays up over the change of scene (the frame
	# with no scene at all) and goes as soon as the view stands.
	var curtain := CanvasLayer.new()
	curtain.name = StartScript.OPENING_CURTAIN
	var flare := ColorRect.new()
	curtain.add_child(flare)
	t.get_tree().root.add_child(curtain)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	t.check(main._opening == curtain and is_instance_valid(curtain), "the game opens under the start screen's flare")
	await t.frames(1)
	t.check(not is_instance_valid(curtain) and main.controller != null and main.controller.camera.current,
			"which goes at the first step with the view placed, with no held or faded frames")
	main.queue_free()
	await t.frames(2)
