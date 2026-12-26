extends RefCounted
## Storage worn on the body instead of a backpack (Caleb: the back belongs
## to the flight rigs): pouches on the belt, a drop-leg rig on the left
## thigh, a chest rig over the front and, on the biggest, a small lumbar
## pack low on the back that sits under any rig. Built like the armor
## (`ArmorModel`), laid over the body's measured shape and over the frame
## worn (its weight sets how far out each piece stands), in the frame's
## colours. Every piece is merged into a mesh per material.
##
## `build` returns the pieces by where they hang: "hips" (round the hips
## bone), "chest" (round the chest bone), "thigh" (down the left thigh,
## from the hip joint) and "lumbar" (round the hips bone, low on the back).
## Any may be missing. `size` is the item's "pack_size" (1 to 3).
##
## Load with `const PackModel := preload("res://core/visual/pack_model.gd")`.

const ArmorModel := preload("res://core/visual/armor_model.gd")
const G := preload("res://core/visual/gear_shapes.gd")

## How far out (metres off the skin) the outside of a frame of each weight
## is, over the belt, over the carrier below the chest plate, and over the
## front and outside of the thigh.
const OVER_BELT := {"": 0.016, "light": 0.046, "medium": 0.046, "heavy": 0.046}
const OVER_BELLY := {"": 0.014, "light": 0.03, "medium": 0.032, "heavy": 0.034}
## The same over the sides of the trunk (the cummerbund, a cuirass's side
## plates), where the chest rig's wing pouches go.
const OVER_SIDE := {"": 0.016, "light": 0.026, "medium": 0.042, "heavy": 0.046}
const OVER_THIGH := {"": 0.01, "light": 0.024, "medium": 0.028, "heavy": 0.044}


## What a storage rig of `size` is made of, each tier adding a piece in a
## new place so a load reads from across a field (Caleb's pick, "Tiered"):
## "belt" pouches and a "thigh" rig, then a "chest" rig of mag pouches, then
## "wings" on its sides and a "lumbar" pack. Counts; 0 or missing for none.
static func layout(size: int) -> Dictionary:
	return [
		{"belt": 2, "thigh": 1},
		{"belt": 2, "thigh": 1, "chest": 3},
		{"belt": 2, "thigh": 1, "chest": 3, "wings": 1, "lumbar": 1},
	][clampi(size, 1, 3) - 1]


## Whether a rig of `size` carries mags up front, in place of the frame's
## own row (`ArmorModel.torso`'s `mags`).
static func has_chest(size: int) -> bool:
	return int(layout(size).get("chest", 0)) > 0


## Whether a rig of `size` has a pack on the back (the lumbar), which a
## gun slung on the back is strapped over.
static func has_lumbar(size: int) -> bool:
	return int(layout(size).get("lumbar", 0)) > 0


## The pieces of a rig of `size` over a frame of `weight` ("" none), in
## `style`'s colours (a frame style, `ActorSkin.FRAME_STYLES`), for `build`,
## each by where it is worn. Built once for each look and body, and shared
## after (`GearShapes.cached`).
static func build(size: int, weight: String, style: Dictionary, build_name := "m") -> Dictionary:
	var out := {}
	var made := recipes(size, weight, style, build_name)
	for where: String in made:
		out[where] = G.cached(made[where][0], made[where][1])
	return out


## How `build` makes them: where each is worn -> [key, what builds it], which
## a worker can be given ahead (`GearShapes.prepare`).
static func recipes(size: int, weight: String, style: Dictionary, build_name := "m") -> Dictionary:
	var lay := layout(size)
	var makers := {"hips": _hips, "chest": _chest, "thigh": _thigh, "lumbar": _lumbar}
	var out := {}
	for where: String in makers:
		if where == "hips" or int(lay.get(where, 0)) > 0:
			out[where] = ["pack:%s:%d:%s:%d:%s" % [where, size, weight, str(style).hash(), build_name], func() -> Node3D:
				return (makers[where] as Callable).call(lay, ArmorModel.Kit.new(style), weight, build_name)]
	return out


