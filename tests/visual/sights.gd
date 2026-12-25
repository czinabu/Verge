extends RefCounted
## `--sights-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --sights-only [--guns id,id] [--optics id,id,none]`
## aims every primary down every optic (and its own iron sights) in first
## person on the Test Range, facing the lane of dummies, and saves
## `sights/<gun>_<optic>.png` with one sheet, `sights/sheet.png` (a row a
## gun). A sidearm or a power weapon can be named too (`--optics none`). It prints how much of the view each scope's picture covers.

const GUNS := ["rifle_scrap", "rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher"]
const OPTICS := ["none", "optic_reflex", "optic_scope", "optic_longscope"]
const TILE := Vector2i(640, 360)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var guns: Array = _list(args, "--guns", GUNS)
	var optics: Array = _list(args, "--optics", OPTICS)
	var dir := out_dir.path_join("sights")
	DirAccess.make_dir_recursive_absolute(dir)
	var sheet := Image.create(TILE.x * optics.size(), TILE.y * guns.size(), false, Image.FORMAT_RGB8)
	for row in guns.size():
		for col in optics.size():
			var frame: Image = await _aim(v, guns[row], optics[col])
			if frame == null:
				continue
			frame.save_png(dir.path_join("%s_%s.png" % [guns[row], optics[col]]))
			frame.convert(Image.FORMAT_RGB8)
			frame.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, TILE), Vector2i(col, row) * TILE)
	sheet.save_png(dir.path_join("sheet.png"))
	print("saved sights/sheet.png")


## The first-person view down `optic` on `gun_id`, fully aimed.
static func _aim(v: Node, gun_id: String, optic: String) -> Image:
	# Only the last frames are drawn: the pose needs the time, not the pictures.
	RenderingServer.render_loop_enabled = false
	var raid := Raid.new()
	v.add_child(raid)
	var power := ItemDB.has_tag(gun_id, "power")
	var kit: Array = [] if power else [gun_id]
	if optic != "none":
		kit.append(optic)
	raid.start(Worlds.get_world("range"), 42, kit)
	raid.zone_rules = false
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	for k in 20:
		await v.get_tree().process_frame
	if power:
		Loadout.set_power(p, gun_id)
		while p.materialize_left > 0.0:
			await v.get_tree().process_frame
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == gun_id:
			gun = p.weapons[i]
			p._draw_weapon(i)
			break
	if gun == null:
		push_error("sights: no gun in the kit %s" % gun_id)
		raid.queue_free()
		return null
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.camera.current = true
	controller.pitch = 0.0
	for k in 60:
		p.cmd.yaw = controller.yaw
		p.cmd.pitch = controller.pitch
		p.weapons_locked = false
		p.cmd.secondary = true
		if k == 56:
			RenderingServer.render_loop_enabled = true
		await v.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var frame := v.get_viewport().get_texture().get_image()
	var lens := gun.visual.find_child("Lens", true, false) as MeshInstance3D
	var seen := ""
	if gun.scope_lens and lens != null:
		var cam: Camera3D = controller.camera
		var glass := ActionPose.shown_global(gun, lens.global_transform)
		var reach := (glass.origin - cam.global_position).dot(-cam.global_basis.z)
		var half := (lens.mesh as QuadMesh).size.y * 0.5 * glass.basis.get_scale().y
		seen = ", picture %.0f%% of the view's height, eye %.3f m behind it, shows %.1f degrees" % [
				100.0 * half / reach / tan(deg_to_rad(cam.fov) * 0.5), reach, controller._scope_cam.fov]
	print("sights %s %s: up %.2f, view %.1f degrees%s" % [gun_id, optic, ActionPose.of(p).ads, controller.camera.fov, seen])
	raid.queue_free()
	await v.get_tree().process_frame
	return frame


static func _list(args: PackedStringArray, key: String, fallback: Array) -> Array:
	var at := args.find(key)
	return Array(args[at + 1].split(",")) if at >= 0 and at + 1 < args.size() else fallback
