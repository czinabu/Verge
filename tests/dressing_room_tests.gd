extends RefCounted
## The third-person dressing room at the base's wardrobe (playtest round 2):
## the camera swings round you to the front without passing through your
## head, and as the view is turned round you nothing stands between the
## camera and you, at any angle. The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Dressing room camera")
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	for i in 30:
		await t.get_tree().process_frame
	var base: HomeBase = main.base
	var controller: PlayerController = main.controller
	if base == null or controller == null or base.station("wardrobe") == null:
		t.check(false, "the base has a wardrobe to dress at")
		main.queue_free()
		return
	controller.view_mode = PlayerController.ViewMode.THIRD
	var station: Node3D = base.station("wardrobe")
	var me: Actor = base.player
	me.global_position = station.global_position + station.global_basis.z * 1.6
	for i in 10:
		await t.get_tree().process_frame
	main.open_station("wardrobe")
	var closest := INF
	for i in 90:
		await t.get_tree().process_frame
		closest = minf(closest, controller.camera.global_position.distance_to(me.get_eye_position()))
	t.check(controller.dressing > 0.99 and closest > 0.5,
			"swinging round to the front, the camera keeps clear of the head (%.2f m at the closest)" % closest)
	var blocked := PackedStringArray()
	for step in 12:
		controller.dressing_turn = wrapf(step * TAU / 12.0, -PI, PI)
		for i in 4:
			await t.get_tree().process_frame
		var what := _in_the_way(controller.camera, me)
		if what != "":
			blocked.append("%d deg: %s" % [step * 30, what])
	t.check(blocked.is_empty(), "turned all the way round, nothing stands between the camera and you %s" % [blocked])
	controller.dressing_turn = 0.0
	main.phone.close()
	for i in 4:
		await t.get_tree().process_frame
	main.queue_free()
	await t.frames(1)


## What, if anything, stands in the frame nearer than the body: rays through
## a grid over the picture, each as far as the body, ignoring the floor.
static func _in_the_way(camera: Camera3D, me: Actor) -> String:
	var space := me.get_world_3d().direct_space_state
	var size := camera.get_viewport().get_visible_rect().size
	var reach := camera.global_position.distance_to(me.global_position + Vector3.UP) - 0.4
	for gx in 7:
		for gy in 7:
			var at := Vector2(size.x * (0.05 + 0.15 * gx), size.y * (0.05 + 0.15 * gy))
			var from := camera.project_ray_origin(at)
			var ray := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(at) * reach,
					Actor.LAYER_WORLD)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or (hit.normal as Vector3).y > 0.7:
				continue
			return "%s at %.2f m" % [(hit.collider as Node).name, from.distance_to(hit.position)]
	return ""
