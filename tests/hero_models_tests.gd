extends RefCounted
## The bought-in hero models (`assets/hero`, kept out of this public
## repository, see its README.md): the Carbine, the DMR and the Service
## Pistol wear them with their own materials, and the Scrapper rides the
## enduro with a steering front end; without the files each falls back to
## its pack model or the scrambler, quietly. `-- --groups hero_models`
## runs just these.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")


static func run(t: Node) -> void:
	print("Look: hero models")
	for hero: String in Look.HERO_GUNS:
		var fallback: Array = Look.HERO_GUNS[hero]
		t.check(ResourceLoader.exists(Look.WEAPONS + str(fallback[0])),
				"%s falls back to a pack model that is here (%s)" % [hero, fallback[0]])
		var used := false
		for entry: Array in Look.GUN_MODELS:
			used = used or entry[1] == hero
		t.check(used and Look.GUN_MOUNTS.has(hero), "%s is picked by a tag and has its mounts" % hero)
	var was := Look.enabled
	Look.enabled = true
	for row: Array in [["rifle_carbine", "Hero_Rifle.glb"], ["dmr_longshot", "Hero_Marksman.glb"], ["pistol_service", "Hero_Pistol.glb"]]:
		var id: String = row[0]
		var hero: String = row[1]
		var gun := Gun.new()
		Loadout._setup_weapon(gun, id, ItemDB.item_stats(id))
		gun.is_sidearm = ItemDB.has_tag(id, "sidearm")
		var holder := Look.weapon_model(gun)
		gun.free()
		var have := ResourceLoader.exists(Look.HERO + hero)
		var file := str(holder.get_meta("gun_file", "")) if holder != null else ""
		if not have:
			t.check(file == Look.HERO_GUNS[hero][0], "%s wears its pack model while %s is missing (%s)" % [id, hero, file])
			if holder != null:
				holder.free()
			continue
		t.check(file == hero, "%s wears %s" % [id, hero])
		var meshes := holder.find_children("*", "MeshInstance3D", true, false)
		var own := not meshes.is_empty()
		for node in meshes:
			var mesh_node := node as MeshInstance3D
			for i in mesh_node.mesh.get_surface_count():
				var mat := mesh_node.get_active_material(i) as StandardMaterial3D
				own = own and mat != null and mat.albedo_texture != null and mat.normal_enabled
		t.check(own, "%s keeps its own textured materials, no finish or weathering over them" % id)
		t.check(holder.get_node_or_null("Kit") == null and holder.get_node_or_null("Emitter") == null,
				"%s gets no glowing kit or emitter ring" % id)
		var box := Look.model_bounds(holder.get_child(0) as Node3D)
		var length: float = 0.24 if id == "pistol_service" else 0.95 if id == "dmr_longshot" else 0.8
		t.check(absf(maxf(box.size.x, maxf(box.size.y, box.size.z)) - length) < 0.01,
				"%s is fitted to its length (%.3f m)" % [id, maxf(box.size.x, maxf(box.size.y, box.size.z))])
		holder.free()
	Look.enabled = was
	_check_enduro(t)


static func _check_enduro(t: Node) -> void:
	var v = VehicleScript.new()
	v.setup("bike_scrapper")
	t.check(v.body == "enduro", "the Scrapper wears the enduro")
	var model: Node3D = v.build_visual()
	if not ResourceLoader.exists(VehicleModel.ENDURO):
		t.check(model.get_node_or_null("Steer") != null and not model.has_meta("grip_points"),
				"without its file the enduro builds as the scrambler")
	else:
		var steer := model.get_node_or_null("Steer") as Node3D
		t.check(steer != null and steer.get_node_or_null("Fork") != null and steer.get_node_or_null("WheelFront") != null,
				"the enduro's fork and front wheel turn with the steering")
		t.check(model.get_node_or_null("WheelBack/Spin") != null and steer != null and steer.get_node_or_null("WheelFront/Spin") != null,
				"both wheels spin")
		var own := model.find_children("*", "MeshInstance3D", true, false).filter(
				func(m: MeshInstance3D) -> bool: return m.has_meta("own_look"))
		t.check(own.size() >= 5, "the enduro's own parts keep their materials (%d)" % own.size())
		t.check(v.grip_points == VehicleModel.ENDURO_GRIPS, "the rider's hands go on the enduro's own bars")
	model.free()
	v.free()
