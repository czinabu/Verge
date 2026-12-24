extends RefCounted
## `--saved-looks-only`, a mode `visual_check.gd` finds by itself: the
## phone's Mirror app with looks saved, a row locked and something tried on.
## `-- <dir> --saved-looks-only` saves the phone's own screen, no world
## needed; `--base` shoots the try-on at the base's wardrobe instead.

const CharacterPanel := preload("res://core/ui/character_panel.gd")
const Human := preload("res://core/visual/human.gd")
const LOOKS := [
	{"build": "m", "body": "Field", "legs": "Field", "feet": "Field", "style": "buzzed", "skin": 3, "hair": 1, "top": 3},
	{"build": "f", "body": "Worker", "legs": "Worker", "feet": "Worker", "hair": 5, "skin": 1, "trim": 2},
	{"build": "rm", "body": "Casual_Hoodie", "legs": "Casual_2", "feet": "Casual_2", "hair": 2, "skin": 4, "top": 6, "bottom": 1},
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var phone: CanvasLayer
	var main: Node
	var panel: CharacterPanel
	if args.has("--base"):
		Profile.reset()
		Profile.welcome_granted = true
		Profile.saved_looks = Human.saved_looks(LOOKS)
		Profile.set_appearance(LOOKS[0])
		main = load("res://scenes/main.tscn").instantiate()
		v.add_child(main)
		await v._settle(30)
		main.controller.view_mode = PlayerController.ViewMode.THIRD
		var station: Node3D = main.base.station("wardrobe")
		main.base.player.global_position = station.global_position + station.global_basis.z * 1.6
		await v._settle(10)
		main.open_station("wardrobe")
		phone = main.phone
		panel = main.hub.character
	else:
		panel = CharacterPanel.new()
		panel.appearance = LOOKS[0]
		panel.visible = false
		v.add_child(panel)
		panel.saved = Human.saved_looks(LOOKS)
		phone = load("res://core/phone/phone.gd").new()
		v.add_child(phone)
		await v._settle(3)
		phone.set_wardrobe(panel)
		phone.open("mirror")
	# At the base only the try-on is shot: that room is slow to draw in the cloud.
	await v._settle(40 if main != null else 150)
	if main == null:
		await _save(v, phone, out_dir, "saved", false)
	panel.toggle_lock("face")
	phone.mirror_row = panel.pick_keys().find("body")
	phone.mirror_try_ons()
	panel.choose("body", "Swat")
	await _save(v, phone, out_dir, "trying", main != null)
	if main != null:
		main.queue_free()
		return
	phone.mirror_row = 0
	panel.choose("legs", "Swat")
	phone.refresh()
	await _save(v, phone, out_dir, "trying_top", false)
	phone.mirror_row = panel.pick_keys().size() - 1
	phone.refresh()
	await _save(v, phone, out_dir, "end", false)
	phone.queue_free()
	panel.queue_free()


static func _save(v: Node, phone: CanvasLayer, out_dir: String, name: String, whole: bool) -> void:
	await v._settle(30)
	if whole:
		await v._shot(out_dir.path_join("base_%s.png" % name))
		return
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
