extends RefCounted
## Armor cut to the body (Caleb: the design upgraded, and fitted properly):
## the measured bodies it is laid on, the hard plates it is made of
## (`GearShapes.panel`) and the two families of frames he picked, a plate
## carrier on light and medium and a hard shell on heavy.

const ArmorModel := preload("res://core/visual/armor_model.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const Human := preload("res://core/visual/human.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Armor cut to the body")
	_bodies(t)
	_panel(t)
	_families(t)
	_close(t)


## The trunk is measured without the arms hanging beside it (a hand at hip
## height once read as a waist that wide), and is the same from both sides.
static func _bodies(t: Node) -> void:
	var widest := 0.0
	var lopsided := 0.0
	for build: String in Human.BUILDS:
		var hips := BodyFit.bone(build, "Hips").y
		for k in 8:
			var y := hips + 0.05 + k * 0.025
			widest = maxf(widest, BodyFit.reach(build, y, PI * 0.5))
			lopsided = maxf(lopsided, absf(BodyFit.reach(build, y, PI * 0.5) - BodyFit.reach(build, y, -PI * 0.5)))
	t.check(widest < 0.21, "no arm is measured as part of a waist (widest %.3f m from the middle)" % widest)
	t.check(lopsided < 0.02, "a waist measures the same on both sides (%.3f m apart at most)" % lopsided)


## A panel closes onto what it is laid on all round and never sinks past its
## foot; a backing plate shows past its edge.
static func _panel(t: Node) -> void:
	var round_a_pole := func(u: float, v: float) -> Vector3:
		var a := lerpf(-1.0, 1.0, u)
		return Vector3(sin(a) * 0.06, v * 0.1, -cos(a) * 0.06)
	var shape := ArmorModel.bossed(ArmorModel.cut_corners(0.2, 0.2), 0.002, 0.01, 0.8)
	var plate := GearShapes.panel(round_a_pole, shape[0], shape[1], 0.004, -0.002)
	var low := INF
	var high := 0.0
	for p: Vector3 in plate[Mesh.ARRAY_VERTEX]:
		var r := Vector2(p.x, p.z).length()
		low = minf(low, r)
		high = maxf(high, r)
	t.check(absf(low - 0.058) < 0.0015 and absf(high - 0.07) < 0.0015,
			"a plate runs from its foot to its raised face over a curve (%.1f to %.1f mm off it)" % [(low - 0.06) * 1000.0, (high - 0.06) * 1000.0])
	var backing := GearShapes.panel(round_a_pole, shape[0], shape[1], 0.003, -0.002, 0.006)
	t.check(_tall(backing) > _tall(plate) + 0.003, "its backing shows as a rim round it")


## How far a shape reaches from its foot to its top.
static func _tall(shape: Array) -> float:
	var ys := Array(shape[Mesh.ARRAY_VERTEX] as PackedVector3Array).map(func(p: Vector3) -> float: return p.y)
	return ys.max() - ys.min()


## Every light and medium frame is a carrier and every heavy one a shell.
static func _families(t: Node) -> void:
	var right := true
	for id: String in SkinScript.FRAME_LOOKS:
		var style: Dictionary = SkinScript.frame_style(id)
		if style["cut"].has("set"):
			continue
		var weight: String = SkinScript.frame_weight(id)
		var torso := ArmorModel.torso(weight, style)
		var shell := weight == "heavy"
		right = right and GearShapes.has_part(torso, "BackLow") != shell and GearShapes.has_part(torso, "Magazine") != shell \
				and GearShapes.has_part(torso, "Keel") == shell and GearShapes.has_part(torso, "BackBlade") == shell
		torso.free()
	t.check(right, "light and medium frames are plate carriers, heavy ones hard shells")


## The chest plates sit on the chest, not off it: none of a torso stands
## further out than its pouches do, on any build.
static func _close(t: Node) -> void:
	var worst := {}
	for weight: String in ["light", "medium", "heavy"]:
		var style: Dictionary = SkinScript.FRAME_STYLES[SkinScript.WEIGHT_LOOKS[weight]]
		for build: String in Human.BUILDS:
			var torso := ArmorModel.torso(weight, style, build, false)
			var at := BodyFit.bone(build, "Chest")
			for mi: MeshInstance3D in torso.find_children("*", "MeshInstance3D", true, false):
				for v in mi.mesh.get_faces():
					var p := mi.transform * v + at
					var a := atan2(p.x, BodyFit.axis_z() - p.z)
					if absf(a) < 0.9:
						# Off the fullest skin above it, which a plate hangs from.
						var skin := 0.0
						for k in 5:
							skin = maxf(skin, BodyFit.reach(build, p.y + 0.012 * k, a))
						worst[weight] = maxf(worst.get(weight, 0.0), Vector2(p.x, p.z - BodyFit.axis_z()).length() - skin)
			torso.free()
	t.check(worst["light"] < 0.05 and worst["medium"] < 0.05 and worst["heavy"] < 0.062,
			"the front of every frame sits within 5 cm of the chest, a heavy one's thicker plates within 6 (%.0f, %.0f, %.0f mm)" % [worst["light"] * 1000.0, worst["medium"] * 1000.0, worst["heavy"] * 1000.0])
