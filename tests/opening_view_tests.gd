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
	holder.queue_free()
	await t.frames(2)

	# The start screen's flare stays up over the change of scene and clears
	# once the view stands.
	var curtain := CanvasLayer.new()
	curtain.name = StartScript.OPENING_CURTAIN
	var flare := ColorRect.new()
	curtain.add_child(flare)
	t.get_tree().root.add_child(curtain)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	t.check(main._opening == curtain and flare.modulate.a == 1.0, "the game opens under the start screen's flare")
	await t.frames(main.opening_frames)
	t.check(is_instance_valid(curtain) and flare.modulate.a > 0.5, "held while the first frames are drawn")
	var waited := 0
	while is_instance_valid(curtain) and waited < 240:
		await t.frames(1)
		waited += 1
	t.check(not is_instance_valid(curtain) and main.controller != null and main.controller.camera.current,
			"then it clears onto the base and is gone")
	main.queue_free()
	await t.frames(2)
