extends RefCounted
## Where worn gear can go without sinking into the body or what is already
## worn over it: the outside of everything on a body at rest, in the actor's
## frame (feet at 0, front -Z, metres), as `ActorSkin` puts the gear on.
## The body's skin comes from its measurements (`body_fit.gd`) and the
## armor from its meshes, worked out once per build and frame in the body's
## measured metres and read scaled and moved to where this body stands;
## each piece of gear placed so far is added as points over its faces, or
## over the boxes round its meshes, which is cheap and never smaller than it
## (`read`).
##
## It keeps three height maps of that outside on a `CELL` grid: how far back
## it reaches over each spot of the back (x, y), and how far out to the
## right and to the left over each spot of the sides (y, z). A piece of gear
## is pushed straight back, or out to one side, until every point of it is
## `clear` beyond the outside (`back_gap`, `side_gap`), then added to it,
## so the next piece goes over it. A strap is laid over the top of a
## shoulder by casting in from outside until it meets the outside
## (`cast_in`), and a cuff round a leg opened until it clears (`widen`).
##
## A whole kit's fit is worked out in one go (`work_out`) from what
## `ActorSkin._ask_fit` read off the body (`Kit`): numbers only, so it runs
## on another thread. On the game's own, the first soldier of an arrival
## cost 75 ms of one frame and every new kit after them 13 or more.
## View only.
##
## Load with `const WornFit := preload("res://core/visual/worn_fit.gd")`.

const BodyFit := preload("res://core/visual/body_fit.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")
const RigModel := preload("res://core/visual/rig_model.gd")

