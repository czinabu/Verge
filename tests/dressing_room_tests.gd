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
	var lost := 0
	for i in 90:
		await t.get_tree().process_frame
		closest = minf(closest, controller.camera.global_position.distance_to(me.get_eye_position()))
		lost += 0 if _body_shown(controller.camera, me) else 1
	t.check(controller.dressing > 0.99 and closest > 0.5,
			"swinging round to the front, the camera keeps clear of the head (%.2f m at the closest)" % closest)
	t.check(lost == 0, "and keeps you in frame all the way round (%d frames without)" % lost)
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
	for i in 30:
		await t.get_tree().process_frame
	main.phone.close()
	lost = 0
	for i in 60:
		await t.get_tree().process_frame
		lost += 0 if _body_shown(controller.camera, me) else 1
	t.check(controller.dressing <= 0.0 and lost == 0,
			"putting the phone away swings back behind you, you in frame all the way (%d frames without)" % lost)
	# Left on a hair row last time, the Mirror opens on the whole body again.
	main.open_station("wardrobe")
	for i in 40:
		await t.get_tree().process_frame
	main.phone.mirror_row = main.phone.wardrobe.pick_keys().find("style")
	for i in 60:
		await t.get_tree().process_frame
	var close := not _feet_shown(controller.camera, me)
	main.phone.close()
	for i in 60:
		await t.get_tree().process_frame
	main.open_station("wardrobe")
	for i in 90:
		await t.get_tree().process_frame
	t.check(close and main.phone.mirror_row == 0 and _feet_shown(controller.camera, me) and _body_shown(controller.camera, me),
			"reopened after a hair row, the wardrobe starts on the whole outfit, boots to hair")
	var outfit := PackedStringArray()
	for key: String in ["body", "legs", "feet", "top", "bottom"]:
		main.phone.mirror_row = main.phone.wardrobe.pick_keys().find(key)
		for i in 40:
			await t.get_tree().process_frame
		if not (_feet_shown(controller.camera, me) and _body_shown(controller.camera, me)):
			outfit.append(key)
	t.check(outfit.is_empty(), "changing any part of the outfit keeps the whole body in view %s" % [outfit])
	main.phone.close()
	for i in 4:
		await t.get_tree().process_frame
	main.queue_free()
	await t.frames(1)


## Whether the feet stand inside the picture.
static func _feet_shown(camera: Camera3D, me: Actor) -> bool:
	if camera.is_position_behind(me.global_position):
		return false
	var seen := camera.unproject_position(me.global_position)
	return seen.y > 0.0 and seen.y < camera.get_viewport().get_visible_rect().size.y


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


## Whether the chest and the head both stand inside the picture.
static func _body_shown(camera: Camera3D, me: Actor) -> bool:
	var size := camera.get_viewport().get_visible_rect().size
	for point: Vector3 in [me.global_position + Vector3.UP * 1.1, me.get_eye_position()]:
		if camera.is_position_behind(point):
			return false
		var seen := camera.unproject_position(point)
		if seen.x < size.x * 0.04 or seen.x > size.x * 0.96 or seen.y < 0.0 or seen.y > size.y:
			return false
	return true
