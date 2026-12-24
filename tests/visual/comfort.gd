extends RefCounted
## `--comfort-only`, a mode `visual_check.gd` finds by itself: the comfort
## settings (Settings, View, COMFORT) on the Test Range, each pick over the
## same view, and the portal's flash at full and at its softest.
##
##   visual_check.tscn -- <dir> --comfort-only [--only largest,contrast]
##
## saves `<dir>/comfort/<pick>_<view>.png` for the picks in `PICKS`, `view`
## being `visor`, `watch` (the pack open), `map`, `third`,
## `phone` and `phone_third`, and
## `flash_<percent>.png`.

const RangeShots := preload("res://tests/visual/range.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const KIT := ["rifle_carbine", "blade_scrap", "pistol_service", "jetpack_mk1", "plate_light", "helm_seeker", "chip_blink"]
const PICKS := {
	"standard": {},
	"largest": {"text_size": 3},
	"contrast": {"high_contrast": true},
	"clear": {"holo_opacity": 0.4},
	"redgreen": {"color_vision": 1},
	"blueyellow": {"color_vision": 2},
}
const KEYS := ["text_size", "high_contrast", "holo_opacity", "color_vision", "portal_flash"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings.set_value("render_scale", 0)
	var dir := out_dir.path_join("comfort")
	DirAccess.make_dir_recursive_absolute(dir)
	var only := RangeShots._arg(args, "--only", ",".join(PICKS.keys() + ["flash"])).split(",")
	var staged := await RangeShots.stage(v, KIT)
	var p: Actor = staged.player
	var raid: Raid = staged.raid
	var controller: PlayerController = staged.controller
	var hud: Hud = staged.hud
	hud.contracts.assign([{"id": "cull", "title": "Kill 8 enemies", "stat": "kills", "goal": 8, "have": 3},
			{"id": "haul", "title": "Bring home 600 scrip of loot", "stat": "loot_value", "goal": 600, "have": 240}])
	hud.tour_hint = "[X] Raise your watch"
	for id: String in ["medkit", "scrap_metal", "frame_runner", "wings_glide", "rifle_carbine", "knife_gutter", "pistol_service"]:
		p.inventory.add_item(id)
	p.health.health = p.health.max_health * 0.2
	raid.pinged.emit(p, p.global_position + Basis.from_euler(Vector3(0.0, controller.yaw, 0.0)) * Vector3(25, 0, -60))
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	phone.set_holder(p)
	for pick: String in PICKS:
		if pick not in only:
			continue
		_pick(PICKS[pick])
		for view: String in ["visor", "watch", "map", "third", "phone", "phone_third"]:
			controller.view_mode = PlayerController.ViewMode.THIRD if view in ["third", "phone_third"] else PlayerController.ViewMode.FIRST
			controller.camera.make_current()
			controller.wrist_raised = view in ["watch", "map", "third"]
			controller.watch_open = "map" if view == "map" else "pack"
			controller.watch_focus = Hud.Wrist.SLOTS.find(controller.watch_open)
			controller.watch_focus_moved = true
			controller.pack_pick = 4
			# The hand takes the phone up in the actor's own step.
			var held := view.begins_with("phone")
			p.set_physics_process(held)
			controller.set_physics_process(held)
			controller.input_blocked = held
			if view == "visor":
				phone.show_notice("A supply pod came down north of Cinder Gate", 6.0)
			if held:
				controller.phone_out = true
				phone.open()
				phone.open_settings_tab("view")
				await v._settle(10)
				phone._scroll.scroll_vertical = 330
			await v._settle(30)
			await v._shot(dir.path_join("%s_%s.png" % [pick, view]))
			phone.close()
			controller.phone_out = false
	_pick({})
	phone.queue_free()
	if "flash" in only:
		controller.wrist_raised = false
		hud.visible = false
		var lane := GradientTexture2D.new()
		# About as dark as the lane itself.
		lane.gradient = Gradient.new()
		lane.gradient.colors = PackedColorArray([Color(0.3, 0.35, 0.45), Color(0.02, 0.03, 0.06)])
		lane.fill = GradientTexture2D.FILL_RADIAL
		lane.fill_from = Vector2(0.5, 0.5)
		for flash: float in [1.0, 0.0]:
			GameSettings.set_value("portal_flash", flash)
			var veil := Look.portal_veil(raid, Look.PortalVeil.OUT, p.global_position, 2.0, lane,
					Look.GateLook.world_light(null), 1.0)
			veil.set_process(false)
			veil.progress = 0.12
			veil.call("_place")
			await v._settle(3)
			await v._shot(dir.path_join("flash_%d.png" % roundi(flash * 100.0)))
			veil.queue_free()
		_pick({})
	raid.queue_free()
	await v._settle(2)


static func _pick(picks: Dictionary) -> void:
	for key: String in KEYS:
		GameSettings.set_value(key, picks.get(key, GameSettings.row_of(key)["default"]))
