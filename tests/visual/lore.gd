extends RefCounted
## `--lore-only`, a mode `visual_check.gd` finds by itself: the things left
## to read (docs/systems/lore.md).
##
##   visual_check.tscn -- <dir> --lore-only [--place range,ashfront,frostline]
##
## saves to `<dir>/lore/`: on the Test Range each kind side by side
## (`kinds.png`), the prompt and the phone reading one in each view
## (`prompt.png`, `read_first.png`, `read_third.png`) and the list
## (`list.png`); in a world, each of its notes close by and from further off,
## with the draw calls the note adds to that near view printed.

const RangeShots := preload("res://tests/visual/range.gd")
const SHOWN := ["frost_beacon_manual", "ash_storm_watch_note", "ash_diesel_mechanic_page", "ash_legion_dog_tag",
		"ash_tide_radio_log"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	Profile.persist = false
	Profile.lore_found.clear()
	var dir := out_dir.path_join("lore")
	DirAccess.make_dir_recursive_absolute(dir)
	for place: String in RangeShots._arg(args, "--place", "range,ashfront,frostline").split(",", false):
		if place == "range":
			await _range(v, dir)
		else:
			await _world(v, dir, place)


## Waits `count` frames and draws only the last few: much faster in a cloud
## container, where every drawn frame is slow.
static func _wait(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(maxi(count - 3, 0))
	RenderingServer.render_loop_enabled = true
	await v._settle(mini(count, 3))


static func _range(v: Node, dir: String) -> void:
	var staged := await RangeShots.stage(v)
	var raid: Raid = staged.raid
	var me: Actor = staged.player
	var controller: PlayerController = staged.controller
	for i in SHOWN.size():
		raid.map.add_child(LoreObject.make(SHOWN[i], me.position + Vector3((i - 3) * 1.1, 0, -1.7), 0.0))
	var camera := Camera3D.new()
	camera.fov = 45.0
	raid.add_child(camera)
	camera.look_at_from_position(me.position + Vector3(-1.1, 1.6, 2.2), me.position + Vector3(-1.1, 0.8, -1.7))
	camera.make_current()
	me.visible = false
	staged.hud.visible = false
	await _wait(v, 30)
	await v._shot(dir.path_join("kinds.png"))
	me.visible = true
	staged.hud.visible = true
	controller.camera.make_current()
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.pitch = -0.4
	me.cmd.pitch = -0.4
	await _wait(v, 20)
	await v._shot(dir.path_join("prompt.png"))
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	phone.set_holder(me)
	Profile.lore_found.assign(["ash_legion_dog_tag", "ash_storm_watch_note", "frost_beacon_manual"])
	controller.input_blocked = true
	controller.phone_out = true
	me.cmd.phone = true
	controller.set_physics_process(true)
	me.set_physics_process(true)
	for view: String in ["first", "third"]:
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		phone.read_note("ash_legion_dog_tag")
		await _wait(v, 70)
		await v._shot(dir.path_join("read_%s.png" % view))
	phone.go_back()
	await _wait(v, 10)
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(dir.path_join("list.png"))
	phone.go_home()
	await _wait(v, 10)
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(dir.path_join("home.png"))
	phone.queue_free()
	raid.queue_free()
	await _wait(v, 3)


static func _world(v: Node, dir: String, id: String) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world(id), 42)
	for bot in raid.bots:
		bot.process_mode = Node.PROCESS_MODE_DISABLED
		bot.visible = false
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 2500.0
	raid.add_child(camera)
	camera.make_current()
	await _wait(v, 60)
	var shot := {}
	for object: LoreObject in raid.find_children("*", "LoreObject", true, false):
		if shot.has(object.id):
			continue
		shot[object.id] = true
		for far: bool in [false, true]:
			var eye := object.global_position + object.global_basis.z * (12.0 if far else 1.7) \
					+ object.global_basis.x * (3.0 if far else 0.4)
			eye.y = float(raid.map.call("ground_height", eye.x, eye.z)) + 1.7
			camera.look_at_from_position(eye, object.global_position + Vector3(0, 0.9, 0))
			await _wait(v, 4)
			if not far:
				var draws: Array[int] = []
				for on: bool in [true, false]:
					object.visible = on
					await _wait(v, 3)
					draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				object.visible = true
				await _wait(v, 2)
				print("%s: %d draws with it, %d without" % [object.id, draws[0], draws[1]])
			await v._shot(dir.path_join("%s%s.png" % [object.id, "_far" if far else ""]))
	raid.queue_free()
	await _wait(v, 3)
