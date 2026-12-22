extends RefCounted
## The watch's hologram as layered glass (docs/systems/ui-phone-watch.md "The
## layered card"): two sheets behind the card and the picked model in front
## of it, the visor leaving the part it covers clear, whole words in the
## summary line, and the map's heights for its carved ground.

const WatchModels := preload("res://core/ui/watch_models.gd")


static func run(t: Node) -> void:
	print("Watch: layered glass")
	_words(t)
	_models(t)
	await _layers(t)


static func _words(t: Node) -> void:
	var font := ThemeDB.fallback_font
	var line := "Pack 6/12 · Medium 28 kg · worth 1735 · 40 rifle rounds"
	var room := font.get_string_size("Pack 6/12 · Medium 28 kg · worth 1735 · 40", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	t.check(Hud.Wrist.Card._whole_parts(font, line, room, 18) == "Pack 6/12 · Medium 28 kg · worth 1735"
			and Hud.Wrist.Card._whole_parts(font, line, 4000.0, 18) == line,
			"a summary too long for the card leaves its last parts off whole")
	var edge := Hud.Wrist.Card.clipped(Rect2(0, 0, 100, 60), 10.0)
	t.check(edge.size() == 8 and not edge.has(Vector2.ZERO) and edge.has(Vector2(10, 0)) and edge.has(Vector2(100, 50)),
			"its sheets and tiles have clipped corners")


## Headless there is nothing to draw, so nothing is built.
static func _models(t: Node) -> void:
	var sheet := WatchModels.new()
	t.add_child(sheet)
	sheet.want(["rifle_carbine", "medkit"])
	sheet._process(0.0)
	sheet._process(0.0)
	t.check(sheet._queue.is_empty() and not sheet.region("rifle_carbine").has_area()
			and sheet.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"the models of what you carry are view only: none headless, and nothing drawn while none is new")
	sheet.free()


static func _layers(t: Node) -> void:
	var raid: Raid = await t._kit_raid(83, ["rifle_carbine", "blade_scrap", "pistol_service", "helm_seeker"] as Array[String])
	var p := raid.player
	for id: String in ["medkit", "rifle_scrap"]:
		p.inventory.add_item(id)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	var window_was: Vector2i = t.get_tree().root.size
	t.get_tree().root.size = Vector2i(1600, 900)
	await t.frames(5)
	var wrist := hud.wrist
	var cam := controller.camera
	t.check(not wrist.covered(cam).has_area() and hud.visor.material == null,
			"with the watch down the visor draws over the whole view")
	controller.wrist_raised = true
	controller.watch_tabs = false
	for view: int in [PlayerController.ViewMode.FIRST, PlayerController.ViewMode.THIRD]:
		controller.view_mode = view
		controller.watch_focus = Hud.Wrist.SLOTS.find("weapon")
		controller.watch_focus_moved = true
		controller.watch_open = "weapon"
		await t.frames(40)
		var from := "from the eyes" if view == PlayerController.ViewMode.FIRST else "from behind"
		var near := (wrist.get_node("Hologram/Glass1") as Node3D).position
		var far := (wrist.get_node("Hologram/Glass2") as Node3D).position
		t.check(far.z < near.z and near.z < 0.0 and far.x < near.x and near.x < 0.0 and far.y > near.y and near.y > 0.0,
				"%s two sheets of glass stand behind the card, each further up and left" % from)
		t.check(wrist.card.lift.get("id", "") == wrist.weapons_shown()[controller.weapon_pick],
				"%s the picked weapon is lifted off the card" % from)
		var part: Rect2 = wrist.covered(cam)
		t.check(part.has_area() and not part.has_point(Vector2(0.5, 0.5)),
				"%s the hologram stays off the aiming circle (%s)" % [from, part])
		t.check(hud.visor.material != null and hud.visor._clear_box.has_area()
				and hud.visor._layers.all(func(layer: Node2D) -> bool: return layer.use_parent_material),
				"%s the visor and all its layers leave the hologram's part of the view clear" % from)
	controller.watch_focus = Hud.Wrist.SLOTS.find("pack")
	controller.watch_open = "pack"
	controller.pack_pick = 1
	await t.frames(5)
	t.check(wrist.card.lift.get("id", "") == "rifle_scrap", "the pack's picked item stands large beside its list")
	controller.wrist_raised = false
	await t.frames(40)
	t.check(wrist.card.lift.is_empty() and hud.visor.material == null, "lowered, the visor has the whole view again")
	var picture := MapPicture.build(raid.map)
	var lie: Image = (picture.heights as ImageTexture).get_image()
	var low := 1.0
	var high := 0.0
	for i in MapPicture.HEIGHT_SAMPLES:
		var h := lie.get_pixel(i, (i * 7) % MapPicture.HEIGHT_SAMPLES).r
		low = minf(low, h)
		high = maxf(high, h)
	t.check(picture.tall >= 1.0 and low >= 0.0 and high <= 1.0 and high > low,
			"the map keeps the ground's height for its carved relief (%.0f m)" % picture.tall)
	t.get_tree().root.size = window_was
	raid.queue_free()
	await t.frames(2)