const CELL := 0.01
## How far apart points are taken over a face.
const STEP := 0.012
## How far apart points are taken over a box round a piece of gear.
const BOX_STEP := 0.03
## How far apart the points a cloud keeps (`_cloud_of`) are, at least.
const THIN := 0.008
## How many cells round each point of gear a gap reads the outside over:
## enough to cover the space between box points however the box is turned
## (a gun slung across the back), so no ridge slips between them. Points
## as close as a cloud's need only 1.
const SPREAD := 2
const NEAR: Array[Vector3i] = [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

## Back: Vector2i(x, y) -> furthest +Z; front the same -Z. Right: Vector2i(y, z) -> furthest
## +X. Left: Vector2i(y, z) -> furthest -X. `solid`: every cell something
## is in, for casting. `all`: every point added. Gear only; the body and
## armor's are in `base`.
var back := {}
var front := {}
var right := {}
var left := {}
var solid := {}
var all := PackedVector3Array()

## The body and its armor: maps in the body's measured metres, and how
## they are read here (actor = measured * `scale` + `shift`).
var base := {}
var scale := 1.0
var shift := Vector3.ZERO

## Each build's skin at rest, measured metres: {"back", "right", "left",
## "solid" (as above), "legs" (points round both legs)}; and each build's
## with a frame's armor on it, by "build|frame" ("legs" then has the armor's
## points too).
static var _bodies := {}
static var _bases := {}
## Held while those, or `_clouds`, are looked in or added to: fits are worked
## out on several threads.
static var _lock := Mutex.new()


## A piece of gear as it hangs, read off the scene (`read`) so that its
## points can be worked out on any thread.
class Hung:
	## Where it hangs, actor frame.
	var at := Transform3D.IDENTITY
	## What it is made of (`_shape_key`), for a cloud worked out once; "" for
	## the boxes round its meshes.
	var key := ""
	## Each shown mesh of it: its corners, faces and place in it, or the box
	## round it and its place. Left empty where its cloud is known already.
	var parts: Array = []


## What a body wears that has to fit (`work_out`), and how far each thing
## stands off what is under it.
class Kit:
	var build := "m"
	var frame := ""
	var scale := 1.0
	var shift := Vector3.ZERO
	## The frame's plates, unless this build has been met in it (`knows`).
	var armor: Array[Hung] = []
	## The storage rig's chest piece goes on before the pack, its belt and
	## thigh pieces after the flight rig.
	var chest: Array[Hung] = []
	var low: Array[Hung] = []
	var pack: Array[Hung] = []
	## The flight rig on the back, without its own straps, and where it hangs.
	var has_rig := false
	var rig: Array[Hung] = []
	var rig_at := Vector3.ZERO
	## Whether the rig docks to an armor's back plate (`_strap_paths`).
	var docked := false
	## Where each boot thruster stands.
	var boots: Array[Vector3] = []
	## Each stowed weapon, in order: [where it goes ("rail", "back", "right",
	## "left"), its pieces].
	var stowed: Array = []
	## The helmet as it hangs on its clip.
	var clip: Array[Hung] = []
	var worn_clear := 0.0
	var rig_clear := 0.0
	var hip_clear := 0.0
	var strap_clear := 0.0
	var strap_over_x := 0.0
	var strap_dock_drop := 0.0
	var boot_parting := 0.0


## A body of `build`, `body_scale` its size against its measurements and
## `body_shift` where it stands against them, wearing frame `frame` (a key,
## "" for none), whose plates are `armor`: read the first time that build
## and frame are met (`knows`).
func _init(build: String, frame: String, body_scale: float, body_shift: Vector3, armor: Array[Hung]) -> void:
	scale = body_scale
	shift = body_shift
	if frame == "":
		base = body(build)
		return
	var key := BodyFit.build_of(build) + "|" + frame
	_lock.lock()
	var known: Variant = _bases.get(key)
	_lock.unlock()
	if known == null:
		var maps: Dictionary = body(build).duplicate(true)
		var raw := PackedVector3Array()
		for p in points_of(armor):
			raw.append((p - shift) / scale)
		_fill(maps["back"], maps["front"], maps["right"], maps["left"], maps["solid"], raw)
		# A packed array is a value: append to a copy and put it back.
		var legs: PackedVector3Array = maps["legs"]
		legs.append_array(raw)
		maps["legs"] = legs
		known = maps
		_lock.lock()
		_bases[key] = maps
		_lock.unlock()
	base = known


## The bare body of `build` (`_measure`), worked out once. Any thread.
static func body(build: String) -> Dictionary:
	build = BodyFit.build_of(build)
	_lock.lock()
	var known: Variant = _bodies.get(build)
	_lock.unlock()
	if known == null:
		known = _measure(build)
		_lock.lock()
		_bodies[build] = known
		_lock.unlock()
	return known


## Whether a body of `build` wearing `frame` has been met.
static func knows(build: String, frame: String) -> bool:
	_lock.lock()
	var known := frame == "" or _bases.has(BodyFit.build_of(build) + "|" + frame)
	_lock.unlock()
	return known


## The points of all of `pieces`, actor frame.
static func points_of(pieces: Array[Hung]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for piece in pieces:
		if piece.key != "":
			out.append_array(piece.at * _cloud_of(piece.key, piece.parts))
			continue
		for part: Array in piece.parts:
			box_points(part[0], piece.at * (part[1] as Transform3D), out)
	return out


## The trunk all round and the legs down to the ankle, as maps.
static func _measure(build: String) -> Dictionary:
	var maps := {"back": {}, "front": {}, "right": {}, "left": {}, "solid": {}, "legs": PackedVector3Array()}
	var points := PackedVector3Array()
	var y := BodyFit.trunk_low()
	var high := BodyFit.trunk_top(build)
	while y <= high:
		for i in 64:
			points.append(BodyFit.trunk_point(build, y, TAU * i / 64.0))
		y += 0.01
	var legs := PackedVector3Array()
	for out: float in [-1.0, 1.0]:
		for part: String in ["UpperLeg", "LowerLeg"]:
			var limb := ArmorModel.Limb.new(build, part, out)
			var length := BodyFit.limb_length(build, part)
			var along := 0.0
			while along <= length:
				for i in 32:
					legs.append(limb.frame * BodyFit.limb_point(build, part, along, TAU * i / 32.0, out))
				along += 0.015
	points.append_array(legs)
	_fill(maps["back"], maps["front"], maps["right"], maps["left"], maps["solid"], points)
	maps["legs"] = legs
	return maps


static func _fill(b: Dictionary, f: Dictionary, r: Dictionary, l: Dictionary, s: Dictionary, points: PackedVector3Array) -> void:
	for p in points:
		var bk := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		b[bk] = maxf(b.get(bk, -INF), p.z)
		f[bk] = minf(f.get(bk, INF), p.z)
		var sk := Vector2i(floori(p.y / CELL), floori(p.z / CELL))
		r[sk] = maxf(r.get(sk, -INF), p.x)
		l[sk] = minf(l.get(sk, INF), p.x)
		s[Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))] = true


