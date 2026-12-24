extends RefCounted
## The two frames that are sets of their own (`ArmorModel` "sets") and their
## helmets: the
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
	_helmets(t)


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


## Lacquer and ceramic are smooth and little worn beside a field carrier.
static func _finish(t: Node) -> void:
	for id: String in ["frame_ronin", "frame_apex"]:
		var torso := ArmorModel.torso(SkinScript.frame_weight(id), SkinScript.frame_style(id))
		var stuff := _stuff(torso)
		torso.free()
		t.check(stuff.has("lacquer") and not stuff.has("plate") and stuff["lacquer"].roughness < 0.45,
				"%s: smooth lacquer, no field paint (%s)" % [id, stuff.keys()])
		t.check(SkinScript.frame_style(id)["wear"] < GearShapes.WEAR_USUAL, "%s: less worn than field armor" % id)


## What a merged piece is made of: a material for each kind in it.
static func _stuff(root: Node) -> Dictionary:
	var out := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for group: Array in mi.mesh.get_meta("groups", []):
			var kind := GearShapes.KINDS[GearShapes.kind_of(group[3])]
			out.get_or_add(kind, group[3])
	return out


## Each set's helmet has its picked look's parts, the armor's smooth finish
## and its own metal: gold on the Ronin's.
static func _helmets(t: Node) -> void:
	var parts := {"ronin": ["Lame", "Crest", "Face", "Vent", "Knot"], "apex": ["Channel", "Stripe", "Ear", "ChinPiece", "Fairing"]}
	for mode: String in parts:
		var helmet: Node3D = SkinScript.build_helmet(mode, Color.WHITE, Vector3(0.27, 0.31, 0.31), Color.GRAY)
		var missing := (parts[mode] as Array).filter(func(part: String) -> bool: return not GearShapes.has_part(helmet, part))
		t.check(missing.is_empty(), "the %s helmet has the parts of its look (missing: %s)" % [mode, missing])
		var rough := 1.0
		var gold := false
		for mi: MeshInstance3D in helmet.find_children("*", "MeshInstance3D", true, false):
			for group: Array in mi.mesh.get_meta("groups", []):
				var mat: StandardMaterial3D = group[3]
				if GearShapes.KINDS[GearShapes.kind_of(mat)] == "lacquer":
					rough = minf(rough, mat.roughness)
				gold = gold or (mat.metallic > 0.8 and mat.albedo_color.r > mat.albedo_color.b * 1.8)
		helmet.free()
		t.check(rough < 0.4, "the %s helmet is smooth as its armor (roughness %.2f)" % [mode, rough])
		t.check(gold == (mode == "ronin"), "only the Ronin's helmet is trimmed in gold (%s)" % mode)
