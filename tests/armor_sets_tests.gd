extends RefCounted
## The two frames that are sets of their own (`ArmorModel` "sets"): the
## Ronin's lopsided samurai armor and the Apex's racing shells (Caleb's picks).

const ArmorModel := preload("res://core/visual/armor_model.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const Human := preload("res://core/visual/human.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Armor sets: Ronin and Apex")
	_looks(t)
	_close(t)
	_finish(t)


static func _looks(t: Node) -> void:
	var ronin: Dictionary = SkinScript.frame_style("frame_ronin")
	var apex: Dictionary = SkinScript.frame_style("frame_apex")
	var guards := {}
	for out: float in [-1.0, 1.0]:
		var pad := ArmorModel.pauldron("medium", ronin, out)
		guards[out] = GearShapes.has_part(pad, "Guard0") and GearShapes.has_part(pad, "Guard3")
		pad.free()
		var cap := ArmorModel.pauldron("light", apex, out)
		t.check(not GearShapes.has_part(cap, "Guard0"), "an Apex shoulder has no hanging guard")
		cap.free()
	t.check(guards[-1.0] and not guards[1.0], "the Ronin's big guard hangs on the left shoulder, the sword arm's stays clear")
	var kit := false
	for look: Array in [["medium", ronin], ["light", apex]]:
		var torso := ArmorModel.torso(look[0], look[1])
		kit = kit or GearShapes.has_part(torso, "Magazine") or GearShapes.has_part(torso, "Keel")
		torso.free()
	t.check(not kit, "neither wears a carrier's pouches or a hard shell's spine")


## Off the fullest skin above it, which a plate hangs from.
static func _close(t: Node) -> void:
	var worst := {}
	for id: String in ["frame_ronin", "frame_apex"]:
		for build: String in Human.BUILDS:
			var torso := ArmorModel.torso(SkinScript.frame_weight(id), SkinScript.frame_style(id), build, false)
			var at := BodyFit.bone(build, "Chest")
			for mi: MeshInstance3D in torso.find_children("*", "MeshInstance3D", true, false):
				for v in mi.mesh.get_faces():
					var p := mi.transform * v + at
					var a := atan2(p.x, BodyFit.axis_z() - p.z)
					if absf(a) < 0.9:
						var skin := 0.0
						for k in 5:
							skin = maxf(skin, BodyFit.reach(build, p.y + 0.012 * k, a))
						worst[id] = maxf(worst.get(id, 0.0), Vector2(p.x, p.z - BodyFit.axis_z()).length() - skin)
			torso.free()
	t.check(worst["frame_ronin"] < 0.04 and worst["frame_apex"] < 0.04,
			"both lie closer to the chest than a plate carrier (%.0f and %.0f mm at most)" % [worst["frame_ronin"] * 1000.0, worst["frame_apex"] * 1000.0])


## Lacquer and ceramic are smooth while whole, and wear as plate once hit.
static func _finish(t: Node) -> void:
	for id: String in ["frame_ronin", "frame_apex"]:
		var torso := ArmorModel.torso(SkinScript.frame_weight(id), SkinScript.frame_style(id))
		var plates := 0
		var textured := 0
		var edges := false
		for mi: MeshInstance3D in torso.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s) as StandardMaterial3D
				if mat == null or not mat.has_meta("finish") or (mat.get_meta("finish") as Array)[0] != "plate":
					continue
				plates += 1
				textured += 1 if mat.albedo_texture != null else 0
				var colors: Variant = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
				edges = edges or (colors is PackedColorArray and (colors as PackedColorArray).has(GearShapes.ON_EDGE))
		torso.free()
		t.check(plates > 0 and textured == 0, "%s: smooth plate, no chipped paint while whole" % id)
		t.check(edges, "%s: its plate edges are marked, so hits wear them first" % id)