func add_points(points: PackedVector3Array) -> void:
	all.append_array(points)
	_fill(back, front, right, left, solid, points)


## Works out where everything in `kit` goes, piece by piece from the body
## out: {"rig", "pack", "clip" (actor frame moves), "stowed" (one move per
## weapon in order), "straps" (each strap's points and which way is out,
## actor frame), "widen" (for each boot thruster, how far the leg reaches
## toward each side of its shell at each height, and how far it may go
## toward the other leg, for `RigModel.fit_shell`)}. Numbers only: any thread.
static func work_out(kit: Kit) -> Dictionary:
	var shape := new(kit.build, kit.frame, kit.scale, kit.shift, kit.armor)
	var out := {"rig": Vector3.ZERO, "pack": Vector3.ZERO, "clip": Vector3.ZERO, "stowed": [], "straps": [], "widen": []}
	# The storage rig's belt, chest and thigh pieces are built over the frame:
	# what is fitted after goes over them. The chest rig (with no frame, its
	# straps run down the back) and the lumbar pack before a rig's harness;
	# the belt and thigh pieces after it, so belt pouches behind the hips
	# never push a harness (and the straps laid down the chest) back.
	shape.add_points(points_of(kit.chest))
	if not kit.pack.is_empty():
		# The lumbar pack, snug on the frame's belt and back plate, under a
		# flight rig's harness (Caleb's "Tiered" pick): the rig goes over it,
		# never the pack out behind the rig (playtest: it hung a hand's width
		# off the back). Over its faces: it curves round the body.
		var points := points_of(kit.pack)
		out["pack"] = Vector3(0.0, 0.0, shape.back_gap(points, kit.worn_clear))
		shape.add_points(_moved(points, out["pack"]))
	var rig_move := Vector3.ZERO
	if kit.has_rig:
		var straps := shape._strap_paths(kit)
		out["straps"] = straps
		for strap: Array in straps:
			shape.add_points(strap[0])
		var points := points_of(kit.rig)
		rig_move = Vector3(0.0, 0.0, shape.back_gap(points, kit.worn_clear + kit.rig_clear))
		out["rig"] = rig_move
		shape.add_points(_moved(points, rig_move))
	# A boot thruster's shell is laid on the leg and anything on it, each
	# flat side as far out as the leg reaches there, and stops short of the
	# middle between the feet, so the two never meet.
	var widen := []
	for at in kit.boots:
		var rings := []
		for up in RigModel.SHELL_UP:
			rings.append(shape.reach_round(at, at.y + up - 0.012, at.y + up + 0.01, RigModel.FACETS, 0.11))
		widen.append([rings, absf(at.x) - kit.boot_parting])
	out["widen"] = widen
	shape.add_points(points_of(kit.low))
	# What is clamped to the rig's rails goes with it.
	var moves := {}
	for i in kit.stowed.size():
		if kit.stowed[i][0] == "rail":
			moves[i] = rig_move
			shape.add_points(_moved(points_of(kit.stowed[i][1]), rig_move))
	for kind: String in ["back", "right", "left"]:
		var side := 1.0 if kind == "right" else -1.0
		for i in kit.stowed.size():
			if kit.stowed[i][0] != kind:
				continue
			var points := points_of(kit.stowed[i][1])
			var move := Vector3(0.0, 0.0, shape.back_gap(points, kit.worn_clear, 1)) if kind == "back" \
					else Vector3(side * shape.side_gap(points, side, kit.hip_clear, 1), 0.0, 0.0)
			moves[i] = move
			shape.add_points(_moved(points, move))
	for i in kit.stowed.size():
		(out["stowed"] as Array).append(moves.get(i, Vector3.ZERO))
	if not kit.clip.is_empty():
		# The helmet as it hangs on its clip, off the left hip. Over its
		# faces: round, the box round it would hold it well off.
		out["clip"] = Vector3(-shape.side_gap(points_of(kit.clip), -1.0, kit.hip_clear, 1), 0.0, 0.0)
	return out


