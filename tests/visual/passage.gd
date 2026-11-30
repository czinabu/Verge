extends RefCounted
## `-- <output_dir> --passage-only`, a mode `visual_check.gd` finds by itself.
## The view between places (`Main._fade_travel`): the lane between worlds
## turned toward each world, as you step in (its flare), while the world
## loads, with the light at its end drawn near, and jumping into it; and the
## plain one on the way home. Add `--worlds`
## to also shoot the lane jumping and clearing onto the real world for the
## first two worlds (slower: each map is built).


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(vc.get_viewport().get_visible_rect().size)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vc.add_child(view)
	var lane := TitleBackdrop.new()
	lane.amber_every = 2
	lane.enclosed = true
	view.add_child(lane)
	var layer := CanvasLayer.new()
	layer.layer = 90
	vc.add_child(layer)
	var cover := ColorRect.new()
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.material = Look.gate_transit(view.get_texture())
	layer.add_child(cover)
	var mat := cover.material as ShaderMaterial
	var targets: Array = [null]
	targets.append_array(Worlds.raid_worlds())
	for world in targets:
		var tag: String = (world as WorldDef).id if world != null else "home"
		var type: PlanetType = (world as WorldDef).planet_type() if world != null else null
		lane.cruise()
		lane.aim(world, Look.gate_color(type))
		Look.aim_gate_transit(mat, type)
		mat.set_shader_parameter("flare", 0.75)
		await vc._settle(3)
		await vc._shot(out_dir.path_join("passage_%s_in.png" % tag))
		mat.set_shader_parameter("flare", 0.0)
		await vc._settle(60)
		await vc._shot(out_dir.path_join("passage_%s_loading.png" % tag))
		await vc._settle(150)
		await vc._shot(out_dir.path_join("passage_%s_near.png" % tag))
		lane.jump_time = 1.0
		lane.jump()
		await vc._settle(32)
		await vc._shot(out_dir.path_join("passage_%s_jump.png" % tag))
		await vc._settle(30)
	if "--worlds" in args:
		var camera := Camera3D.new()
		camera.far = 2000.0
		vc.add_child(camera)
		for world in Worlds.raid_worlds().slice(0, 2):
			var raid := Raid.new()
			vc.add_child(raid)
			raid.start(world, 7)
			camera.look_at_from_position(Vector3(0, 40, 90), Vector3(0, 5, 0))
			camera.make_current()
			lane.cruise()
			lane.aim(world, Look.gate_color(world.planet_type()))
			Look.aim_gate_transit(mat, world.planet_type())
			mat.set_shader_parameter("flare", 0.0)
			cover.color.a = 1.0
			await vc._settle(20)
			lane.jump_time = 0.8
			lane.jump()
			await vc._settle(18)
			mat.set_shader_parameter("flare", 1.0)
			await vc._shot(out_dir.path_join("passage_%s_jump.png" % world.id))
			for clear: float in [0.35, 0.75]:
				cover.color.a = 1.0 - clear
				await vc._settle(2)
				await vc._shot(out_dir.path_join("passage_%s_clearing_%d.png" % [world.id, int(clear * 100)]))
			raid.queue_free()
			await vc._settle(2)
		cover.color.a = 1.0