## The whole rig of `size` laid out as worn on an unarmored body of
## `build`, for showing off the body (the gear room's hooks): each piece
## where its bone is at rest, origin at the hips bone.
static func display(size: int, style: Dictionary, build_name := "m") -> Node3D:
	var root := Node3D.new()
	root.name = "StorageRig"
	var hips := ArmorModel.BodyFit.bone(build_name, "Hips")
	var pieces := build(size, "", style, build_name)
	for where: String in pieces:
		var piece: Node3D = pieces[where]
		root.add_child(piece)
		match where:
			"chest":
				piece.position = ArmorModel.BodyFit.bone(build_name, "Chest") - hips
			"thigh":
				var leg := ArmorModel.Limb.new(build_name, "UpperLeg", -1.0)
				piece.transform = Transform3D(leg.frame.basis, leg.frame.origin - hips)
	return root


## Pouches on the belt, between the frame's own (at its sides and back
## corners), and a slim belt of its own when no frame is worn.
static func _hips(lay: Dictionary, m: ArmorModel.Kit, weight: String, build_name: String) -> Node3D:
	var count := int(lay.get("belt", 0))
	var root := ArmorModel._root("PackBelt")
	var b := ArmorModel.Trunk.new(build_name, "Hips")
	var mid := 0.125
	var gap: float = OVER_BELT[weight]
	if weight == "":
		for half: float in [0.0, PI]:
			ArmorModel.plate(root, "PackBeltBand", b.wrap(0.085, 0.165, half - PI * 0.5, half + PI * 0.5, 0.006), 0.01, m.strap, 16, 2)
		ArmorModel.on(root, "PackBuckle", Vector3(0.06, 0.04, 0.012), m.metal, b.at(mid, 0.0, 0.016), Vector3.FORWARD, 0.004)
	# Free spots on the frame's belt: behind each hip, and the back corners
	# when four are carried.
	var spots: Array = [-1.85, 1.85]
	for i in mini(count, spots.size()):
		var a: float = spots[i]
		var size := Vector3(0.07, 0.085, 0.04)
		ArmorModel.pouch(root, m, size, b.at(mid - 0.02, a, gap), b.out(a))
		# Lit tab, so a full belt reads at a glance.
		ArmorModel.on(root, "PouchTag", Vector3(0.018, 0.005, 0.004), m.dim, b.at(mid - 0.05, a, gap + size.z), b.out(a), 0.001)
	return G.merge(root)


## A chest rig: a placard of mag pouches across the front below the chest
## plate (in place of the frame's own row), wing pouches on the cummerbund,
## and, with no frame, shoulder straps to carry it.
static func _chest(lay: Dictionary, m: ArmorModel.Kit, weight: String, build_name: String) -> Node3D:
	var root := ArmorModel._root("PackChest")
	var b := ArmorModel.Trunk.new(build_name, "Chest")
	var mags := int(lay.get("chest", 3))
	var gap: float = OVER_BELLY[weight]
	# Over the belly, clear of everything the frame has up front: the
	# chest plate (down to f 0.42 on a cuirass, 0.5 otherwise), the top
	# belly lame and the admin pouch above, the belt (to f 0.19) below (`ArmorModel.torso`
	# drops a cuirass's lower lames under a chest rig). Hung as the plate is
	# (`ArmorModel.DRAPE`).
	# A cuirass's top lame reaches down to f 0.35, so its rig sits lower.
	var low := 0.21 if weight == "heavy" else 0.24
	var high := 0.33 if weight == "heavy" else 0.36
	var w := 0.2 + mags * 0.11
	ArmorModel.plate(root, "Placard", b.wrap(low, high, -w, w, gap, 0.0, 0.004, 0.0, ArmorModel.DRAPE), 0.012, m.fabric, 14, 4)
	ArmorModel.plate(root, "PlacardEdge", b.wrap(high - 0.012, high, -w + 0.02, w - 0.02, gap + 0.012, 0.0, 0.0, 0.0, ArmorModel.DRAPE),
			0.004, m.strap, 14, 1)
	var face := gap + 0.014
	for i in mags:
		var a := (i - (mags - 1) * 0.5) * 0.3
		var at := b.at((low + high) * 0.5, a, face, ArmorModel.DRAPE)
		ArmorModel.pouch(root, m, Vector3(0.054, 0.07, 0.032), at, b.out(a))
		ArmorModel.on(root, "Gauge", Vector3(0.02, 0.005, 0.004), m.dim, at + b.out(a) * 0.032 + Vector3(0, -0.012, 0), b.out(a), 0.001)
	if int(lay.get("wings", 0)) > 0:
		for side: float in [-1.0, 1.0]:
			# On the cummerbund's webbing, below a cuirass's side plates.
			var a := side * 1.55
			ArmorModel.pouch(root, m, Vector3(0.06, 0.085, 0.034), b.at(0.3, a, OVER_SIDE[weight], ArmorModel.DRAPE), b.out(a))
	if weight == "":
		# Straps over the shoulders to a band round the back at the
		# placard's height, its ends meeting the placard's.
		var joint := absf(ArmorModel.BodyFit.bone(build_name, "UpperArm").x)
		for side: float in [-1.0, 1.0]:
			var from := Vector3(side * joint * 0.55, b.y(0.8), ArmorModel.BodyFit.axis_z())
			var strap := func(u: float, v: float) -> Vector3:
				var phi := lerpf(0.4, PI - 0.5, v)
				return b.cast(from + Vector3((u - 0.5) * 0.04, 0.0, 0.0), Vector3(0.0, sin(phi), -cos(phi)), 0.006)
			ArmorModel.plate(root, "RigStrap", strap, 0.006, m.strap, 2, 14)
		ArmorModel.plate(root, "RigBand", b.wrap(high - 0.04, high, w, TAU - w, gap, 0.0, 0.0, 0.0, ArmorModel.DRAPE), 0.006, m.strap, 16, 1)
	return G.merge(root)