static func _moved(points: PackedVector3Array, by: Vector3) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, by) * points


## A back rig's two shoulder straps over the body as worn: from under the
## harness plate up the back, over the top of the shoulder and down the
## chest, laid on whatever is there by casting in from outside. Each is
## [points, out] in the actor's frame.
func _strap_paths(kit: Kit) -> Array:
	var axis := BodyFit.axis_z() * scale + shift.z
	var top := BodyFit.bone(kit.build, "Neck").y * scale + shift.y - 0.06
	var back_low := kit.rig_at.y + RigModel.HARNESS_TOP - 0.06
	var front_low := top - 0.24
	# Over armor the rig docks to the carrier's back plate: the straps run
	# up the back and clip on under its collar. Over the shoulder they stood
	# up off the collar's rim beside the jaw (Caleb's find).
	var back_top := maxf(top - kit.strap_dock_drop, back_low + 0.08) if kit.docked else top
	var shoulder_x := absf(BodyFit.bone(kit.build, "UpperArm.L").x) * scale
	var over_x := clampf(shoulder_x * 0.56, 0.085, kit.strap_over_x)
	var paths := []
	for side: float in [-1.0, 1.0]:
		var x := side * RigModel.STRAP_X
		var over := side * over_x
		var points := PackedVector3Array()
		var outs := PackedVector3Array()
		# Up the back from under the harness plate, spreading out to cross
		# the shoulder.
		var half := RigModel.STRAP_WIDTH * 0.5
		var y := back_low
		while y < back_top:
			var at_x := x if kit.docked else lerpf(x, over, clampf((y - back_low) / maxf(top - back_low, 0.01), 0.0, 1.0))
			points.append(Vector3(at_x, y, surface_z(at_x - half, at_x + half, y, 1.0, kit.strap_clear, axis)))
			outs.append(Vector3.BACK)
			y += 0.02
		if kit.docked:
			paths.append([points, outs, false])
			continue
		x = over
		# Over the shoulder, back to front.
		var reach := PackedFloat32Array()
		var dirs := PackedVector3Array()
		for i in 29:
			var phi := lerpf(0.0, PI, i / 28.0)
			dirs.append(Vector3(0.0, sin(phi), cos(phi)))
			reach.append(_strap_cast(Vector3(x, top, axis), dirs[i], kit.strap_clear))
		# A ray that slips through a gap in a thin collar would pull the
		# strap in through it, and one that meets a fold sends it out: the
		# dips are filled from their neighbours a few times over, so the
		# strap lies in one smooth curve over the top, never a sawtooth that
		# shows its edges (Caleb's find), and never sinks in.
		for pass_i in 4:
			var filled := reach.duplicate()
			for i in range(1, reach.size() - 1):
				filled[i] = maxf(reach[i], (reach[i - 1] + reach[i] * 2.0 + reach[i + 1]) * 0.25)
			reach = filled
		for i in reach.size():
			var r := reach[i]
			points.append(Vector3(x, top, axis) + dirs[i] * r)
			outs.append(dirs[i])
		# Straight down the chest to the buckle.
		y = top - 0.02
		while y > front_low:
			var at_x := over
			points.append(Vector3(at_x, y, surface_z(at_x - half, at_x + half, y, -1.0, kit.strap_clear, axis)))
			outs.append(Vector3.FORWARD)
			y -= 0.02
		paths.append([points, outs, true])
	return paths


## How far along the ray from `from` along `dir` a strap crosses it, `clear`
## off what is there: as far out as its widest reach across, so neither edge
## sinks in where the surface under it curves.
func _strap_cast(from: Vector3, dir: Vector3, clear: float) -> float:
	var best := -INF
	for k in 3:
		var off := Vector3.RIGHT * RigModel.STRAP_WIDTH * (k / 2.0 - 0.5)
		best = maxf(best, (cast_in(from + off, dir, 0.4, clear) - from - off).dot(dir))
	return best


