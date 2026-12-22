extends RefCounted
## `--readable-only`, a mode `visual_check.gd` finds by itself: whether the
## interfaces read, on the Test Range under its bright sky (the hardest
## place for light on glass). Run it at a few sizes (`--resolution`) and
## with `--tag before` on main and `--tag after` on a branch:
##
##   visual_check.tscn -- <dir> --readable-only [--tag now] [--quick]
##
## saves to `<dir>/readable/<tag>/`: `visor_first`, `visor_third` (contracts,
## a ping, the vitals and an empty gun), `watch_first`, `watch_third` (the
## pack's list open on a gun) and `notice` (a pop-up). `--quick` stops after
## `visor_first`.

const RangeShots := preload("res://tests/visual/range.gd")
const KIT := ["rifle_carbine", "blade_scrap", "pistol_service", "jetpack_mk1", "plate_light", "helm_seeker", "chip_blink"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("readable").path_join(RangeShots._arg(args, "--tag", "now"))
	DirAccess.make_dir_recursive_absolute(dir)
	var staged := await RangeShots.stage(v, KIT)
	var p: Actor = staged.player
	var raid: Raid = staged.raid
	var controller: PlayerController = staged.controller
	var hud: Hud = staged.hud
	hud.contracts.assign([{"id": "cull", "title": "Kill 8 enemies", "stat": "kills", "goal": 8, "have": 3},
			{"id": "haul", "title": "Bring home 600 scrip of loot", "stat": "loot_value", "goal": 600, "have": 240}])
	hud.objective = "Bank your loot at a depot"
	for id: String in ["medkit", "scrap_metal", "frame_runner", "wings_glide", "rifle_carbine", "knife_gutter", "pistol_service"]:
		p.inventory.add_item(id)
	raid.pinged.emit(p, p.global_position + Basis.from_euler(Vector3(0.0, controller.yaw, 0.0)) * Vector3(25, 0, -60))
	for view: String in ["first", "third"]:
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		controller.camera.make_current()
		controller.wrist_raised = false
		await v._settle(40)
		await v._shot(dir.path_join("visor_%s.png" % view))
		if "--quick" in args:
			raid.queue_free()
			return
		controller.wrist_raised = true
		controller.watch_focus = Hud.Wrist.SLOTS.find("pack")
		controller.watch_focus_moved = true
		controller.watch_open = "pack"
		controller.pack_pick = 4
		await v._settle(40)
		await v._shot(dir.path_join("watch_%s.png" % view))
	controller.wrist_raised = false
	controller.view_mode = PlayerController.ViewMode.FIRST
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	phone.set_holder(p)
	await v._settle(20)
	phone.show_notice("A supply pod came down north of Cinder Gate", 30.0)
	await v._settle(40)
	await v._shot(dir.path_join("notice.png"))
	phone.queue_free()
	raid.queue_free()
	await v._settle(2)
