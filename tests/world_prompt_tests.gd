extends RefCounted
## Button prompts stand on the thing they belong to (docs/systems/
## world-text.md "Prompts"): `WorldPrompt`, and the HUDs that use it.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	var keep := GameSettings.persist
	GameSettings.persist = false
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	var p := raid.player
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await t.frames(20)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	var camera := controller.camera
	var staged := {"player": p, "controller": controller}
	camera.make_current()
	var mark := hud.world_prompt
	await t.frames(2)
	t.check(mark.text == "" and not mark.visible, "looking at nothing, nothing is offered")

	var note := LoreObject.make("ash_storm_watch_note", p.global_position + Vector3(0, -0.05, -1.8), 0.0)
	raid.map.add_child(note)
	await _look(t, staged, note.global_position + Vector3(0, 1.0, 0))
	t.check(p.find_interactable() == note and mark.text == Hud.with_keys(note.get_prompt()) and mark.visible,
			"a thing you look at says what the key does: %s" % mark.text)
	t.check(hud.get("_prompt").text == "", "and nothing is written flat on the screen")
	t.check(note.prompt_box().size.is_equal_approx(LoreObject.REACH), "its size is what the eyes catch")
	t.check(_in_view(camera, mark) and mark.global_position.distance_to(note.global_position + Vector3(0, 1.5, 0)) < 1.2,
			"it stands by the thing, in view")
	t.check(mark.global_basis.z.angle_to(camera.global_position - mark.global_position) < deg_to_rad(mark.most_turned + 4.0),
			"turned toward you enough to read")
	t.check(not camera.is_position_behind(mark.global_position) and camera.unproject_position(mark.global_position).y
			< camera.get_viewport().get_visible_rect().size.y * 0.5, "over the crosshair, clear of the gun in your hands")
	hud.show_aim(false)
	await t.frames(2)
	t.check(not mark.visible, "it steps aside with the aiming mark")
	hud.show_aim(true)
	hud.visible = false
	await t.frames(2)
	t.check(not mark.visible, "and with the HUD")
	hud.visible = true

	var size := mark.scale.x
	var was := GameSettings.text_size
	GameSettings.text_size = GameSettings.TEXT_SIZES.size() - 1
	await t.frames(2)
	t.check(absf(mark.scale.x / size - GameSettings.text_share()) < 0.03 and mark.scale.x > size,
			"it grows with the player's text size: %.2f of %.2f" % [mark.scale.x / size, GameSettings.text_share()])
	GameSettings.text_size = was

	note.free()
	await t.frames(2)
	t.check(mark.text == "" and not mark.visible, "gone with the thing it stood on")

	# A marker you stand at is offered whichever way you face.
	var marker := Marker3D.new()
	raid.map.add_child(marker)
	marker.global_position = camera.global_position + camera.global_basis.z * 2.0
	var own := WorldPrompt.new()
	raid.add_child(own)
	own.offer(marker, "[F]  Bookmaker")
	await t.frames(2)
	t.check(own.visible and _in_view(camera, own), "a marker behind you keeps its prompt in view")
	marker.free()
	await t.frames(2)
	t.check(not own.visible, "a freed marker puts it away")
	raid.queue_free()
	await t.frames(2)
	GameSettings.persist = keep


static func _look(t: Node, staged: Dictionary, at: Vector3) -> void:
	var p: Actor = staged.player
	var to := at - p.get_eye_position()
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	staged.controller.yaw = yaw
	staged.controller.pitch = pitch
	p.cmd.yaw = yaw
	p.cmd.pitch = pitch
	await t.frames(4)


static func _in_view(camera: Camera3D, node: Node3D) -> bool:
	return camera.is_position_in_frustum(node.global_position)
