extends RefCounted
## `--gun-surface-only`, a mode `visual_check.gd` finds by itself: the worn
## surface of our own guns (`Look.gun_surface`) close up on the Test Range,
## in the hands and from the eyes.
##
##   visual_check.tscn -- <dir> --gun-surface-only [--guns id,id]
##       [--with id,id] [--views left,right,first,aimed] [--tag before]
##       [--wear 0.5] [--grime 0.5]
##
## saves `<dir>/gun_surface/<tag>/<gun>_<view>.png`. `--with` fits
## attachments; `--wear` and `--grime` try another amount on every gun.

const RangeShots := preload("res://tests/visual/range.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const GUNS := ["rifle_carbine", "pistol_service"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var guns := Array(RangeShots._arg(args, "--guns", ",".join(GUNS)).split(",", false))
	var views := Array(RangeShots._arg(args, "--views", "left,right,first,aimed").split(",", false))
	var fitted := Array(RangeShots._arg(args, "--with", "").split(",", false))
	var dir := out_dir.path_join("gun_surface").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for id: String in guns:
		RenderingServer.render_loop_enabled = false
		var staged: Dictionary = await RangeShots.stage(v, [id] + fitted)
		# Software drawing starts on Lowest, which lays no fine detail on gear.
		GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
		GameSettings.apply_graphics()
		for param: String in ["wear", "grime"]:
			var amount := RangeShots._arg(args, "--" + param, "")
			if amount != "":
				for mat: ShaderMaterial in Look._gun_surfaces.values():
					mat.set_shader_parameter(param, float(amount))
		var p: Actor = staged.player
		p.set_physics_process(true)
		(staged.hud as CanvasLayer).visible = false
		var controller: PlayerController = staged.controller
		if ItemDB.has_tag(id, "power"):
			Loadout.set_power(p, id)
			await v._settle(90)
		var gun := p.get_active_weapon() as Gun
		if gun == null:
			print("gun surface: %s drew no gun" % id)
			continue
		var cam := Camera3D.new()
		cam.fov = 45.0
		cam.near = 0.02
		(staged.raid as Node).add_child(cam)
		for view: String in views:
			var eyes := view in ["first", "aimed"]
			controller.view_mode = PlayerController.ViewMode.FIRST if eyes else PlayerController.ViewMode.THIRD
			p.cmd.secondary = view == "aimed"
			gun._aiming = p.cmd.secondary
			gun._aim_in = 1.0 if p.cmd.secondary else 0.0
			if eyes:
				controller.camera.make_current()
			else:
				# A body out of view is seldom posed, so look at it first.
				cam.global_position = p.global_position + p.global_basis * Vector3(0, 1.3, -1.6)
				cam.look_at(p.global_position + Vector3.UP * 1.2)
				cam.make_current()
			await v._settle(90)
			RenderingServer.render_loop_enabled = true
			await v._settle(3)
			if not eyes:
				# Where the hands hold it now, not where it is parked.
				var side := -1.0 if view == "left" else 1.0
				var drawn := Transform3D.IDENTITY
				if p.hand.has_meta("shown_local"):
					drawn = p.global_transform * (p.hand.get_meta("shown_local") as Transform3D) * p.hand.global_transform.affine_inverse()
				var box := AABB()
				for mesh: MeshInstance3D in gun.visual.find_children("*", "MeshInstance3D", true, false):
					if mesh.is_visible_in_tree() and mesh.mesh != null:
						var part := drawn * mesh.global_transform * mesh.get_aabb()
						box = part if box.size == Vector3.ZERO else box.merge(part)
				var at := box.get_center()
				var far := maxf(box.size.length() * 0.75, 0.32)
				cam.global_position = at + p.global_basis * (Vector3(side, 0.28, -0.42).normalized() * far)
				cam.look_at(at)
				await v._settle(1)
			await RenderingServer.frame_post_draw
			v.get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [id, view]))
			RenderingServer.render_loop_enabled = false
		RenderingServer.render_loop_enabled = true
		(staged.raid as Node).queue_free()
		await v._settle(2)
	print("saved ", dir)
