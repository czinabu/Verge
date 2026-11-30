extends RefCounted
## `--wardrobe-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --wardrobe-only` opens the base's wardrobe in third
## person (the dressing room) and shoots what the player sees: the whole
## body, close on the face for a face row, turned round by a drag, and the
## Mirror app opened on the phone out in the open hall.


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	v.add_child(main)
	await v._settle(30)
	var base: HomeBase = main.base
	var controller: PlayerController = main.controller
	controller.view_mode = PlayerController.ViewMode.THIRD
	# Walk up to the wardrobe and use it ([F] Wardrobe).
	var station: Node3D = base.station("wardrobe")
	base.player.global_position = station.global_position + station.global_basis.z * 1.6
	await v._settle(10)
	main.open_station("wardrobe")
	await v._settle(80)
	await v._shot(out_dir.path_join("wardrobe_dressing.png"))
	main.phone.mirror_row = main.phone.wardrobe.pick_keys().find("style")
	main.phone.refresh()
	await v._settle(80)
	await v._shot(out_dir.path_join("wardrobe_face.png"))
	main.phone.mirror_row = 0
	main.phone.refresh()
	controller.dressing_turn = -1.2
	await v._settle(80)
	await v._shot(out_dir.path_join("wardrobe_turned.png"))
	controller.dressing_turn = 0.0
	main.phone.close()
	await v._settle(30)
	# The Mirror app opened anywhere: out in the hall.
	base.player.global_position = base.global_transform * Vector3(0.0, 0.1, 0.0)
	await v._settle(10)
	main.phone.open("mirror")
	await v._settle(80)
	await v._shot(out_dir.path_join("wardrobe_phone_app.png"))
	main.phone.close()
	await v._settle(10)
