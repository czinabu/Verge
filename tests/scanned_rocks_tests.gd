extends RefCounted
## The scanned rocks (`PlanetProps.SCANS`, Poly Haven scans thinned by
## `tools/rocks`, and CC0 Blender cliffs built by `tools/blender/props/build_cliffs.py`)
## and Ashfront's shattered moon (Caleb's "planet doom"):
## every rock a kind asks for is there, a metre across and standing on the
## ground like the made ones, and cheap enough to scatter by the hundred;
## the Ashland sky hangs a broken body over the field.
## The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Scanned rocks")
	var worst := 0
	var all_there := true
	var shaped := true
	for kind: String in PlanetProps.SCANS:
		for rock: String in PlanetProps.SCANS[kind]:
			var mesh := PlanetProps._scan_mesh(rock)
			if mesh == null:
				all_there = false
				continue
			var box := mesh.get_aabb()
			var across := maxf(box.size.x, box.size.z)
			shaped = shaped and absf(across - 1.0) < 0.02 and absf(box.position.y) < 0.02
			var arrays := mesh.surface_get_arrays(0)
			worst = maxi(worst, (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3)
			if rock.begins_with("cliff_"):
				var folder := "Rock060" if rock == "cliff_coast" else "Rock051"
				all_there = all_there and ResourceLoader.exists(Planet.surface_path(folder, "Color")) and ResourceLoader.exists(Planet.surface_path(folder, "NormalGL"))
			else:
				var normal := PlanetProps.ROCKS + rock + "_NormalGL.jpg"
				all_there = all_there and ResourceLoader.exists(normal) and ResourceLoader.exists(PlanetProps.ROCKS + rock + "_Color.jpg")
	t.check(all_there, "every scanned rock a kind asks for is there, with its scan")
	t.check(shaped, "each is a metre across and stands on y = 0, like the made ones")
	t.check(worst <= 5200, "and none is heavier than %d triangles (%d)" % [5200, worst])
	var stand_in := true
	for v in PlanetProps.VARIANTS:
		stand_in = stand_in and PlanetProps._scan_of("outcrop", v) != ""
	t.check(stand_in, "an outcrop whose cliff is missing wears another of its kind's scans")
	var ash := PlanetTypes.get_type("ashland")
	t.check(float(ash.sky.get("body1_size", 0.0)) > 0.1 and float(ash.sky.get("body1_cracks", 0.0)) > 0.0,
			"the Ashland sky hangs a shattered moon over the field")
	var outcrops: Array = ash.props.filter(func(e: Dictionary) -> bool: return e["kind"] == "outcrop")
	t.check(not outcrops.is_empty() and float(outcrops[0].get("out", 0.0)) >= 1.0,
			"its rock outcrops stand only past the map's edge, where nobody walks into one")