## Reads `root` as it hangs at `at` (actor frame): over the faces of every
## shown mesh under it when `faces`, else the boxes round them, a stand-in
## for gear that is never smaller than it and cheap to take. Meshes named in
## `skip` (or under a node so named) are left out, and hidden ones; `root`
## itself counts as shown: a weapon in hand still has its place. It should
## not be scaled itself. On the game's own thread.
static func read(root: Node3D, at: Transform3D, skip: Array = [], faces := false) -> Hung:
	var out := Hung.new()
	out.at = at
	if not faces:
		_read_boxes(root, Transform3D.IDENTITY, skip, out.parts, true)
		return out
	out.key = _shape_key(root, Transform3D.IDENTITY, skip, true)
	_lock.lock()
	var known := _clouds.has(out.key)
	_lock.unlock()
	if not known:
		_read_faces(root, Transform3D.IDENTITY, skip, out.parts, true)
	return out


## Points over the faces of the meshes read into `parts`, thinned to one a
## few millimetres apart, worked out once for each shape (`key`): a weapon
## model is the same wherever it hangs. Any thread.
static func _cloud_of(key: String, parts: Array) -> PackedVector3Array:
	_lock.lock()
	var known: Variant = _clouds.get(key)
	_lock.unlock()
	if known != null:
		return known
	var seen := {}
	var out := PackedVector3Array()
	for p in _over_faces(parts):
		var cell := Vector3i(floori(p.x / THIN), floori(p.y / THIN), floori(p.z / THIN))
		if not seen.has(cell):
			seen[cell] = true
			out.append(p)
	_lock.lock()
	_clouds[key] = out
	_lock.unlock()
	return out


static var _clouds := {}


## Whether a node (and what is under it) is not measured: named in `skip`,
## or hidden. Armor hidden because it is drawn skinned to the body instead
## (`LAID`, `ActorSkin._finish_laying`) is still there, so it counts: left
## out, a rig fitted after the armor was laid sank through its back plate.
static func _left_out(node: Node, skip: Array, shown: bool) -> bool:
	if str(node.name) in skip:
		return true
	return not shown and node is Node3D and not (node as Node3D).visible and not node.has_meta(LAID)


## The mark on a hung armor piece whose skinned copy is drawn in its place.
const LAID := "laid_on_body"


## What `_read_faces` would read under `node`: each shown mesh and where it is.
static func _shape_key(node: Node, xf: Transform3D, skip: Array, shown := false) -> String:
	if _left_out(node, skip, shown):
		return ""
	var key := ""
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		# By its size and make, not the mesh itself: a model merged as it
		# is hung is a new mesh on every body (the same shape all the same),
		# and a freed mesh's id goes to the next one made.
		key = "%s%s%s" % [mi.mesh.get_class(), mi.mesh.get_aabb(), xf]
		var arrays := mi.mesh as ArrayMesh
		if arrays != null:
			for k in arrays.get_surface_count():
				key += "," + str(arrays.surface_get_array_len(k))
		key += ";"
	for child in node.get_children():
		var n3 := child as Node3D
		key += _shape_key(child, xf * n3.transform if n3 else xf, skip)
	return key


## Every shown triangle mesh under `node`, each surface as [corners, faces
## (empty where the corners are the faces), where it is in the piece].
static func _read_faces(node: Node, xf: Transform3D, skip: Array, out: Array, shown := false) -> void:
	if _left_out(node, skip, shown):
		return
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arr := MeshArrays.of(mi.mesh, s)
			out.append([arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), xf])
	for child in node.get_children():
		var n3 := child as Node3D
		_read_faces(child, xf * n3.transform if n3 else xf, skip, out)


## Every corner of the meshes in `parts` once, then points across the faces
## too big to leave between their corners.
static func _over_faces(parts: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for part: Array in parts:
		var index: PackedInt32Array = part[1]
		var indexed := not index.is_empty()
		var at: PackedVector3Array = (part[2] as Transform3D) * (part[0] as PackedVector3Array)
		var count := index.size() if indexed else at.size()
		out.append_array(at)
		for t in range(0, count, 3):
			var a := at[index[t] if indexed else t]
			var b := at[index[t + 1] if indexed else t + 1]
			var c := at[index[t + 2] if indexed else t + 2]
			var n := ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP)
			if n < 2:
				continue
			for i in n + 1:
				for j in n + 1 - i:
					out.append(a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n))
	return out


