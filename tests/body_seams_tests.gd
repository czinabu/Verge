extends RefCounted
## Where a body's parts meet (`SuitShape._recut`): the collar and the waist
## are clean lines, the boot's drawing moves with its shape, brows keep a
## natural colour under dyed hair, and the bodies' textures are compressed.

const Human := preload("res://core/visual/human.gd")
const SuitShape := preload("res://core/visual/suit_shape.gd")
const BootShape := preload("res://core/visual/boot_shape.gd")


static func run(t: Node) -> void:
	for build: String in Human.BUILDS:
		var rig: Node = (load(Human.rig_path(build)) as PackedScene).instantiate()
		var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		var hem := skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin.y + SuitShape.WAIST
		var rests := {}
		var whole := true
		for part: String in SuitShape.CUT_PARTS:
			var bare := (skeleton.find_child(part, false, false) as MeshInstance3D).mesh
			var path := SuitShape.baked_path(build, part)
			var mesh := load(path) as ArrayMesh if ResourceLoader.exists(path) else null
			whole = whole and mesh != null and mesh.get_surface_count() == bare.get_surface_count()
			if whole:
				rests[part] = _rest(mesh.surface_get_arrays(SuitShape._skin_surface(bare)))
		t.check(whole, "build %s: every part is baked with all its surfaces" % build)
		if whole:
			var low := INF
			var high := -INF
			for p: Vector3 in rests["PartBody"]:
				low = minf(low, p.y if absf(p.x) < 0.25 else INF)
			for p: Vector3 in rests["PartLegs"]:
				high = maxf(high, p.y)
			t.check(absf(low - hem) < 0.001 and absf(high - hem) < 0.001,
					"build %s: the top ends and the legs begin on one level line (%.4f, %.4f at %.4f)" % [build, low, high, hem])
			var legs_low := INF
			var feet_high := -INF
			for p: Vector3 in rests["PartLegs"]:
				legs_low = minf(legs_low, p.y)
			for p: Vector3 in rests["PartFeet"]:
				feet_high = maxf(feet_high, p.y)
			t.check(absf(legs_low - SuitShape.ANKLE) < 0.001 and absf(feet_high - SuitShape.ANKLE) < 0.001,
					"build %s: the legs end and the feet begin on one level line" % build)
			var line := SuitShape._collar(rests["PartHead"], rests["PartBody"])
			var under := 0.0
			for p: Vector3 in rests["PartHead"]:
				under = maxf(under, line.x + line.y * p.z - p.y)
			t.check(under < 0.001, "build %s: no skin hangs under the collar's line (%.4f)" % [build, under])
		# The boot's rest places follow its shape.
		var foot := skeleton.find_child(BootShape.PART, false, false) as MeshInstance3D
		var was := foot.mesh.surface_get_arrays(0)
		var made := BootShape.make(foot).surface_get_arrays(0)
		var apart := 0.0
		var was_rest := _rest(was)
		var made_rest := _rest(made)
		for v in made_rest.size():
			apart = maxf(apart, ((made_rest[v] - was_rest[v])
					- (made[Mesh.ARRAY_VERTEX][v] - was[Mesh.ARRAY_VERTEX][v])).length())
		t.check(apart < 0.001, "build %s: the boot is drawn from its own shape, not the bare toes (%.4f)" % [build, apart])
		rig.free()
		var loose: Array[String] = []
		for entry in ResourceLoader.get_dependencies(Human.rig_path(build)):
			var texture := load(entry.get_slice("::", entry.get_slice_count("::") - 1)) as Texture2D
			if texture != null and not texture.get_image().is_compressed():
				loose.append(texture.resource_path)
		t.check(loose.is_empty(), "build %s: its textures are compressed in video memory %s" % [build, loose])

	var dyed := Human.sanitize({"build": "m", "hair": Human.HAIR_NAMES.find("Blue")})
	t.check(Human.color_for(dyed, "head", "MI_Hair_1", true)["color"] == Human.NATURAL_HAIR
			and Human.color_for(dyed, "head", "MI_Hair_1")["color"] == dyed_color(dyed),
			"dyed hair leaves the brows and lashes a natural colour")
	t.check(Human.BROW_COLORS.size() == Human.HAIR_COLORS.size(), "every hair colour has its brows")


static func dyed_color(look: Dictionary) -> Color:
	return Human.HAIR_COLORS[look["hair"]]


## Each vertex's place on the bare body (CUSTOM0).
static func _rest(arrays: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var marks: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var per := marks.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for v in range(0, marks.size(), per):
		out.append(Vector3(marks[v], marks[v + 1], marks[v + 2]))
	return out