## A drop-leg rig down the outside of the left thigh: a platform held by
## two straps round the leg, one pouch or two stacked.
static func _thigh(lay: Dictionary, m: ArmorModel.Kit, weight: String, build_name: String) -> Node3D:
	var root := ArmorModel._root("PackThigh")
	var leg := ArmorModel.Limb.new(build_name, "UpperLeg", -1.0)
	var gap: float = OVER_THIGH[weight]
	var a := -PI * 0.5 - 0.15
	var count := int(lay.get("thigh", 1))
	var top := 0.2
	var bottom := 0.5
	ArmorModel.plate(root, "Platform", leg.wrap(top, bottom, a, 0.42, gap), 0.008, m.strap, 8, 5)
	# Round the outside half of the leg only, clear of the other thigh.
	for t: float in [top + 0.06, bottom - 0.06]:
		ArmorModel.plate(root, "LegStrap", leg.wrap(t, t + 0.035, a, 1.2, gap - 0.004), 0.006, m.strap, 12, 1)
	var outward := (leg.at(0.3, a, 1.0) - leg.at(0.3, a, 0.0)).normalized()
	for k in count:
		var t := lerpf(top + 0.13, bottom - 0.13, 0.0 if count == 1 else float(k))
		var at := leg.at(t, a, gap + 0.008)
		ArmorModel.pouch(root, m, Vector3(0.075, 0.11, 0.035), at, outward)
	return G.merge(root)


## A small pack low on the back, below a flight rig's harness and over the
## belt: a curved body, a lid, compression straps and grab handle.
static func _lumbar(_lay: Dictionary, m: ArmorModel.Kit, _weight: String, build_name: String) -> Node3D:
	var root := ArmorModel._root("PackLumbar")
	var b := ArmorModel.Trunk.new(build_name, "Hips")
	# Built snug over a bare belt (`_hips`' band): `ActorSkin._fit_worn`
	# moves it back over a frame's belt and back plate, before a flight
	# rig is fitted over it.
	var gap := 0.02
	var half := 0.45
	var high := 0.34
	var low := 0.1
	var thick := 0.065
	ArmorModel.plate(root, "Lumbar", b.wrap(low, high, PI - half, PI + half, gap, 0.0, 0.012), thick, m.fabric, 14, 6)
	ArmorModel.plate(root, "LumbarLid", b.wrap(high - 0.05, high + 0.008, PI - half + 0.03, PI + half - 0.03, gap + thick - 0.004, 0.0, 0.012),
			0.012, m.strap, 14, 2)
	for x: float in [-0.2, 0.2]:
		ArmorModel.plate(root, "Compression", b.wrap(low + 0.01, high - 0.02, PI + x - 0.025, PI + x + 0.025, gap + thick + 0.012, 0.0, 0.0),
				0.005, m.strap, 1, 6)
	ArmorModel.on(root, "LumbarTag", Vector3(0.05, 0.008, 0.004), m.dim, b.at(high - 0.12, PI, gap + thick + 0.014), b.out(PI), 0.001)
	return G.merge(root)