## How far back the outside reaches over the cell column `ix`, `iy`, or
## -INF where nothing is.
func _back_at(ix: int, iy: int) -> float:
	var z: float = back.get(Vector2i(ix, iy), -INF)
	var mid := Vector2((ix + 0.5) * CELL - shift.x, (iy + 0.5) * CELL - shift.y) / scale
	var bz: float = base["back"].get(Vector2i(floori(mid.x / CELL), floori(mid.y / CELL)), -INF)
	return maxf(z, bz * scale + shift.z if bz > -INF else -INF)


## How far forward (-Z, as a +Z value negated) the outside reaches over the
## cell column `ix`, `iy`, or -INF where nothing is.
func _front_at(ix: int, iy: int) -> float:
	var z: float = front.get(Vector2i(ix, iy), INF)
	var mid := Vector2((ix + 0.5) * CELL - shift.x, (iy + 0.5) * CELL - shift.y) / scale
	var bz: float = base["front"].get(Vector2i(floori(mid.x / CELL), floori(mid.y / CELL)), INF)
	return maxf(-z, -(bz * scale + shift.z) if bz < INF else -INF)


## Where the outside is furthest back (`dir_z` 1) or forward (-1) across
## `x0` to `x1` at height `y`, plus `gap` that way; `z` when nothing is there.
func surface_z(x0: float, x1: float, y: float, dir_z: float, gap: float, z: float) -> float:
	var best := -INF
	# Two cells up and down: the straps take a point every two centimetres.
	for ix in range(floori(x0 / CELL), floori(x1 / CELL) + 1):
		for dy in range(-2, 3):
			best = maxf(best, _back_at(ix, floori(y / CELL) + dy) if dir_z > 0.0 else _front_at(ix, floori(y / CELL) + dy))
	return (best + gap) * dir_z if best > -INF else z


## How far out along `side` the outside reaches over the cell row `iy`,
## `iz` (x times `side`), or -INF where nothing is.
func _side_at(iy: int, iz: int, side: float) -> float:
	var x: float = (right if side > 0.0 else left).get(Vector2i(iy, iz), -INF * side)
	var mid := Vector2((iy + 0.5) * CELL - shift.y, (iz + 0.5) * CELL - shift.z) / scale
	var bx: float = base["right" if side > 0.0 else "left"].get(Vector2i(floori(mid.x / CELL), floori(mid.y / CELL)), -INF * side)
	return maxf(x * side, (bx * scale + shift.x) * side if is_finite(bx) else -INF)


## How far `points` must move back (+Z) for every one of them to be
## `clear` behind the outside, or how far they may come in when they are
## further out (negative): snug against it. 0 when nothing is in front of
## them.
func back_gap(points: PackedVector3Array, clear: float, spread := SPREAD) -> float:
	# Only the point furthest in over each cell matters.
	var seen := {}
	for p in points:
		var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		if not seen.has(key) or seen[key] > p.z:
			seen[key] = p.z
	# Each cell's own reach read once, then against the cells round it.
	var reach := {}
	var need := -INF
	for key: Vector2i in seen:
		for dx in range(-spread, spread + 1):
			for dy in range(-spread, spread + 1):
				var at := Vector2i(key.x + dx, key.y + dy)
				if not reach.has(at):
					reach[at] = _back_at(at.x, at.y)
				var z: float = reach[at]
				if z > -INF:
					need = maxf(need, z + clear - (seen[key] as float))
	return need if need > -INF else 0.0


