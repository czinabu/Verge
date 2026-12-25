extends RefCounted
## Checks for what floors and walls pick up from use (`SurfaceDetail`) and for
## the open ground's scans: every scan has its roughness map, every stain its
## picture, a stain sits the right way on floors and walls, bodies and the sun
## stay out of it, the graphics settings switch it, and a server builds none.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	for id: String in PlanetTypes.ids():
		var type := PlanetTypes.get_type(id)
		for layer: String in type.surfaces:
			var folder := str(type.surfaces[layer])
			if folder == "":
				continue
			for map: String in ["Color", "NormalGL", "Roughness"]:
				t.check(ResourceLoader.exists(Planet.surface_path(folder, map)), "%s's %s ground has its %s map" % [id, layer, map])
	for kind: String in SurfaceDetail.STAINS:
		var def: Dictionary = SurfaceDetail.STAINS[kind]
		for key: String in ["tex", "orm"]:
			if def.has(key):
				t.check(ResourceLoader.exists(SurfaceDetail.DIR + str(def[key]) + ".png"), "the %s stain has its %s picture" % [kind, key])

	var floor_turn := SurfaceDetail.facing(Vector3.UP)
	t.check(floor_turn.is_equal_approx(Basis.IDENTITY), "a stain on a floor lies flat")
	for wall: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var turn := SurfaceDetail.facing(wall)
		t.check(turn.y.is_equal_approx(wall) and turn.z.is_equal_approx(Vector3.DOWN) and turn.determinant() > 0.99,
				"a stain on a wall facing %s looks out of it and runs down" % wall)

	var place := Node3D.new()
	t.add_child(place)
	t.check(SurfaceDetail.stain(place, "oil", Vector3.ZERO, Vector3.UP, Vector2.ONE) == null
			and SurfaceDetail.reflect_room(place, Transform3D.IDENTITY, Vector3.ONE) == null
			and place.get_child_count() == 0, "a server lays no stains and captures no rooms")

	# The same with the view on. The settings are put back after.
	var was := [Look.enabled, GameSettings.surface_detail, GameSettings.bounce_light]
	var slab := MeshInstance3D.new()
	var lamp := OmniLight3D.new()
	var sun := DirectionalLight3D.new()
	var body := Actor.new()
	var worn := MeshInstance3D.new()
	body.add_child(worn)
	place.add_child(slab)
	slab.add_child(lamp)
	place.add_child(sun)
	Look.enabled = true
	GameSettings.surface_detail = true
	GameSettings.bounce_light = true
	# Off the tree, so the body does not start living.
	var off_tree := Node3D.new()
	off_tree.add_child(body)
	SurfaceDetail.mark(place)
	SurfaceDetail.mark(off_tree)
	var stain := SurfaceDetail.stain(place, "oil", Vector3(1, 0, 2), Vector3.UP, Vector2(2, 3))
	var room := SurfaceDetail.reflect_room(place, Transform3D.IDENTITY, Vector3(4, 3, 4))
	t.check(slab.layers & SurfaceDetail.PLACE_BIT and slab.layers & 1 and lamp.layers & SurfaceDetail.PLACE_BIT,
			"a place's surfaces and lamps are marked, and still drawn")
	t.check(not worn.layers & SurfaceDetail.PLACE_BIT and not sun.layers & SurfaceDetail.PLACE_BIT,
			"nothing on a body is marked, nor the sun")
	t.check(stain.cull_mask == SurfaceDetail.PLACE_BIT and room.cull_mask == SurfaceDetail.PLACE_BIT,
			"stains and captures touch only the place")
	t.check(room.update_mode == ReflectionProbe.UPDATE_ONCE and not room.interior and not room.enable_shadows,
			"a room is captured once, with its ambient light and no shadows")
	t.check(stain.visible and room.visible, "both show on High")
	GameSettings.surface_detail = false
	GameSettings.bounce_light = false
	SurfaceDetail.fit(t.get_tree())
	t.check(not stain.visible and not room.visible, "both go with the graphics settings")
	Look.enabled = was[0]
	GameSettings.surface_detail = was[1]
	GameSettings.bounce_light = was[2]
	SurfaceDetail.fit(t.get_tree())
	off_tree.free()
	place.queue_free()
	await t.frames(1)
