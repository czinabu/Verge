extends RefCounted
## `--blades-only`, a mode `visual_check.gd` finds by itself: the melee
## weapons on the Test Range, close up in the hand and swung at a dummy.
##
##   visual_check.tscn -- <dir> --blades-only [--ids blade_scrap,axe_splitter]
##       [--parts close,film] [--views eyes,side] [--move light|heavy|combo]
##       [--every 1 | --ticks 7,9] [--tag now] [--light night]
##
## saves `<dir>/blades/<tag>/<id>_<near|first>.png` (close) and
## `<id>_<view>_<tick>.png` (film: the ticks from the draw to the end of the
## follow-through). Run with `--fixed-fps 60`: one drawn frame is one tick.
## Only the frames saved are drawn, which is most of the time saved.

const RangeShots := preload("res://tests/visual/range.gd")
const BladeTrail := preload("res://core/visual/blade_trail.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var ids := Array(RangeShots._arg(args, "--ids", "blade_scrap").split(",", false))
	var parts := Array(RangeShots._arg(args, "--parts", "close,film").split(",", false))
	var views := Array(RangeShots._arg(args, "--views", "eyes,side").split(",", false))
	var move := RangeShots._arg(args, "--move", "light")
	var every := int(RangeShots._arg(args, "--every", "1"))
	var dir := out_dir.path_join("blades").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for id: String in ids:
		RenderingServer.render_loop_enabled = false
		var staged: Dictionary = await RangeShots.stage(v, [id, "frame_trooper"])
		# Software drawing starts on Lowest, which lays no fine detail on gear.
		GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
		GameSettings.apply_graphics()
		(staged.hud as CanvasLayer).visible = false
		var p: Actor = staged.player
		p.set_physics_process(true)
		p.weapons_locked = false
		for i in p.weapons.size():
			if p.weapons[i].item_id == id:
				p._draw_weapon(i)
		await v._settle(60)
		_try(args)
		if parts.has("close"):
			await _close(v, staged, dir, id)
		if parts.has("film"):
			for view: String in views:
				await _film(v, staged, dir, id, view, move, every, RangeShots._arg(args, "--ticks", "").split(",", false))
		RenderingServer.render_loop_enabled = true
		(staged.raid as Node).queue_free()
		await v._settle(2)
	print("saved ", dir)


## `--set edge_core=0.002,trail:body=0.5` tries another amount on every blade,
## or on the trails.
static func _try(args: PackedStringArray) -> void:
	for pair in RangeShots._arg(args, "--set", "").split(",", false):
		var bits := pair.split("=")
		var trail := bits[0].begins_with("trail:")
		var mats: Array = Look._gear_materials.values()
		if trail:
			for color: Color in [Look.energy_color("blade_scrap"), Look.energy_color("axe_splitter"), Look.energy_color("blade_arc")]:
				BladeTrail.material_for(color)
			mats = BladeTrail._materials.values()
		for mat: Material in mats:
			if mat is ShaderMaterial and (trail or (mat as ShaderMaterial).shader == Look.MELEE_SHADER):
				(mat as ShaderMaterial).set_shader_parameter(bits[0].trim_prefix("trail:"), float(bits[1]))


static func _close(v: Node, staged: Dictionary, dir: String, id: String) -> void:
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.camera.make_current()
	await v._settle(20)
	await _save(v, dir.path_join("%s_first.png" % id))
	# A model of its own on a plain spot, so the whole weapon is in the frame.
	var model := Look.weapon_model(p.get_active_weapon())
	(staged.raid as Node).add_child(model)
	var length := Look.model_bounds(model).size.y
	model.global_transform = Transform3D(Basis(Vector3.BACK, -PI * 0.5) * Basis(Vector3.UP, 0.35), p.global_position + Vector3(-length * 0.4, 1.3, -1.5))
	p.visible = false
	var plain := MeshInstance3D.new()
	plain.mesh = BoxMesh.new()
	(plain.mesh as BoxMesh).size = Vector3(8, 5, 0.1)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.12, 0.125, 0.135)
	(plain.mesh as BoxMesh).material = grey
	(staged.raid as Node).add_child(plain)
	plain.global_position = p.global_position + Vector3(0, 1.3, -2.6)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.02
	(staged.raid as Node).add_child(cam)
	var box := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var at := box.get_center()
	cam.look_at_from_position(at + Vector3(0, 0.12, box.size.x * 1.08 + 0.05), at)
	cam.make_current()
	await v._settle(4)
	await _save(v, dir.path_join("%s_near.png" % id))
	model.queue_free()
	plain.queue_free()
	cam.queue_free()
	p.visible = true


static func _film(v: Node, staged: Dictionary, dir: String, id: String, view: String, move: String, every: int, ticks: PackedStringArray) -> void:
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var foe := raid.get_meta("foe") as Actor if raid.has_meta("foe") else null
	if foe == null:
		foe = raid.spawn_bot("Foe", p.global_position + Vector3(0, 0.1, -1.7), 300)
		raid.set_meta("foe", foe)
		await v._settle(3)
	var brain := foe.get_node_or_null("Brain")
	if brain != null:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	foe.global_position = p.global_position + Vector3(0, 0.05, -1.7)
	foe.thin(1)
	foe.health.max_health = 5000.0
	foe.health.health = 5000.0
	foe.protected_left = 0.0
	p.protected_left = 0.0
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	var cam := Camera3D.new()
	cam.fov = 45.0
	raid.add_child(cam)
	if view == "eyes":
		controller.view_mode = PlayerController.ViewMode.FIRST
		controller.camera.make_current()
	else:
		controller.view_mode = PlayerController.ViewMode.THIRD
		var mid := p.global_position + Vector3(0, 1.1, -0.8)
		var from := Vector3(3.2, 0.4, 0.0) if view == "side" else Vector3(1.0, 0.9, 3.4)
		cam.look_at_from_position(mid + from, mid)
		cam.make_current()
	p.cmd.aim_dir = Vector3.FORWARD
	await v._settle(40)
	var blade := p.get_active_weapon() as MeleeWeapon
	var presses := {0: 2} if move == "light" else ({0: 26} if move == "heavy" else {0: 2, 34: 2, 68: 2})
	var until := -1
	for tick in 150:
		p.cmd.primary_pressed = presses.has(tick)
		if presses.has(tick):
			p.cmd.primary = true
			until = tick + int(presses[tick])
		if tick == until:
			p.cmd.primary = false
		p.stamina = p.max_stamina
		var shown := blade.swing_arc() >= 0.0 or blade.recover_progress() >= 0.0 or blade._windup_left > 0.0
		if tick > 60 and not shown and tick > int(presses.keys().max()) + 40:
			break
		if (ticks.has(str(tick)) if not ticks.is_empty() else tick % every == 0) and shown:
			await _save(v, dir.path_join("%s_%s_%03d.png" % [id, view, tick]))
		else:
			await v.get_tree().process_frame
	cam.queue_free()
	await v._settle(5)


static func _save(v: Node, path: String) -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	v.get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false