## The same out to one side: `side` 1 pushes along +X, -1 along -X.
func side_gap(points: PackedVector3Array, side: float, clear: float, spread := SPREAD) -> float:
	var seen := {}
	for p in points:
		var key := Vector2i(floori(p.y / CELL), floori(p.z / CELL))
		if not seen.has(key) or seen[key] > p.x * side:
			seen[key] = p.x * side
	var reach := {}
	var need := -INF
	for key: Vector2i in seen:
		for dy in range(-spread, spread + 1):
			for dz in range(-spread, spread + 1):
				var at := Vector2i(key.x + dy, key.y + dz)
				if not reach.has(at):
					reach[at] = _side_at(at.x, at.y, side)
				var x: float = reach[at]
				if x > -INF:
					need = maxf(need, x + clear - (seen[key] as float))
	return need if need > -INF else 0.0


## The box round every shown mesh under `node`, as [box, where it is in the
## piece].
static func _read_boxes(node: Node, xf: Transform3D, skip: Array, out: Array, shown := false) -> void:
	if _left_out(node, skip, shown):
		return
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		out.append([mi.mesh.get_aabb(), xf])
	for child in node.get_children():
		var n3 := child as Node3D
		_read_boxes(child, xf * n3.transform if n3 else xf, skip, out)


## Points over the six faces of `box`, `xf` taking it to the actor's frame.
static func box_points(box: AABB, xf: Transform3D, out: PackedVector3Array) -> void:
	# Spaced in the actor's frame: a model is often scaled where it hangs.
	var n := Vector3i.ZERO
	for axis in 3:
		n[axis] = maxi(1, ceili((xf.basis[axis] * box.size[axis]).length() / BOX_STEP))
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for face: float in [0.0, 1.0]:
			for i in n[u] + 1:
				for j in n[v] + 1:
					var f := Vector3.ZERO
					f[axis] = face
					f[u] = float(i) / n[u]
					f[v] = float(j) / n[v]
					out.append(xf * (box.position + box.size * f))


## Whether anything is in the cell `p` falls in or its neighbours.
func _solid(p: Vector3) -> bool:
	var c := Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))
	var m := (p - shift) / scale
	var b := Vector3i(floori(m.x / CELL), floori(m.y / CELL), floori(m.z / CELL))
	var body_solid: Dictionary = base["solid"]
	for k: Vector3i in NEAR:
		if solid.has(c + k) or body_solid.has(b + k):
			return true
	return false


## How far everything round an upright axis through `centre`, from `low` to
## `high` and within `reach` of it, goes out toward each of `facets` even
## directions, the first ahead (-Z), then round by the right: what a shell
## of flat plates laid on the leg must clear (a boot's cuff).
func reach_round(centre: Vector3, low: float, high: float, facets: int, reach := 0.13) -> PackedFloat32Array:
	var near := _near_axis(centre, low, high, reach)
	var out := PackedFloat32Array()
	for i in facets:
		var a := TAU * i / facets
		var way := Vector2(sin(a), -cos(a))
		var far := 0.03
		for d in near:
			far = maxf(far, d.dot(way))
		out.append(far)
	return out


## Everything (the outside and the legs) from `low` to `high` up and within
## `reach` of an upright axis through `centre`, as offsets from the axis
## across and front to back.
func _near_axis(centre: Vector3, low: float, high: float, reach: float) -> PackedVector2Array:
	var near := PackedVector2Array()
	# Only this leg's side: a slim build's ankles stand nearer than `reach`,
	# and the other leg and its armor are never round this one.
	for p in all:
		if p.y >= low and p.y <= high and p.x * centre.x > 0.0 and Vector2(p.x - centre.x, p.z - centre.z).length() <= reach:
			near.append(Vector2(p.x - centre.x, p.z - centre.z))
	for q: Vector3 in base["legs"]:
		var p := q * scale + shift
		if p.y >= low and p.y <= high and p.x * centre.x > 0.0 and Vector2(p.x - centre.x, p.z - centre.z).length() <= reach:
			near.append(Vector2(p.x - centre.x, p.z - centre.z))
	return near


## Where a ray toward `to` from `dist` beyond it, coming in along `-dir`,
## first meets the outside, stood `gap` off it; `to` + `dir` * `gap` when
## it meets nothing.
func cast_in(to: Vector3, dir: Vector3, dist: float, gap: float) -> Vector3:
	var d := dist
	while d > 0.0:
		if _solid(to + dir * d):
			return to + dir * (d + gap)
		d -= CELL
	return to + dir * gap
