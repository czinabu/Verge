extends RefCounted
## The bought-in hero models (`assets/hero`, see its README.md): the guns
## are retired for our own (the Carbine, the DMR and the Service Pistol now
## wear models built for the game), and the Scrapper rides the
## enduro with a steering front end; without the files each falls back to
## its pack model or the scrambler, quietly. `-- --groups hero_models`
## runs just these.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")


static func run(t: Node) -> void:
	print("Look: hero models")
	# The hero guns are retired: our own models (`own_guns_tests.gd`) took
	# their tags, and no tag picks a bought-in gun any more.
	for hero: String in Look.HERO_GUNS:
		var used := false
		for entry: Array in Look.GUN_MODELS:
			used = used or entry[1] == hero
		t.check(not used, "%s is no longer picked by a tag" % hero)
	var was := Look.enabled
	Look.enabled = true
	for row: Array in [["rifle_carbine", "Verge_Carbine.glb"], ["dmr_longshot", "Verge_Marksman.glb"],
			["pistol_service", "Verge_Pistol.glb"]]:
		var id: String = row[0]
		var gun := Gun.new()
		Loadout._setup_weapon(gun, id, ItemDB.item_stats(id))
		gun.is_sidearm = ItemDB.has_tag(id, "sidearm")
		var holder := Look.weapon_model(gun)
		gun.free()
		var file := str(holder.get_meta("gun_file", "")) if holder != null else ""
		t.check(file == row[1], "%s wears our own %s (%s)" % [id, row[1], file])
		if holder != null:
			t.check(holder.get_node_or_null("Kit") == null and holder.get_node_or_null("Emitter") == null,
					"%s gets no glowing kit or emitter ring" % id)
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
