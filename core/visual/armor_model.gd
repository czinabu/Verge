extends RefCounted
## The armor frame models, built in code and worn the same in every view
## (`ActorSkin._update_frame` hangs each piece on the bone it moves with).
## Grounded military sci-fi, made for the people's bodies (Quaternius'
## Superhero builds): every plate is laid over the body's own measured shape
## (`body_fit.gd`, `GearShapes.sheet`), so it hugs the chest, the back, the
## shoulders and the limbs of whichever build wears it, standing off it by
## the padding under it and bridging the hollows, never a box or a tube.
##
## A frame's weight sets the bulk: light a sculpted chest and back shell on
## a slim harness, shoulder caps, forearm guards and knee and shin plates;
## medium a plate carrier with a cummerbund, pouches, layered pauldrons and
## thigh plates; heavy a full cuirass with a gorget, abdominal lames,
## faulds, big three-lame pauldrons, vambraces, cuisses and greaves. Its
## look (`ActorSkin.FRAME_STYLES`) sets the colours and the details that
## say what it does. Every piece is merged into one mesh in the one worn
## surface (`GearShapes.merge`), listing its parts in the "parts" meta.
##
## Built in the body's own metres (the measured rig, before `Look` sizes
## it): `ActorSkin` scales a piece by the body's size as it hangs it. The
## torso is built round the "Chest" bone, the belt round the "Hips" bone;
## a limb piece stands up its limb (Y from the far joint toward this one,
## front -Z, +X out on the right) from the joint it hangs on.

const G := preload("res://core/visual/gear_shapes.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")


## How much of the ground the legs' pieces pick up (`GearShapes.surface`).
const SOIL_THIGH := 0.12
const SOIL_SHIN := 0.3


## The materials one frame is made of.
class Kit:
	var plate: StandardMaterial3D
	var plate2: StandardMaterial3D
	var fabric: StandardMaterial3D
	var strap: StandardMaterial3D
	var metal: StandardMaterial3D
	var rubber: StandardMaterial3D
	var glow: StandardMaterial3D
	var dim: StandardMaterial3D
	var details: Array
	## The look's own cut (`ActorSkin.FRAME_STYLES` "cut"): what its
	## silhouette changes from its weight's, piece by piece (`cut_of`).
	var cut: Dictionary
	## How worn it is (the look's "wear", `GearShapes.WEAR_USUAL`).
	var wear := G.WEAR_USUAL

	func _init(style: Dictionary) -> void:
		var rough: float = style.get("rough", 0.62)
		var sleek: bool = style.get("sleek", false)
		plate = G.mat(style["plate"], rough, style.get("metal_finish", 0.15), "plate", sleek)
		plate2 = G.mat(style["plate2"], minf(1.0, rough + 0.08), 0.2, "plate", sleek)
		fabric = G.mat(style["fabric"], 0.97, 0.0, "fabric")
		strap = G.mat(style["strap"], 0.95, 0.0, "webbing")
		metal = G.mat(style["metal"], 0.32, 0.85)
		rubber = G.mat(Color(0.05, 0.05, 0.055), 0.92, 0.0, "rubber")
		glow = G.glow(style["accent"], style.get("glow", 2.6))
		dim = G.glow(style["accent"], style.get("glow", 2.6) * 0.35)
		details = style.get("details", [])
		cut = style.get("cut", {})
		wear = style.get("wear", G.WEAR_USUAL)

	## The cut's `key` for the side `out` (-1 left, 1 right, 0 the trunk):
	## "<key>_L" or "<key>_R" over "<key>", or `fallback`.
	func cut_of(key: String, out := 0.0, fallback: Variant = null) -> Variant:
		var sided := key + ("_L" if out < 0.0 else "_R")
		if out != 0.0 and cut.has(sided):
			return cut[sided]
		return cut.get(key, fallback)


## The trunk of the body a torso piece is built round: heights as a share
## `f` of the way from the hips bone (0) to the neck bone (1), so a plate
## lands on the same part of either build, and points relative to the bone
## the piece hangs on.
class Trunk:
	var build: String
	var origin: Vector3
	var low: float
	var high: float
	## How deep the armholes are cut (0 none, 1 full): a plate laid by
	## `wrap` keeps out of an ellipse round each armpit, in front of it and
	## behind it, so an arm brought across the chest to aim or hanging back
	## at the low ready meets cloth and skin, never a plate's corner.
	var armhole := 0.0
	## The ellipse they are cut by (`CLOTH_ARMHOLE` for cloth).
	var hole := ARMHOLE
	## How the plates come in at the top (`at`): anything laid `hug_from`
	## or further off the skin is brought `hug_by` closer as it rises from
	## `hug_f.x` to `hug_f.y`, so a plate's top edge sits down on the
	## collarbone instead of standing off it (Caleb: the top read as
	## floating off the neck). What lies under the plates is left as it is.
	var hug_from := 9.0
	var hug_by := 0.0
	var hug_f := Vector2(0.7, 0.9)
	## Read the skin with its hollows as they are, not bridged (`at`,
	## `cast`): straps over the shoulders, and the sets laid on the skin.
	var raw := false:
		set(value):
			raw = value
			rows = BodyFit.trunk_rows(build, raw)
	## The trunk's rings it is read from.
	var rows: Array

	func _init(b: String, bone: String, side := -1.0) -> void:
		build = b
		raw = false
		origin = BodyFit.bone(b, bone)
		# A limb's bone is its left one: the right one is its mirror.
		origin.x *= -side
		low = BodyFit.bone(b, "Hips").y
		high = BodyFit.bone(b, "Neck").y

	## The height `f` of the way up the trunk, the body's frame.
	func y(f: float) -> float:
		return lerpf(low, high, f)

	## The skin at `f` toward angle `a` (0 front, PI/2 right), `gap` out,
	## relative to the bone. With `drape` (a share of the trunk) it hangs
	## straight down from the fullest point that far above, as a plate
	## falls from the chest instead of tucking in under it.
	func at(f: float, a: float, gap := 0.0, drape := 0.0) -> Vector3:
		var r := BodyFit.reach_in(rows, y(f), a)
		if drape != 0.0:
			for k in 4:
				r = maxf(r, BodyFit.reach_in(rows, y(f + drape * (k + 1) / 4.0), a))
		if gap >= hug_from:
			gap -= hug_by * smoothstep(hug_f.x, hug_f.y, f)
		r += gap
		return Vector3(r * sin(a), y(f), BodyFit.axis_z() - r * cos(a)) - origin

	## Which way is out from the skin there, level.
	func out(a: float) -> Vector3:
		return Vector3(sin(a), 0.0, -cos(a))

	## Where a ray from `from` (the body's frame) along `dir` leaves the
	## skin, `gap` out, relative to the bone: lays a piece over the body
	## any way round, not only level from its axis (a strap over the top
	## of a shoulder).
	func cast(from: Vector3, dir: Vector3, gap: float) -> Vector3:
		var d := 0.0
		while d < 0.4 and BodyFit.inside_of(rows, from + dir * d, gap):
			d += 0.002
		return from + dir * d - origin

	## `p` (relative to the bone) pushed out level, if need be, to `gap`
	## off the skin as a carrier hung from `f0` to `f1` lies there (its
	## front with `front_drape`, its back with `back_drape`, as `wrap`
	## hangs them), so a strap cast onto the skin rides over the carrier
	## where the carrier stands off a flat back or hangs from the chest.
	func over(p: Vector3, f0: float, f1: float, gap: float, front_drape: float, back_drape: float) -> Vector3:
		var q := p + origin
		var f := (q.y - low) / (high - low)
		if f < f0 or f > f1:
			return p
		var d := Vector2(q.x, q.z - BodyFit.axis_z())
		var a := atan2(d.x, -d.y)
		var drape := front_drape if cos(a) > 0.0 else back_drape
		var under := at(f, a, gap, clampf(minf(drape, 0.9 - f), 0.0, drape)) + origin
		var r := Vector2(under.x, under.z - BodyFit.axis_z()).length()
		if d.length() >= r:
			return p
		var out_level := d.normalized() * r
		return Vector3(out_level.x, q.y, out_level.y + BodyFit.axis_z()) - origin

	## A collar's inner face round the base of the neck: laid from a point
	## inside the neck out over the skin, `e0` to `e1` up from level and
	## `half` either side of the front, steeper at the sides so it sits on
	## the tops of the shoulders, not out over them.
	func collar(e0: float, e1: float, half: float, gap: float) -> Callable:
		var neck := Vector3(0.0, y(0.84), BodyFit.axis_z())
		return func(u: float, v: float) -> Vector3:
			var a := (u * 2.0 - 1.0) * half
			var e := lerpf(lerpf(e0, maxf(e0, e1 - 0.2), absf(sin(a))), e1, v)
			return cast(neck, Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)), gap)

	## Which way is out from the skin at `f`, `a`, `gap` out: square to the
	## surface, so up on the top of a shoulder.
	func normal(f: float, a: float, gap := 0.0) -> Vector3:
		var e := 0.01
		var n := (at(f + e, a, gap) - at(f - e, a, gap)).cross(at(f, a + e, gap) - at(f, a - e, gap))
		return n.normalized() if n.length() > 0.000001 else out(a)

	## The armhole's edges at height `f`: how far round from the front a
	## front piece may reach (`x`) and how near the back a back piece
	## (`y`, measured from the back), so the angles between stay open.
	## Past the ellipse (`ARMHOLE`) nothing is cut.
	func armhole_edges(f: float) -> Vector2:
		var e := hole
		var dy := (f - e.z) / (e.w * armhole) if armhole > 0.0 else 9.0
		if absf(dy) >= 1.0:
			return Vector2(PI, PI)
		var half := e.y * sqrt(1.0 - dy * dy)
		return Vector2(e.x - half, PI - (e.x + half))

	## A plate's inner face for `GearShapes.sheet`: from `f0` to `f1` up the
	## trunk and angle `a0` to `a1` round it, `gap` off the skin. `scoop`
	## lowers the top edge in the middle (a neckline), `bulge` swells the
	## middle out, `taper` narrows the top (+) or bottom (-) toward the middle.
	func wrap(f0: float, f1: float, a0: float, a1: float, gap: float, scoop := 0.0, bulge := 0.0, taper := 0.0,
			drape := 0.0) -> Callable:
		return func(u: float, v: float) -> Vector3:
			var mid := (a0 + a1) * 0.5
			var half := (a1 - a0) * 0.5 * (1.0 - maxf(taper, 0.0) * v - maxf(-taper, 0.0) * (1.0 - v))
			var w := 1.0 - absf(u * 2.0 - 1.0)
			var top := f1 - scoop * w * w * (3.0 - 2.0 * w)
			var f := lerpf(f0, top, v)
			# Kept out of the armholes: a front piece narrows to the front
			# edge, a back piece to the back edge, row by row.
			var row := half
			if armhole > 0.0:
				var edge := armhole_edges(f)
				var off := absf(wrapf(mid, -PI, PI))
				# A piece round the side (a cummerbund) is kept below the
				# armhole by its own heights instead.
				if off < 0.6:
					row = minf(half, maxf(edge.x - off, 0.02))
				elif off > PI - 0.6:
					row = minf(half, maxf(edge.y - (PI - off), 0.02))
			var a := mid + (u * 2.0 - 1.0) * row
			# Never hung from as high as the shoulders: below them, every
			# plate hangs from the same fullest point, so layers stay layered.
			return at(f, a, gap + bulge * sin(PI * u) * sin(PI * v), clampf(minf(drape, 0.9 - f), 0.0, drape))


## One limb of the body a limb piece is built round (`BodyFit.limb_point`).
class Limb:
	var build: String
	var name: String
	var side: float
	var length: float

	## The limb's frame in the body's (as `ActorSkin._hang_limb` hangs it).
	var frame: Transform3D
	## The limb above this one (a shin's thigh), whose skin a piece reaching
	## up past the joint goes over instead of rolling in like a dome.
	var parent := ""
	## The limb's rings, its parent's and the trunk's, which it is read from.
	var cuts: Array
	var parent_cuts: Array
	var trunk: Array

	func _init(b: String, limb: String, out: float) -> void:
		build = b
		name = limb
		side = out
		length = BodyFit.limb_length(b, limb)
		cuts = BodyFit.limb_cuts(b, limb)
		trunk = BodyFit.trunk_rows(b)
		var next: String = {"UpperArm": "LowerArm", "LowerArm": "Wrist", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}[limb]
		parent = {"LowerArm": "UpperArm", "LowerLeg": "UpperLeg"}.get(limb, "")
		if parent != "":
			parent_cuts = BodyFit.limb_cuts(b, parent)
		var mirror := Vector3(-out, 1, 1)
		var at := BodyFit.bone(b, limb) * mirror
		var up := (at - BodyFit.bone(b, next) * mirror).normalized()
		var front := Vector3.FORWARD - up * up.dot(Vector3.FORWARD)
		front = front.normalized() if front.length() > 0.1 else Vector3.FORWARD
		frame = Transform3D(Basis(up.cross(-front).normalized(), up, -front), at)

	## How far the dome from `t0` to the joint must be pushed out at each
	## of `n` angles across its span (`centre`, `half` either side), a scale
	## out from the limb's axis, so it clears the trunk's skin by `gap`;
	## eased across so the cap stays smooth.
	func _lifts(t0: float, centre: float, half: float, g: float, gap: float, taper: float, n := 24) -> PackedFloat32Array:
		var lift := PackedFloat32Array()
		lift.resize(n)
		for i in n:
			var need := 1.0
			for k in 9:
				var t := lerpf(t0, 0.0, k / 8.0)
				var a := centre + (float(i) / (n - 1) * 2.0 - 1.0) * half * lerpf(1.0, taper, t / t0)
				var p := _dome(t, a, g)
				var s := 1.0
				while s < 1.25 and _sinks(frame * (p * Vector3(s, 1.0, s)), gap):
					s += 0.01
				need = maxf(need, s)
			lift[i] = need
		var eased := lift.duplicate()
		for i in n:
			eased[i] = maxf(lift[i], maxf(lift[mini(i + 1, n - 1)], lift[maxi(i - 1, 0)]) * 0.97)
		return eased

	## Whether `p` (the limb's rest place, the body's frame) is in the
	## trunk in any stance the limb is carried in (an upper arm's, hanging
	## down, `BodyFit.arm_poses`), or at rest for another limb.
	func _sinks(p: Vector3, gap: float) -> bool:
		if name != "UpperArm":
			return BodyFit.inside_of(trunk, p, gap)
		for pose: Transform3D in BodyFit.arm_poses(build, side):
			if BodyFit.inside_of(trunk, pose * p, gap):
				return true
		return false

	func _dome(t: float, a: float, g: float) -> Vector3:
		var rim := at(0.0, a, g)
		var r := Vector2(rim.x, rim.z).length()
		var past := minf(-t * length, r * 0.92)
		var ring := sqrt(r * r - past * past)
		return Vector3(rim.x * ring / r, past, rim.z * ring / r)

	## The skin `t` of the way down the limb (0 the joint) toward angle `a`
	## (0 front, PI/2 the piece's +X), `gap` out.
	func at(t: float, a: float, gap := 0.0) -> Vector3:
		var r := BodyFit.limb_reach_in(cuts, t, a, side) + gap
		return Vector3(r * sin(a), -t * length, -r * cos(a))

	## A plate's inner face: from `t0` to `t1` down the limb, `half` either
	## side of angle `centre`, `gap` off the skin; `bulge` swells it out in
	## the middle, `flare` opens its top end (+) out. Past the joint (`t`
	## under 0) it rolls in over the end of the limb like a dome (a
	## shoulder cap), never standing out as a shelf.
	## A dome lifts off the trunk where it would sink into it (`clear`, the
	## gap it keeps, so a shoulder cap rides over the straps). Below a
	## parent limb (a knee, an elbow) it carries on up over the parent's
	## skin instead.
	func wrap(t0: float, t1: float, centre: float, half: float, gap: float, bulge := 0.0, flare := 0.0, clear := -1.0,
			taper := 1.0) -> Callable:
		var lifts := _lifts(t0, centre, half, gap + bulge, clear, taper) if t0 < 0.0 and clear >= 0.0 and parent == "" else PackedFloat32Array()
		return func(u: float, v: float) -> Vector3:
			var t := lerpf(t1, t0, v)
			# Past the joint the dome narrows by `taper` toward its crown, so it
			# caps the shoulder instead of reaching round onto the chest and back.
			var a := centre + (u * 2.0 - 1.0) * half * (lerpf(1.0, taper, t / t0) if t < 0.0 else 1.0)
			var g := gap + bulge * sin(PI * u) * sin(PI * v) + flare * v * v
			if t >= 0.0:
				return at(t, a, g)
			if parent != "":
				var up := -t * length
				# The parent's last cuts, at the joint, are ragged (little of
				# its skin reaches them): read it a little up, eased round.
				var pt := minf(0.88, 1.0 - up / BodyFit.limb_length(build, parent))
				var r := 0.0
				for da: float in [-0.25, 0.0, 0.25]:
					r = maxf(r, maxf(BodyFit.limb_reach_in(cuts, 0.0, a + da, side),
							BodyFit.limb_reach_in(parent_cuts, pt, a + da, side)))
				r += g
				# In from the front as it rises: a leg stands a little bent at
				# the knee, and straight up it a knee cup stood out as a shelf.
				if name == "LowerLeg":
					r -= up * 0.15 * maxf(0.0, cos(a))
				return Vector3(r * sin(a), up, -r * cos(a))
			var p := _dome(t, a, g)
			if lifts.is_empty():
				return p
			var f := u * (lifts.size() - 1)
			var i := mini(int(f), lifts.size() - 2)
			var s := lerpf(lifts[i], lifts[i + 1], f - i)
			# Lifted over the trunk, none at the joint's rim.
			var k := lerpf(1.0, s, smoothstep(0.0, -t0 * 0.5, -t))
			return p * Vector3(k, 1.0, k)


static func _root(piece: String) -> Node3D:
	var root := Node3D.new()
	root.name = piece
	return root


## A plate over the body: `point` from a `Trunk.wrap` or `Limb.wrap`.
## `tuck` closes its edges down onto the body (`GearShapes.sheet`).
static func plate(root: Node3D, part: String, point: Callable, thick: float, material: Material, cols := 16, rows := 7,
		tuck := 0.0) -> void:
	# Marked as a plate laid over the body, so `tools/armor_fit` checks it
	# against the other plates of its piece.
	G.add(root, part, G.sheet(point, thick, cols, rows, minf(0.012, thick * 0.6 + 0.002), tuck), material).set_meta("sheet", true)


## A hard plate with facets (`GearShapes.panel`) over the body: `shape` is
## its [corners, facets]. With `backing` it is mounted on a pad of that
## material, showing as a rim round it.
static func hard(root: Node3D, part: String, point: Callable, shape: Array, material: Material, backing: Material = null, foot := -0.002,
		bevel := 0.004) -> void:
	G.add(root, part, G.panel(point, shape[0], shape[1], bevel, foot), material).set_meta("sheet", true)
	if backing != null:
		var low := []
		for q: Array in shape[0]:
			low.append([q[0], q[1], minf(q[2], 0.0)])
		G.add(root, part + "Pad", G.panel(point, low, shape[1], 0.003, foot, 0.006), backing)


## A plate's shape from its outline alone (`outline`, corners [u, v] in
## order round it): a rim `edge` high sloping up to a flat face `top` high,
## the outline drawn in to `share` of itself.
static func bossed(outline: Array, edge: float, top: float, share := 0.72) -> Array:
	var mid := Vector2.ZERO
	for q: Array in outline:
		mid += Vector2(q[0], q[1]) / outline.size()
	var pts := []
	for q: Array in outline:
		pts.append([q[0], q[1], edge])
	var face := []
	var faces := []
	var n := outline.size()
	for i in n:
		var q := mid.lerp(Vector2(outline[i][0], outline[i][1]), share)
		pts.append([q.x, q.y, top])
		face.append(n + i)
		faces.append([i, (i + 1) % n, n + (i + 1) % n, n + i])
	faces.append(face)
	return [pts, faces]


## An outline the other way round (`u` to the other side).
static func flipped(outline: Array, flip := true) -> Array:
	if not flip:
		return outline
	var out := []
	for q: Array in outline:
		out.push_front([1.0 - q[0]] + q.slice(1))
	return out


## A square's outline with its corners cut off by `cu` across and `cv` up.
static func cut_corners(cu: float, cv: float) -> Array:
	return [[cu, 0.0], [1.0 - cu, 0.0], [1.0, cv], [1.0, 1.0 - cv], [1.0 - cu, 1.0], [cu, 1.0], [0.0, 1.0 - cv], [0.0, cv]]


## A strap round a limb at `t`, `half` either side of `centre`, with a
## buckle on it at angle `clip`.
static func limb_strap(root: Node3D, m: Kit, limb: Limb, t: float, centre: float, half: float, clip: float, gap := 0.005) -> void:
	plate(root, "LimbStrap", limb.wrap(t, t + 0.022 / limb.length, centre, half, gap), 0.004, m.strap, 24, 1)
	var mid := t + 0.011 / limb.length
	on(root, "StrapClip", Vector3(0.024, 0.028, 0.006), m.strap, limb.at(mid, clip, gap + 0.003), limb.at(mid, clip) - limb.at(mid, clip + PI), 0.002)


## Which family a frame's plates are built in (Caleb's pick, from the two
## looks drawn for him): "carrier" a soldier's plate carrier, angular plates
## buckled over padded cloth, or "shell" sculpted hard plates set edge to
## edge with little cloth. Heavy frames wear the shell, the rest the
## carrier, unless the look's cut says ("kit").
static func kit_of(weight: String, m: Kit) -> String:
	return m.cut.get("kit", "shell" if weight == "heavy" else "carrier")


## `point` (a wrap) cut to an outline, so a plate has a shape of its own
## instead of a rectangle's: `widths` are [height, share of the width] stops
## from the bottom (0) to the top (1). `lean` moves the outline's middle
## across as it rises (a share of the half width), for a slanted plate.
static func shaped(point: Callable, widths: Array, lean := 0.0) -> Callable:
	return func(u: float, v: float) -> Vector3:
		var w: float = widths[-1][1]
		for k in widths.size() - 1:
			if v <= widths[k + 1][0]:
				w = lerpf(widths[k][1], widths[k + 1][1], inverse_lerp(widths[k][0], widths[k + 1][0], v))
				break
		return point.call(clampf(0.5 + (u - 0.5) * w + lean * (v - 0.5) * (1.0 - w), 0.0, 1.0), v)


## Something flat stood on the skin at `at` facing `out`: a box `size`
## (x across, y up, z off the surface).
static func on(root: Node3D, part: String, size: Vector3, material: Material, at: Vector3, out: Vector3, r := 0.003,
		turn := 0.0) -> void:
	var z := -out.normalized()
	var x := Vector3.UP.cross(z).normalized() if absf(z.y) < 0.95 else Vector3.RIGHT
	var y := z.cross(x)
	var b := Basis(x, y, z) * Basis(Vector3.BACK, turn)
	G.box(root, part, size, material, at + out.normalized() * size.z * 0.5, r, b)


## A pouch on a surface facing `out`: a body, a flap over its top with a
## buckle, a seam along its foot.
static func pouch(root: Node3D, m: Kit, size: Vector3, at: Vector3, out: Vector3, body: Material = null) -> void:
	var z := -out.normalized()
	var x := Vector3.UP.cross(z).normalized() if absf(z.y) < 0.95 else Vector3.RIGHT
	var basis := Basis(x, z.cross(x), z)
	var mid := at + out.normalized() * size.z * 0.5
	G.box(root, "Pouch", size, body if body else m.fabric, mid, minf(0.007, size.x * 0.15), basis)
	var flap := Vector3(size.x * 1.05, size.y * 0.34, size.z * 1.08)
	var top := mid + basis * Vector3(0, size.y * 0.5 - flap.y * 0.45, 0)
	G.box(root, "Flap", flap, m.strap, top, minf(0.006, flap.y * 0.3), basis)
	G.box(root, "Buckle", Vector3(size.x * 0.32, flap.y * 0.5, 0.006), m.metal, top + basis * Vector3(0, -flap.y * 0.35, -flap.z * 0.5),
			0.0015, basis)
	G.box(root, "Seam", Vector3(size.x * 1.02, 0.005, size.z * 1.03), m.strap, mid + basis * Vector3(0, -size.y * 0.42, 0), 0.0015, basis)


## An open-topped pouch with its magazine standing out of it, a pull strap
## down its face.
static func mag_pouch(root: Node3D, m: Kit, size: Vector3, at: Vector3, out: Vector3) -> void:
	var z := -out.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var basis := Basis(x, z.cross(x), z)
	var mid := at + out.normalized() * size.z * 0.5
	G.box(root, "Pouch", size, m.fabric, mid, 0.005, basis)
	G.box(root, "Magazine", Vector3(size.x * 0.78, size.y * 0.42, size.z * 0.66), m.rubber, mid + basis * Vector3(0, size.y * 0.56, 0), 0.003, basis)
	G.box(root, "Pull", Vector3(size.x * 0.26, size.y * 0.8, 0.004), m.strap, mid + basis * Vector3(0, size.y * 0.06, -size.z * 0.5), 0.001, basis)


## ---------------------------------------------------------------- torso

## The torso round the chest bone. Named plates: "Chest" and "Back" always,
## "Carrier" under them, "Side" for a cummerbund (not light) and "Belly"
## lames on heavy. Over the shoulders is the yoke, laid on the skin (`yoke`).
## How far down the trunk the front pieces hang straight from the fullest
## point above them (a share of it) before following the body in again:
## enough to fall from the chest, not so much a plate drops from the bust
## like a slab.
const DRAPE := 0.08
## The armhole each torso is cut round (`Trunk.armhole`): its middle's
## angle from the front (x), how wide it is round the trunk (y), and the
## height of its middle (z) and how far it reaches up and down (w), as
## shares of the trunk. Its top is past the shoulders, so the cut opens
## out at the plate's top corners like a real carrier's. Deep and wide
## enough that an arm hanging at the side, swinging in a walk or a jog,
## passes the plates' edges (the animation thread's measure: it crossed
## them at the armpit on every frame).
const ARMHOLE := Vector4(1.55, 0.74, 0.79, 0.3)
## The armhole of the cloth under the plates: only round the arm itself, so
## the vest closes round the chest and ribs under the armpit and no bare
## chest shows between a plate and the shoulder.
const CLOTH_ARMHOLE := Vector4(1.75, 0.78, 0.8, 0.37)


static func torso(weight: String, style: Dictionary, build := "m", mags := true) -> Node3D:
	var root := _root("FrameModel")
	var m := Kit.new(style)
	var b := Trunk.new(build, "Chest")
	b.armhole = 1.0
	b.hug_from = 0.015
	b.hug_by = 0.003
	match m.cut.get("set", ""):
		"ronin":
			return _ronin_torso(root, m, b)
		"apex":
			return _apex_torso(root, m, b)
	var heavy := weight == "heavy"
	var light := weight == "light"
	# Scrap is strapped on crooked.
	var skew := 0.08 if "patches" in m.details else 0.0
	# The carrier (fabric) under the plates, front and back: a fitted vest
	# that closes round the chest and ribs to the arm.
	var cw := 1.6
	# Close on the body (Caleb: armor attached to the body, not floating on
	# it): the carrier and plates are laid on the skin and move with it
	# (`conform`, `ActorSkin._lay_on_body`), so they need no room for the
	# body to bend away under them, only their layers' own.
	var cg := 0.007
	b.hole = CLOTH_ARMHOLE
	# Its top kept under the plates': over the collarbone it stood off the
	# body as a shelf (Caleb).
	plate(root, "Carrier", b.wrap(0.36 if light else 0.27, 0.79, -cw, cw, cg, 0.0, 0.0, 0.0, DRAPE), 0.006, m.fabric, 20, 12, 0.003)
	var bw := 1.56
	plate(root, "Carrier", b.wrap(0.34 if light else 0.27, 0.81, PI - bw, PI + bw, cg, 0.0, 0.0, 0.0, 0.08), 0.006, m.fabric, 20, 12, 0.003)
	b.hole = ARMHOLE
	# The hard plates: sculpted over the chest, thicker and further out the
	# heavier the frame.
	# Out past the carrier (and the straps' ends) under it.
	var pg := 0.016
	var pt := 0.013
	# What the plates are laid on hangs straight (`DRAPE`), with no armhole
	# cut: their outlines keep clear of the arms themselves.
	b.armhole = 0.0
	var narrow: float = m.cut.get("chest_w", 1.0)
	if kit_of(weight, m) == "shell":
		_shell_plates(root, m, b, pg, mags)
	else:
		_carrier_plates(root, m, b, pg, narrow, skew, light)
	# No gorget or shoulder straps: the yoke laid on the skin over the
	# shoulders and collarbone (`yoke`) takes their place, so the frame rests
	# there instead of standing off it.
	# The cummerbund round the sides with webbing rows; elastic on light.
	for side: float in [-1.0, 1.0]:
		var a0 := side * 1.08
		var a1 := side * (PI - 1.06)
		if light:
			# Low on the ribs, under the elbow of a hanging arm.
			for k in 2:
				var f := 0.3 + k * 0.06
				# Hung as the carrier is, so it rides over it where it drapes.
				plate(root, "Elastic", b.wrap(f, f + 0.035, minf(a0, a1), maxf(a0, a1), 0.0145, 0.0, 0.0, 0.0, DRAPE), 0.005, m.strap, 16, 1)
			continue
		# Over the carrier's edges.
		if heavy:
			plate(root, "Side", b.wrap(0.24, 0.33, minf(a0, a1), maxf(a0, a1), 0.0155, 0.0, 0.0, 0.0, DRAPE), 0.006, m.fabric, 10, 3)
			plate(root, "Webbing", b.wrap(0.265, 0.3, minf(a0, a1), maxf(a0, a1), 0.0235, 0.0, 0.0, 0.0, DRAPE), 0.003, m.strap, 10, 1)
			continue
		# Low on the ribs, under the elbow of a hanging arm.
		plate(root, "Side", b.wrap(0.26, 0.43, minf(a0, a1), maxf(a0, a1), 0.0172, 0.0, 0.0, 0.0, DRAPE), 0.006, m.fabric, 16, 4)
		for k in 3:
			var f := 0.285 + k * 0.042
			plate(root, "Webbing", b.wrap(f, f + 0.018, minf(a0, a1) + 0.06, maxf(a0, a1) - 0.06, 0.0235, 0.0, 0.0, 0.0, DRAPE), 0.003, m.strap, 10, 1)
	# Magazine pouches across the front below the plate, each with its cell's
	# lit gauge.
	var mag_count := (2 if light else 3) if mags else 0
	var pf := 0.36 if heavy else 0.39
	for i in mag_count:
		var a := (i - (mag_count - 1) * 0.5) * 0.36
		var at := b.at(pf, a, 0.014 if not heavy else 0.036, DRAPE)
		if not heavy:
			mag_pouch(root, m, Vector3(0.054, 0.085, 0.024), at, b.out(a))
			continue
		pouch(root, m, Vector3(0.058, 0.09, 0.028), at, b.out(a), m.plate2)
		on(root, "Gauge", Vector3(0.022, 0.005, 0.004), m.dim, at + b.out(a) * 0.028 + Vector3(0, -0.012, 0), b.out(a), 0.001)
	# A drag handle at the top of the back plate.
	on(root, "Handle", Vector3(0.08, 0.02, 0.012), m.strap, b.at(0.8 if heavy else 0.915, PI, 0.036 if heavy else 0.012), b.out(PI) + Vector3(0, 0.3, 0), 0.005)
	_torso_details(root, m, b, pg + (0.021 if heavy else pt), light, heavy)
	return G.merge(root, true, m.wear)


## A strap laid along `points` (on the body), `width` wide, `thick` thick.
## `normals`, one a point, lay it flat on the surface; without them it
## stands square to the level out from the trunk's axis.
static func _strap(root: Node3D, m: Kit, points: Array, width: float, thick: float, material: Material = null, part := "Strap",
		normals: Array = []) -> void:
	var n := points.size()
	var point := func(u: float, v: float) -> Vector3:
		var f := v * (n - 1)
		var k := mini(int(f), n - 2)
		var p: Vector3 = (points[k] as Vector3).lerp(points[k + 1], f - k)
		var along: Vector3 = (points[k + 1] - points[k]).normalized()
		var level := Vector3(p.x, 0.0, p.z).normalized() if Vector3(p.x, 0, p.z).length() > 0.01 else Vector3.FORWARD
		var up: Vector3 = (normals[k] as Vector3).lerp(normals[k + 1], f - k).normalized() if not normals.is_empty() else level
		# Across the strap: square to its run, flat on the surface.
		var across := along.cross(up)
		across = across.normalized() if across.length() > 0.001 else Vector3.RIGHT
		return p + across * (u - 0.5) * width
	G.add(root, part, G.sheet(point, thick, 2, (n - 1) * 2, 0.008), material if material else m.fabric).set_meta("sheet", true)


## The carrier's plates: an angular chest plate cut to the pecs, its upper
## corners notched for the shoulder straps, a back plate in two parts, and a
## small plate on each flank, each mounted on its padded backing.
static func _carrier_plates(root: Node3D, m: Kit, b: Trunk, gap: float, narrow: float, skew: float, light: bool) -> void:
	# (Any wider and its corner shoves the gun arm out in the sights, and the
	# wrist bends too far: `tests/wrist_ease_tests.gd`.)
	var half := 0.93 * narrow
	var chest := b.wrap(0.47, 0.875, skew - half, skew + half, gap, 0.0, 0.0, 0.0, DRAPE)
	hard(root, "Chest", chest, G.mirrored([[0.0, 0.93, 0.005], [0.3, 0.93, 0.005], [0.36, 1.0, 0.004], [0.66, 1.0, 0.002], [1.0, 0.42, 0.001],
			[0.72, 0.0, 0.001], [0.38, 0.0, 0.002], [0.3, 0.07, 0.003], [0.0, 0.07, 0.003],
			[0.54, 0.84, 0.014], [0.46, 0.36, 0.018], [0.0, 0.36, 0.018], [0.0, 0.84, 0.014]],
			[[12, 0, 1, 9], [1, 2, 3, 9], [3, 4, 10, 9], [4, 5, 10], [5, 6, 7, 10], [7, 8, 11, 10], [9, 10, 11, 12]]), m.plate, m.fabric)
	on(root, "Status", Vector3(0.034, 0.008, 0.004), m.glow, b.at(0.79, skew - 0.36 * narrow, gap + 0.0145, DRAPE), b.out(skew - 0.36), 0.001)
	var wide := 0.8 * lerpf(narrow, 1.0, 0.5)
	var back := b.wrap(0.4, 0.895, PI - wide, PI + wide, gap, 0.0, 0.0, 0.0, 0.08)
	hard(root, "Back", back, G.mirrored([[0.0, 0.96, 0.003], [0.3, 0.96, 0.003], [0.36, 1.0, 0.003], [0.66, 1.0, 0.002], [1.0, 0.72, 0.001],
			[0.86, 0.36, 0.001], [0.5, 0.3, 0.002], [0.36, 0.42, 0.003], [0.0, 0.42, 0.003],
			[0.54, 0.88, 0.009], [0.7, 0.62, 0.01], [0.4, 0.52, 0.01], [0.0, 0.52, 0.01], [0.0, 0.88, 0.009]],
			[[13, 0, 1, 9], [1, 2, 3, 9], [3, 4, 10, 9], [4, 5, 10], [5, 6, 11, 10], [6, 7, 11], [7, 8, 12, 11], [9, 10, 11, 12, 13]]),
			m.plate, m.fabric)
	hard(root, "BackLow", back, bossed([[0.345, 0.0], [0.655, 0.0], [0.71, 0.24], [0.66, 0.385], [0.34, 0.385], [0.29, 0.24]], 0.002, 0.006, 0.84),
			m.plate2, m.fabric)
	if light:
		return
	for side: float in [-1.0, 1.0]:
		# On the ribs, under the elbow of a hanging arm.
		hard(root, "SidePlate", b.wrap(0.3, 0.47, side * 1.42 - 0.34, side * 1.42 + 0.34, 0.026, 0.0, 0.0, 0.0, DRAPE),
				bossed(cut_corners(0.2, 0.2), 0.0, 0.004, 0.8), m.plate, null, -0.004)


## The shell's plates: two pecs either side of a spine that runs down to
## three lapped belly plates, ribs closing round the flanks, and a back in
## blades, spine and tail.
static func _shell_plates(root: Node3D, m: Kit, b: Trunk, gap: float, mags: bool) -> void:
	# Thick over the breastbone, thinned out toward the arms, so a gun arm
	# comes across clear of it (`tests/wrist_ease_tests.gd`).
	var chest := b.wrap(0.42, 0.875, -1.0, 1.0, gap, 0.0, 0.0, 0.0, DRAPE)
	var pec := [[0.512, 0.88], [0.6, 1.0], [0.8, 1.0], [0.95, 0.76], [0.985, 0.48], [0.82, 0.2], [0.62, 0.17], [0.512, 0.3]]
	for side: float in [-1.0, 1.0]:
		hard(root, "Chest", chest, bossed(flipped(pec, side < 0.0), 0.003, 0.024, 0.66), m.plate, m.plate2, -0.002, 0.005)
	# The spine between them, its lamp at the foot.
	hard(root, "Keel", chest, bossed([[0.47, 0.16], [0.53, 0.16], [0.515, 0.3], [0.515, 0.88], [0.485, 0.88], [0.485, 0.3]], 0.004, 0.01, 0.8),
			m.plate2, null, -0.001)
	on(root, "Status", Vector3(0.036, 0.012, 0.006), m.glow, b.at(0.53, 0.0, gap + 0.014, DRAPE), Vector3.FORWARD, 0.002)
	# Ribs, slanting back from under the pecs to the back plate.
	for side: float in [-1.0, 1.0]:
		var ribs := b.wrap(0.36, 0.62, side * 1.28 - 0.62, side * 1.28 + 0.62, gap + 0.003, 0.0, 0.0, 0.0, DRAPE)
		hard(root, "SidePlate", ribs, bossed(flipped([[0.02, 0.34], [0.3, 0.16], [0.62, 0.1], [0.98, 0.2], [0.98, 0.5], [0.6, 0.62], [0.32, 0.74], [0.06, 0.52]],
				side < 0.0), 0.003, 0.015, 0.74), m.plate2, null, 0.0005)
	# Three belly plates, one below the other. Under a chest rig
	# (no `mags`) only the top one, so the rig's placard sits on the carrier
	# where the others were, never over them.
	for k in 3 if mags else 1:
		var top := 0.485 - k * 0.075
		var w := 0.74 - k * 0.09
		hard(root, "Belly" if k == 0 else "Belly%d" % k, b.wrap(top - 0.072, top, -w, w, gap + 0.005, 0.0, 0.0, 0.0, DRAPE),
				bossed([[0.2, 0.0], [0.8, 0.0], [1.0, 0.42], [0.94, 0.8], [0.66, 1.0], [0.34, 1.0], [0.06, 0.8], [0.0, 0.42]], 0.004, 0.014, 0.8),
				m.plate if k % 2 == 0 else m.plate2, null, 0.0005)
	var back := b.wrap(0.3, 0.895, PI - 0.88, PI + 0.88, gap, 0.0, 0.0, 0.0, 0.08)
	hard(root, "Back", back, bossed([[0.43, 0.02], [0.57, 0.02], [0.62, 0.34], [0.58, 0.5], [0.58, 0.98], [0.42, 0.98], [0.42, 0.5], [0.38, 0.34]],
			0.004, 0.016, 0.8), m.plate, null, -0.001)
	for side: float in [-1.0, 1.0]:
		hard(root, "BackBlade", back, bossed(flipped([[0.6, 0.52], [0.66, 0.36], [0.86, 0.36], [0.97, 0.56], [0.94, 0.8], [0.8, 1.0], [0.6, 0.98]],
				side < 0.0), 0.004, 0.022, 0.72), m.plate, m.plate2, 0.001, 0.005)


## What says which frame it is, on top of its weight.
static func _torso_details(root: Node3D, m: Kit, b: Trunk, out: float, light: bool, heavy: bool) -> void:
	var d := m.details
	if "patches" in d:
		# Patch plates bolted over the rust, a rivet at each corner.
		for p: Array in [[0.7, 0.35, Vector2(0.075, 0.055), 0.25], [0.58, -0.4, Vector2(0.06, 0.05), -0.18]]:
			var at := b.at(p[0], p[1], out)
			var size: Vector2 = p[2]
			on(root, "Patch", Vector3(size.x, size.y, 0.007), m.metal, at, b.out(p[1]), 0.002, p[3])
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var turn := Basis(Vector3.UP, -float(p[1])) * Basis(Vector3.BACK, p[3])
				on(root, "Rivet", Vector3.ONE * 0.01, m.plate2, at + turn * Vector3(c.x * size.x * 0.38, c.y * size.y * 0.36, 0) + b.out(p[1]) * 0.006,
						b.out(p[1]), 0.003)
	if "spine" in d or light:
		# A slim spine panel on the back; a runner's lit down its length.
		on(root, "BackPanel", Vector3(0.06, 0.16, 0.022), m.plate2, b.at(0.66, PI, out), b.out(PI), 0.008)
		on(root, "PanelLight", Vector3(0.008, 0.12, 0.004), m.glow, b.at(0.66, PI, out + 0.022), b.out(PI), 0.001)
	if "radio" in d:
		# A radio on the left side, its antenna up the back between the
		# shoulder straps of a back rig.
		# Behind the arm, so the arm hanging by the side never meets it.
		var a := -2.35
		var up := 0.07 / (b.high - b.low)
		on(root, "Radio", Vector3(0.05, 0.11, 0.04), m.fabric, b.at(0.45, a, 0.025), b.out(a), 0.008)
		on(root, "RadioHead", Vector3(0.035, 0.03, 0.045), m.plate2, b.at(0.45 + up, a, 0.029), b.out(a), 0.005)
		on(root, "RadioLight", Vector3(0.006, 0.006, 0.006), m.glow, b.at(0.45 + up, a, 0.062), b.out(a), 0.001)
		# Short enough that, laid flat in a glide, it stays behind the eyes
		# (a longer whip crossed the first-person view, Caleb's playtest).
		G.cyl(root, "Antenna", 0.003, 0.2, m.rubber, b.at(0.86, -2.85, out + 0.01) + Vector3(0, 0.08, 0), Basis(Vector3.BACK, 0.04), 6)
	if "admin" in d:
		# An admin pouch over the mags, its tag lit.
		var at := b.at(0.53, 0.0, out + 0.002)
		on(root, "Admin", Vector3(0.12, 0.06, 0.02), m.fabric, at, Vector3.FORWARD, 0.006)
		on(root, "AdminTag", Vector3(0.05, 0.02, 0.004), m.glow, at + Vector3(0.025, 0, -0.02), Vector3.FORWARD, 0.001)
	if "hydration" in d:
		# A hydration carrier on the back, webbing across it.
		# Hung like the back plate under it.
		plate(root, "Hydration", b.wrap(0.48, 0.82, PI - 0.5, PI + 0.5, out + 0.005, 0.0, 0.0, 0.0, 0.08), 0.016, m.fabric, 10, 6, 0.004)
		for k in 4:
			var f := 0.52 + k * 0.08
			plate(root, "Webbing", b.wrap(f, f + 0.014, PI - 0.46, PI + 0.46, out + 0.0215, 0.0, 0.0, 0.0, 0.08), 0.004, m.strap, 10, 1)
	if "vents" in d:
		# Heat vents in the back plate, glowing: it runs hot.
		for x: float in [-0.32, 0.32]:
			on(root, "VentFrame", Vector3(0.06, 0.12, 0.012), m.plate2, b.at(0.68, PI + x, out), b.out(PI + x), 0.003)
			for k in 4:
				on(root, "Vent", Vector3(0.044, 0.008, 0.006), m.glow, b.at(0.68, PI + x, out + 0.01) + Vector3(0, -0.04 + k * 0.026, 0),
						b.out(PI + x), 0.001)
	if "chevrons" in d:
		for x: float in [-1.0, 1.0]:
			on(root, "Chevron", Vector3(0.05, 0.008, 0.004), m.glow, b.at(0.66, x * 0.42, out), b.out(x * 0.42), 0.001, x * 0.35)
	if "quilt" in d:
		# Quilted rings at the waist.
		# Between the belt and the carrier.
		plate(root, "Quilt", b.wrap(0.2, 0.255, -PI, PI, 0.008, 0.0, 0.006), 0.012, m.fabric, 24, 2)
	if "coils" in d:
		# Heat coils glowing across the chest plate.
		for k in 3:
			var f := 0.6 + k * 0.06
			plate(root, "Coil", b.wrap(f, f + 0.012, -0.55, 0.55, out + 0.001), 0.003, m.glow, 12, 1)
	if "heater" in d:
		# A heater pack low on the back, its grille lit.
		on(root, "Heater", Vector3(0.16, 0.1, 0.05), m.plate, b.at(0.4, PI, out), b.out(PI), 0.01)
		for k in 3:
			on(root, "Grille", Vector3(0.11, 0.008, 0.004), m.glow, b.at(0.4, PI, out + 0.05) + Vector3(0, -0.025 + k * 0.025, 0),
					b.out(PI), 0.001)


## ---------------------------------------------------------------- belt

## A battle belt round the hips with pouches; heavy adds armored faulds.
static func belt(weight: String, style: Dictionary, build := "m") -> Node3D:
	var root := _root("BeltModel")
	var m := Kit.new(style)
	var b := Trunk.new(build, "Hips")
	if m.cut.get("set", "") != "":
		return _set_belt(root, m, b)
	# A padded battle belt under a webbing belt, wide enough to read on
	# every frame.
	var f0 := 0.06
	var f1 := 0.19
	for half: float in [0.0, PI]:
		plate(root, "BeltPad", b.wrap(f0, f1, half - PI * 0.5, half + PI * 0.5, 0.0085), 0.007, m.fabric, 20, 3)
		plate(root, "Belt", b.wrap(f0 + 0.025, f1 - 0.025, half - PI * 0.5, half + PI * 0.5, 0.0195), 0.006, m.strap, 20, 2)
	var mid := (f0 + f1) * 0.5
	on(root, "BeltBuckle", Vector3(0.075, 0.05, 0.014), m.metal, b.at(mid, 0.0, 0.02), Vector3.FORWARD, 0.004)
	on(root, "BeltBuckle", Vector3(0.03, 0.022, 0.006), m.strap, b.at(mid, 0.0, 0.031), Vector3.FORWARD, 0.002)
	# Loops of webbing round the belt, and a ring each side to hang kit from.
	for a: float in [-2.6, -2.0, -0.9, 0.9, 2.0, 2.6]:
		on(root, "BeltLoop", Vector3(0.018, 0.072, 0.008), m.strap, b.at(mid, a, 0.02), b.out(a), 0.002)
	for a: float in [-1.15, 1.15]:
		on(root, "BeltRing", Vector3(0.022, 0.026, 0.006), m.metal, b.at(f0 - 0.005, a, 0.018), b.out(a), 0.004)
	var pouches := [[-1.4, Vector3(0.07, 0.08, 0.032)], [1.4, Vector3(0.07, 0.08, 0.032)], [2.35, Vector3(0.09, 0.07, 0.034)],
			[-2.35, Vector3(0.075, 0.07, 0.034)]]
	if weight == "light":
		pouches = [[-1.45, Vector3(0.06, 0.07, 0.03)], [2.35, Vector3(0.08, 0.065, 0.032)]]
	for p: Array in pouches:
		var a: float = p[0]
		pouch(root, m, p[1], b.at(mid - 0.03, a, 0.02), b.out(a))
	# Nothing over the backside (Caleb's call: no plates there): the suit's
	# own seat spans the cleft (`SuitShape`), and a dark cloth panel hung
	# below the belt read as a flap tucked into it.
	if weight == "heavy":
		# Faulds: plates hung from the belt over the front of the hips.
		for side: float in [-1.0, 1.0]:
			hard(root, "Fauld", b.wrap(0.0, f0 + 0.018, minf(side * 0.24, side * 1.12), maxf(side * 0.24, side * 1.12), 0.034, 0.0, 0.006, -0.15),
					bossed(flipped([[0.0, 0.5], [0.24, 0.0], [0.8, 0.0], [1.0, 0.3], [1.0, 1.0], [0.0, 1.0]], side < 0.0), 0.005, 0.017, 0.78), m.plate,
					null, -0.008)
	return G.merge(root, true, m.wear)


## ---------------------------------------------------------------- limbs

## A shoulder pad for the side `out` (-1 left, 1 right): a cap over the
## shoulder ("Pad") and lames down the outside of the upper arm ("Pad1",
## ...), more and bigger the heavier the frame, each with an edge; medium
## and heavy add a plate down the upper arm ("Rerebrace").
static func pauldron(weight: String, style: Dictionary, out: float, build := "m") -> Node3D:
	var root := _root("PadModel")
	var m := Kit.new(style)
	var arm := Limb.new(build, "UpperArm", out)
	var lateral := PI * 0.5 * out
	match m.cut.get("set", ""):
		"ronin":
			return _ronin_pad(root, m, arm, lateral, build)
		"apex":
			return _apex_pad(root, m, arm, lateral, build)
	# The look's own shoulder (`FRAME_STYLES` "cut" "pad"): "plate" the
	# weight's pad, "big" one oversized crude pad, "soft" a padded cloth one,
	# "band" a slim armband under a small cap, "strap" a bare arm with a
	# strap round it.
	var kind: String = m.cut_of("pad", out, "plate")
	if kind == "strap" or kind == "band":
		_arm_band(root, m, arm, lateral, kind == "band")
		if kind == "band":
			# A low, small cap: the runner's arm stays free.
			plate(root, "Pad", arm.wrap(-0.06, 0.17, lateral, 0.95, 0.008 + arm_shortfall(build), 0.006, 0.0, 0.034, 0.6), 0.008,
					m.plate, 12, 7)
			plate(root, "PadEdge", arm.wrap(0.15, 0.17, lateral, 0.9, 0.017 + arm_shortfall(build)), 0.004, m.plate2, 12, 1)
		_puffs(root, m, arm, lateral)
		return G.merge(root, true, m.wear)
	var big := kind == "big"
	var soft := kind == "soft"
	var carrier := kit_of(weight, m) == "carrier"
	var lames: int = {"light": 1, "medium": 1 if carrier else 2, "heavy": 3}[weight] + (1 if big else 0)
	# Close on the arm (Caleb: armor attached to the body, not floating).
	var gap: float = {"light": 0.004, "medium": 0.006, "heavy": 0.007}[weight]
	var thick: float = {"light": 0.009, "medium": 0.012, "heavy": 0.024}[weight]
	var spread: float = {"light": 1.3, "medium": 1.5, "heavy": 1.5}[weight] + (0.15 if big else 0.0)
	var shell := m.fabric if soft else m.plate
	var shell2 := m.fabric if soft else (m.plate if carrier else m.plate2)
	if soft:
		# Padded cloth sits thicker and closer than a plate.
		thick += 0.006
		lames = mini(lames, 1)
	# A slimmer arm than Build A's wears the pad stood off it by the
	# difference (`arm_shortfall`), so the pad is as broad on every body
	# instead of shrinking to hug a narrow shoulder (Caleb: Build B's pads
	# read a third smaller).
	# Stood off the arm and reaching further down it than the arm's own
	# shape asks, by weight (Caleb's proportions pass: the shoulders carry
	# the silhouette, and a heavy frame reads heavy from across a field).
	var stand := arm_shortfall(build) + float({"light": 0.004, "medium": 0.006, "heavy": 0.012}[weight]) + (0.004 if big else 0.0)
	gap += stand
	# The cap: over the top of the shoulder, from in past the joint out
	# over the deltoid, swelling at its crown.
	var cap_end: float = {"light": 0.24, "medium": 0.29, "heavy": 0.4}[weight] + (0.05 if big else 0.0)
	# Clear of the straps and the gorget on the trunk, and ending short of
	# the strap's run over the shoulder (`torso`) so it rides on it.
	var joint := absf(BodyFit.bone(build, "UpperArm").x)
	# A pad stood off a slim arm is broader at its inner end too, so it
	# starts that much further out, clear of a heavy frame's collar.
	var t0 := -minf(0.2, (joint * 0.4 - 0.022 - stand) / arm.length)
	# Cut like a shield, narrowing to its foot, and closed down onto the arm
	# all round, so there is no hollow to see into.
	if soft:
		plate(root, "Pad", shaped(arm.wrap(t0 * 0.8, cap_end, lateral, spread, gap + 0.004, 0.004 + thick * 0.4, 0.0, 0.024, 0.62),
				[[0.0, 0.72], [0.18, 0.92], [0.4, 1.0], [1.0, 1.0]]), thick, shell, 16, 12, minf(gap - 0.002, 0.012))
	else:
		# A faceted cap: a flat crown with its sides sloping down to a rim.
		hard(root, "Pad", arm.wrap(t0, cap_end, lateral, spread, gap, 0.004 + thick * 0.4, 0.0, 0.024, 0.62),
				bossed([[0.02, 0.58], [0.0, 0.14], [0.12, 0.0], [0.88, 0.0], [1.0, 0.14], [0.98, 0.58], [0.8, 1.0], [0.2, 1.0]], 0.002, thick, 0.7),
				m.plate, m.fabric if carrier else m.plate2, -minf(gap - 0.005, 0.016), 0.007 if weight == "heavy" else 0.005)
	for i in lames:
		var top := cap_end - 0.06 + i * 0.1
		# Each lame tucked in under the one above it.
		var g := maxf(0.003 if soft else 0.009, gap - 0.004 - i * 0.003)
		if not soft:
			hard(root, "Pad%d" % (i + 1), arm.wrap(top - 0.02, top + 0.12, lateral, spread - 0.12 - i * 0.08, g), bossed([[0.0, 0.4], [0.12, 0.0], [0.88, 0.0], [1.0, 0.4], [0.96, 1.0], [0.04, 1.0]], 0.0, thick * 0.6, 0.84), shell2 if i % 2 == 0 else shell, null, -clampf(g - 0.004, 0.0, 0.008))
			continue
		plate(root, "Pad%d" % (i + 1), shaped(arm.wrap(top - 0.02, top + 0.12, lateral, spread - 0.22 - i * 0.08, g),
				[[0.0, 0.76], [0.35, 1.0], [1.0, 1.0]]), thick * 0.75, shell2 if i % 2 == 0 else shell, 14, 5, minf(g, 0.008) * 0.8)
	if big:
		# Bolted together from scrap: a rivet row along the cap's crown.
		for k in 5:
			var a := lateral + (k - 2) * 0.32
			on(root, "Rivet", Vector3.ONE * 0.011, m.metal, arm.at(0.06, a, gap + thick + 0.002), arm.at(0.06, a) - arm.at(0.06, a + PI), 0.003)
	if m.cut_of("ridge", out, false):
		# A raised ridge along the crown, standing up like a fin: the
		# heavy frame's shoulders read from across a field.
		hard(root, "Ridge", arm.wrap(t0, cap_end, lateral, spread, gap, 0.004 + thick * 0.4, 0.0, 0.024, 0.62),
				bossed([[0.44, 0.24], [0.56, 0.24], [0.55, 0.86], [0.45, 0.86]], thick + 0.008, thick + 0.015, 0.8), m.plate2, null, thick + 0.005)
	if "admin" in m.details or "stripe" in m.details:
		# A unit patch on the cap.
		on(root, "Patch", Vector3(0.036, 0.026, 0.004), m.glow, arm.at(0.12, lateral, gap + thick + 0.012), arm.at(0.12, lateral) - arm.at(0.12, lateral + PI))
	if weight == "heavy":
		# All the way round the upper arm, from under the lames to the
		# elbow, its top flared out to meet them: the arm reads armored
		# down its length, not a cap over a bare limb (Caleb).
		hard(root, "Rerebrace", arm.wrap(0.5, 0.86, lateral, 1.6, 0.009), bossed([[0.14, 0.0], [0.86, 0.0], [1.0, 0.3], [1.0, 0.75], [0.74, 1.0],
				[0.26, 1.0], [0.0, 0.75], [0.0, 0.3]], 0.004, 0.016, 0.74), m.plate, null, -0.003, 0.006)
	elif weight != "light" and not soft:
		hard(root, "Rerebrace", arm.wrap(0.47, 0.76, lateral, 1.15, 0.006), bossed(cut_corners(0.16, 0.22), 0.001, 0.006, 0.8), m.plate, m.fabric, -0.003)
		limb_strap(root, m, arm, 0.57, lateral, 1.9, lateral - signf(lateral) * 1.3)
	_puffs(root, m, arm, lateral)
	return G.merge(root, true, m.wear)


## A strap round the upper arm with its buckle out on the side; `lit`
## adds a thin light down it (the runner's).
static func _arm_band(root: Node3D, m: Kit, arm: Limb, lateral: float, lit: bool) -> void:
	# Round the outside: the inside of the arm, against the trunk, is left
	# to the sleeve.
	plate(root, "ArmBand", arm.wrap(0.45, 0.51, lateral, 1.9, 0.005), 0.006, m.strap, 24, 1)
	on(root, "Buckle", Vector3(0.026, 0.03, 0.006), m.metal, arm.at(0.48, lateral, 0.011), arm.at(0.48, lateral) - arm.at(0.48, lateral + PI), 0.002)
	if lit:
		plate(root, "ArmBand", arm.wrap(0.53, 0.56, lateral, 1.9, 0.004), 0.005, m.strap, 24, 1)
		on(root, "BandLight", Vector3(0.006, 0.05, 0.004), m.glow, arm.at(0.5, lateral - 0.5 * signf(lateral), 0.012),
				arm.at(0.5, lateral - 0.5 * signf(lateral)) - arm.at(0.5, lateral + PI), 0.001)


## Quilted rings round a limb (`cut` "puffs", by limb, the Thermal's
## insulated sleeves): padded cloth from the joint down, each ring swelling out.
static func _puffs(root: Node3D, m: Kit, limb: Limb, lateral: float) -> void:
	var rings: Array = (m.cut.get("puffs", {}) as Dictionary).get(limb.name, [])
	for k in rings.size():
		var t: float = rings[k]
		# Round the outside only: the inside, against the trunk, stays the
		# sleeve.
		plate(root, "Puff", limb.wrap(t, t + 0.11, lateral, 2.0, 0.006, 0.01), 0.008, m.fabric, 24, 3)


## How much slimmer `build`'s upper arm is than Build A's ("m") round its
## outside, near the shoulder, where a pad sits: 0 for Build A and for
## anything as broad.
static func arm_shortfall(build: String) -> float:
	var own := BodyFit.build_of(build)
	if own == "m":
		return 0.0
	var short := 0.0
	var n := 0
	for t: float in [0.05, 0.15, 0.25]:
		for a: float in [PI * 0.1, PI * 0.3, PI * 0.5, PI * 0.7, PI * 0.9]:
			short += BodyFit.limb_reach("m", "UpperArm", t, a, 1.0) - BodyFit.limb_reach(own, "UpperArm", t, a, 1.0)
			n += 1
	return maxf(short / n, 0.0)


## A forearm piece: an elbow cop and a guard down the back of the forearm
## (a full vambrace on heavy); the left arm's carries a small lit display.
static func forearm(weight: String, style: Dictionary, out: float, build := "m") -> Node3D:
	var root := _root("BracerModel")
	var m := Kit.new(style)
	var arm := Limb.new(build, "LowerArm", out)
	if m.cut.get("set", "") != "":
		return _set_forearm(root, m, arm, out)
	var lateral := PI * 0.5 * out
	# The elbow: a faceted cup over the point of it, at the back in the rest
	# pose.
	var shell := kit_of(weight, m) == "shell"
	hard(root, "Elbow", arm.wrap(-0.13, 0.15, PI, 0.95, 0.006), bossed([[0.3, 0.0], [0.7, 0.0], [1.0, 0.35], [1.0, 0.65], [0.7, 1.0], [0.3, 1.0],
			[0.0, 0.65], [0.0, 0.35]], 0.003 if shell else 0.0, 0.021 if shell else 0.012, 0.58), m.plate, m.plate2 if shell else m.fabric, -0.002)
	if shell:
		# Two half shells round the forearm, closed by clasps.
		var top := 0.19
		for half: float in [0.0, PI]:
			hard(root, "Bracer", arm.wrap(top, 0.88, lateral + half, PI * 0.5 - 0.06, 0.01), bossed([[0.1, 0.0], [0.9, 0.0], [1.0, 0.1], [1.0, 0.86],
					[0.8, 1.0], [0.2, 1.0], [0.0, 0.86], [0.0, 0.1]], 0.005, 0.016, 0.72), m.plate, null, -0.002, 0.006)
		for t: float in [0.32, 0.72]:
			for a: float in [lateral - PI * 0.5, lateral + PI * 0.5]:
				on(root, "Clasp", Vector3(0.03, 0.022, 0.008), m.strap, arm.at(t, a, 0.009), arm.at(t, a) - arm.at(t, a + PI), 0.002)
	else:
		# A guard round the outside of the forearm on two straps.
		var guard := {"light": 1.15, "medium": 1.4}.get(weight, 1.4) as float
		for t: float in [0.36, 0.7]:
			limb_strap(root, m, arm, t, lateral + PI, PI - guard + 0.25, -0.3 * signf(lateral))
		hard(root, "Bracer", arm.wrap(0.24, 0.9, lateral, guard, 0.007), G.mirrored([[0.0, 1.0, 0.008], [0.5, 1.0, 0.007], [0.9, 0.86, 0.001], [1.0, 0.7, 0.001],
				[0.8, 0.04, 0.001], [0.7, 0.0, 0.002], [0.36, 0.0, 0.006], [0.0, 0.0, 0.006]],
				[[0, 1, 6, 7], [1, 2, 3, 6], [3, 4, 5, 6]]), m.plate, m.fabric if weight != "light" else null, -0.004)
	if out < 0.0:
		var at := arm.at(0.62, lateral, 0.0255 if shell else 0.0145)
		on(root, "Display", Vector3(0.04, 0.028, 0.004), m.dim, at, arm.at(0.62, lateral) - arm.at(0.62, lateral + PI), 0.001)
	return G.merge(root, true, m.wear)


## A thigh piece for the side `out`: a plate down the front and outside
## ("Tasset", two lames on heavy), and on the right a drop-leg pouch on two
## straps.
static func thigh(weight: String, style: Dictionary, out: float, build := "m") -> Node3D:
	var root := _root("TassetModel")
	var m := Kit.new(style)
	var leg := Limb.new(build, "UpperLeg", out)
	match m.cut.get("set", ""):
		"ronin":
			return _ronin_thigh(root, m, leg, out)
		"apex":
			return _apex_thigh(root, m, leg, out)
	# Turned out from the groin, so the inner edge clears the hips.
	var centre := 0.65 * out
	# The look's own thigh (`cut` "tasset"): "plate" the weight's, "soft"
	# a padded cloth panel, "none" no plate (the pouch and straps only).
	var kind: String = m.cut_of("tasset", out, "plate")
	if kind == "soft":
		plate(root, "Tasset", shaped(leg.wrap(0.13, 0.56, centre, 1.05, 0.009, 0.006),
				[[0.0, 0.55], [0.3, 0.85], [0.8, 1.0], [1.0, 0.82]]), 0.012, m.fabric, 14, 9, 0.008)
	match "" if kind != "plate" else weight:
		"":
			if kind == "none" and out < 0.0:
				# No plate: a strap round the thigh, so the leg still reads kitted.
				plate(root, "LegStrap", leg.wrap(0.3, 0.335, PI * 0.5 * out, 2.3, 0.008), 0.006, m.strap, 20, 1)
		"heavy":
			# A full cuisse down the front and outside: a long upper plate cut
			# on a slant, a second one following it down to the knee, and a plate over the back of the thigh.
			var cuisse := leg.wrap(0.13, 0.86, centre, 1.25, 0.011, 0.004)
			var turn := out < 0.0
			hard(root, "Tasset1", cuisse, bossed(flipped([[0.12, 0.18], [0.28, 0.05], [0.72, 0.0], [0.88, 0.06], [0.96, 0.3], [0.96, 0.5], [0.08, 0.35]], turn),
					0.002, 0.013, 0.78), m.plate2, null, -0.004)
			hard(root, "Tasset", cuisse, bossed(flipped([[0.06, 0.4], [1.0, 0.56], [1.0, 0.88], [0.84, 1.0], [0.5, 1.0], [0.2, 0.94], [0.06, 0.8]], turn),
					0.004, 0.021, 0.74), m.plate, null, -0.003, 0.005)
			# Its inner edge kept back from the other leg's (a slim build's
			# thighs stand close), its outer edge round to the tassets.
			hard(root, "ThighBack", leg.wrap(0.3, 0.74, PI - 0.11 * out, 0.94, 0.012, 0.004), bossed(cut_corners(0.16, 0.14), 0.002, 0.012, 0.76),
					m.plate2, null, -0.005)
		"medium":
			# One plate down the front and outside, on two straps.
			# Narrower than the leg is round, so the pads, not the thighs,
			# carry the frame's width.
			hard(root, "Tasset", leg.wrap(0.15, 0.66, centre, 0.92, 0.009, 0.004), bossed([[0.0, 0.84], [0.0, 0.3], [0.26, 0.0], [0.74, 0.0], [1.0, 0.3], [1.0, 0.84], [0.8, 1.0], [0.2, 1.0]], 0.001, 0.009, 0.76), m.plate, m.fabric, -0.003)
		_:
			hard(root, "Tasset", leg.wrap(0.16, 0.54, centre, 0.8, 0.008, 0.004), bossed([[0.0, 0.8], [0.0, 0.4], [0.3, 0.0], [0.7, 0.0], [1.0, 0.4], [1.0, 0.8], [0.8, 1.0], [0.2, 1.0]], 0.001, 0.007, 0.78), m.plate, null, -0.004)
	# A full cuisse needs no straps: its pouch is bolted to it.
	if weight != "heavy" and (out > 0.0 or kind == "plate"):
		for k in 2:
			var t := 0.27 + k * 0.23
			plate(root, "LegStrap", leg.wrap(t, t + 0.035, PI, PI - 0.001, 0.005), 0.004, m.strap, 24, 1)
			var a := centre - 1.35 * out
			on(root, "StrapClip", Vector3(0.026, 0.036, 0.006), m.strap, leg.at(t + 0.017, a, 0.006), leg.at(t + 0.017, a) - leg.at(t + 0.017, a + PI), 0.002)
	if out > 0.0:
		var at := leg.at(0.38, PI * 0.5, 0.037 if weight == "heavy" else 0.01)
		pouch(root, m, Vector3(0.075, 0.13, 0.032), at, Vector3(1, 0, 0))
		if "spine" in m.details:
			on(root, "LegLight", Vector3(0.006, 0.05, 0.004), m.glow, at + Vector3(0.034, -0.01, -0.02), Vector3(1, 0, 0), 0.001)
	_puffs(root, m, leg, centre)
	return G.merge(root, true, m.wear, SOIL_THIGH)


## A shin piece: a knee cop over the knee and a guard down the shin, a full
## greave with a steel ridge on heavy.
## How near the middle a build's ankles stand (`BodyFit` "Foot", metres)
## for its heavy greaves to leave the inside of the leg open (`shin`).
const TIGHT_ANKLES := 0.1


static func shin(weight: String, style: Dictionary, out: float, build := "m") -> Node3D:
	var root := _root("ShinModel")
	var m := Kit.new(style)
	var leg := Limb.new(build, "LowerLeg", out)
	if m.cut.get("set", "") != "":
		return _set_shin(root, m, leg, out)
	# A faceted cup close over the kneecap, its edges down on the leg.
	hard(root, "Knee", leg.wrap(-0.075, 0.12, 0.0, 0.86, 0.007, 0.004), bossed([[0.3, 0.0], [0.7, 0.0], [0.98, 0.36], [0.9, 0.72], [0.66, 1.0], [0.34, 1.0], [0.1, 0.72], [0.02, 0.36]], 0.003 if weight == "heavy" else 0.001, 0.024 if weight == "heavy" else 0.014, 0.56), m.plate, m.plate2 if weight == "heavy" else m.fabric, -0.002)
	for k in 2 if weight != "heavy" else 1:
		var t := 0.04 + k * 0.1
		plate(root, "KneeStrap", leg.wrap(t, t + 0.03, PI, PI - 0.001, 0.004), 0.004, m.strap, 24, 1)
	# Down the shin, a long plate with a raised face down its middle.
	var greave := [[0.0, 1.0, 0.004], [0.4, 1.0, 0.003], [0.8, 0.9, 0.001], [1.0, 0.74, 0.001], [0.86, 0.1, 0.001], [0.66, 0.0, 0.001], [0.0, 0.0, 0.004],
			[0.0, 0.94, 0.013], [0.3, 0.94, 0.012], [0.42, 0.7, 0.012], [0.3, 0.06, 0.011], [0.0, 0.06, 0.011]]
	var cuts := [[0, 1, 8, 7], [1, 2, 9, 8], [2, 3, 9], [3, 4, 10, 9], [4, 5, 10], [5, 6, 11, 10], [7, 8, 9, 10, 11]]
	match weight:
		"heavy":
			# A full greave: the front shell, a calf plate behind and wings
			# off the sides of the knee.
			# Where the ankles stand close (a slim build), the greave and calf
			# plate leave the inside of the leg open, so a boot thruster's
			# cuff still fits round the ankle without reaching the other.
			var trim := 0.27 if absf(BodyFit.bone(build, "Foot").x) < TIGHT_ANKLES else 0.0
			hard(root, "Greave", leg.wrap(0.14, 0.82, trim * out, 1.8 - trim, 0.008, 0.004), G.mirrored(greave.map(func(q: Array) -> Array: return [q[0], q[1], q[2] * 1.75]), cuts), m.plate, null, -0.003, 0.006)
			hard(root, "Calf", leg.wrap(0.18, 0.8, PI - trim * out, 1.2 - trim, 0.0135, 0.004), bossed(cut_corners(0.18, 0.1), 0.002, 0.016, 0.72),
					m.plate2, null, -0.006)
			# On the outside only: inside, the knees meet.
			on(root, "KneeHinge", Vector3(0.04, 0.04, 0.01), m.metal, leg.at(0.02, out * 1.35, 0.008), leg.at(0.02, out * 1.35) - leg.at(0.02, out * 1.35 + PI), 0.004)
		"medium":
			hard(root, "Greave", leg.wrap(0.15, 0.8, 0.0, 1.35, 0.008, 0.004), G.mirrored(greave, cuts), m.plate, m.fabric, -0.003)
			hard(root, "Calf", leg.wrap(0.24, 0.62, PI, 0.9, 0.012, 0.003), bossed(cut_corners(0.2, 0.16), 0.0, 0.007, 0.78), m.plate, null, -0.006)
			limb_strap(root, m, leg, 0.3, PI, PI - 1.0, out * 1.75)
			limb_strap(root, m, leg, 0.68, PI, PI - 1.0, out * 1.75)
		_:
			hard(root, "Greave", leg.wrap(0.17, 0.82, 0.0, 1.05, 0.007, 0.003), G.mirrored(greave, cuts), m.plate, null, -0.003)
			limb_strap(root, m, leg, 0.45, PI, PI - 0.8, out * 1.75)
	return G.merge(root, true, m.wear, SOIL_SHIN)


## Where a pad's dome starts in past the joint (`pauldron`'s), stood off by
## `stand`.
static func _pad_start(arm: Limb, build: String, stand: float) -> float:
	var joint := absf(BodyFit.bone(build, "UpperArm").x)
	return -minf(0.16, (joint * 0.4 - 0.0275 - 0.015 - stand) / arm.length)




## ---------------------------------------------------------------- sets
## Frames of their own feel, not a vest over a suit (Caleb: the first cut
## read too close to the tactical frames): no carrier, webbing or pouches,
## plates with outlines of their own laid close on the body. Both looks are
## Caleb's picks from the ones drawn for him.
##
## Ronin, "Wandering Blade": a masterless samurai's armor. A smooth black
## lacquered cuirass edged in gold over three laced crimson lames, one big
## hanging guard on the left shoulder and only a small cap on the sword
## arm's, splints over cloth wrapping on the forearms and shins, laced
## panels on the thighs and a knotted sash.
##
## Apex, "Slipstream": a racing machine worn as a suit. Thin white shells
## whose edges run on into each other from the collarbone to the ankle, a
## dark channel down the chest, and one orange stripe that follows the lines.

## How far off the skin a set's plates lie: next to nothing.
const SKIN_GAP := 0.008


## The value at `x` on a smooth curve through `rows`, each [x, value, ...]
## with x rising; `col` picks the value.
static func curve(rows: Array, x: float, col := 1) -> float:
	var n := rows.size()
	if x <= rows[0][0]:
		return rows[0][col]
	if x >= rows[n - 1][0]:
		return rows[n - 1][col]
	var k := 0
	while x > rows[k + 1][0]:
		k += 1
	var slope := func(i: int) -> float:
		var a: Array = rows[maxi(i - 1, 0)]
		var b: Array = rows[mini(i + 1, n - 1)]
		return (float(b[col]) - float(a[col])) / (float(b[0]) - float(a[0]))
	var wide: float = rows[k + 1][0] - rows[k][0]
	var u: float = (x - rows[k][0]) / wide
	return hermite(rows[k][col], rows[k + 1][col], slope.call(k) * wide, slope.call(k + 1) * wide, u)


static func hermite(a: float, b: float, da: float, db: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return a * (2.0 * u3 - 3.0 * u2 + 1.0) + da * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + db * (u3 - u2)


## A plate's inner face on the trunk between two curves: `rows` are [height
## f, angle of one edge, angle of the other], rising, angles from `base` (0
## the front, PI the back) toward `side`. `gap` off the skin, `rise` more at
## the top edge (a lame lapped over the one above it), `bulge` in the middle;
## the top edge falls by `slope` toward the second curve.
static func trunk_region(b: Trunk, rows: Array, base: float, side: float, gap: float, rise := 0.0, bulge := 0.0,
		slope := 0.0) -> Callable:
	return func(u: float, v: float) -> Vector3:
		var f := lerpf(rows[0][0], rows[-1][0], v)
		var a0 := base + side * curve(rows, f, 1)
		var a1 := base + side * curve(rows, f, 2)
		var far := u if side > 0.0 else 1.0 - u
		f -= slope * far * far * smoothstep(0.4, 1.0, v)
		return b.at(f, lerpf(minf(a0, a1), maxf(a0, a1), u), gap + rise * v + bulge * sin(PI * u) * sin(PI * v),
				clampf(minf(DRAPE, 0.9 - f), 0.0, DRAPE))


## A ribbon on the trunk along a curve: `path` is [angle toward `side`,
## height f, width in metres] from its low end, `wider` added to the width.
static func trunk_ribbon(b: Trunk, path: Array, side: float, gap: float, wider: float) -> Callable:
	var marks := []
	for i in path.size():
		marks.append([float(i)] + (path[i] as Array))
	var tall := b.high - b.low
	return func(u: float, v: float) -> Vector3:
		var x := v * (path.size() - 1)
		var mid := Vector2(curve(marks, x, 1), curve(marks, x, 2))
		var ahead := Vector2(curve(marks, x + 0.05, 1), curve(marks, x + 0.05, 2)) - Vector2(curve(marks, x - 0.05, 1), curve(marks, x - 0.05, 2))
		# In metres, near enough, to turn square to the way it runs.
		var reach := BodyFit.reach(b.build, b.y(mid.y), mid.x * side)
		var along := Vector2(ahead.x * reach, ahead.y * tall).normalized()
		var off := (u - 0.5) * side * (curve(marks, x, 3) + wider)
		var a := mid.x + along.y * off / reach
		var f := mid.y - along.x * off / tall
		return b.at(f, a * side, gap, clampf(minf(DRAPE, 0.9 - f), 0.0, DRAPE))


## The same on a limb: `rows` are [t down the limb, angle, angle], angles
## from the front toward the outside (`Limb.side`).
static func limb_region(limb: Limb, rows: Array, gap: float, rise := 0.0, bulge := 0.0) -> Callable:
	var t0: float = rows[0][0]
	var t1: float = rows[-1][0]
	# Past the joint it follows the limb above, as any wrap does.
	var over := limb.wrap(t0, t1, 0.0, PI, 0.0)
	return func(u: float, v: float) -> Vector3:
		var t := lerpf(t1, t0, v)
		var a0 := limb.side * curve(rows, t, 1)
		var a1 := limb.side * curve(rows, t, 2)
		var a := lerpf(minf(a0, a1), maxf(a0, a1), u)
		var g := gap + rise * v + bulge * sin(PI * u) * sin(PI * v)
		if t >= 0.0:
			return limb.at(t, a, g)
		var p: Vector3 = over.call(a / TAU + 0.5, v)
		return p + Vector3(sin(a), 0.0, -cos(a)) * g


## Which way is out from the surface `point` at (u, v).
static func way_out(point: Callable, u: float, v: float) -> Vector3:
	var eu := 0.02 if u < 0.5 else -0.02
	var ev := 0.02 if v < 0.5 else -0.02
	var here: Vector3 = point.call(u, v)
	var du: Vector3 = (point.call(u + eu, v) - here) / eu
	var dv: Vector3 = (point.call(u, v + ev) - here) / ev
	return dv.cross(du).normalized()


## A bead along a line on the plate `point`: `line` are [u, v] in order,
## `lift` off the plate's inner face.
static func line(root: Node3D, part: String, point: Callable, path: Array, lift: float, material: Material, wide := 0.004, high := 0.0015,
		closed := false) -> void:
	var at := PackedVector3Array()
	var ways := PackedVector3Array()
	if not closed:
		# A few marks drawn as one smooth curve that follows the surface.
		var marks := []
		for i in path.size():
			marks.append([float(i)] + (path[i] as Array))
		var steps := (path.size() - 1) * 5
		path = range(steps + 1).map(func(i: int) -> Array: return [curve(marks, i / 5.0, 1), curve(marks, i / 5.0, 2)])
	for q: Array in path:
		var n := way_out(point, q[0], q[1])
		ways.append(n)
		at.append((point.call(q[0], q[1]) as Vector3) + n * lift)
	G.add(root, part, G.bead(at, ways, wide, high, closed), material)


## A plate edged all round in `edging`.
static func edged(root: Node3D, part: String, point: Callable, thick: float, material: Material, edging: Material, cols := 14, rows := 7,
		tuck := 0.0, wide := 0.006) -> void:
	plate(root, part, point, thick, material, cols, rows, tuck)
	var path := []
	for i in cols:
		path.append([float(i) / cols, 0.0])
	for j in rows:
		path.append([1.0, float(j) / rows])
	for i in cols:
		path.append([1.0 - float(i) / cols, 1.0])
	for j in rows:
		path.append([0.0, 1.0 - float(j) / rows])
	line(root, "PlateRim", point, path, thick * 0.3 - tuck, edging, wide, thick * 0.35 + 0.0016, true)


## A pair of cord ties over the top edge of the plate `point` at `u`, from
## `above` metres over it onto what it laps to `below` metres down its face.
static func tie(root: Node3D, point: Callable, u: float, thick: float, material: Material, above := 0.005, below := 0.016) -> void:
	var top: Vector3 = point.call(u, 1.0)
	var down: Vector3 = (point.call(u, 0.8) - top).normalized()
	var n := way_out(point, u, 1.0)
	var across := down.cross(n).normalized()
	for k: float in [-0.006, 0.006]:
		var at := PackedVector3Array([top - down * above - n * 0.005, top - down * 0.001 + n * (thick + 0.001), top + down * below + n * thick])
		for i in at.size():
			at[i] += across * k
		G.add(root, "Lace", G.bead(at, PackedVector3Array([(n - down).normalized(), n, n]), 0.0065, 0.003), material)


## A cloth tie round a limb at `t`, `high` metres tall: out over the splints
## `half` either side of `centre`, in on the wound cloth behind.
static func cloth_tie(root: Node3D, part: String, limb: Limb, t: float, centre: float, half: float, over: float, under: float,
		material: Material) -> void:
	plate(root, part, func(u: float, v: float) -> Vector3:
		var a := (u * 2.0 - 1.0) * PI
		return limb.at(t + (1.0 - v) * 0.02 / limb.length, centre + a, lerpf(over, under, smoothstep(half, half + 0.5, absf(a)))),
			0.003, material, 24, 2)


## Cloth wound round a limb from `t0` to `t1` in `turns` lapped folds,
## slanting a little.
static func wound(root: Node3D, limb: Limb, t0: float, t1: float, turns: int, material: Material, gap := 0.0045, behind := 0.0) -> void:
	for k in turns:
		var a := lerpf(t0, t1, float(k) / turns)
		var b := lerpf(t0, t1, (k + 1.25) / turns)
		var slant := 0.012 * (1.0 if k % 2 == 0 else -1.0)
		plate(root, "Wrap", func(u: float, v: float) -> Vector3:
			var ang := (u * 2.0 - 1.0) * PI
			return limb.at(clampf(lerpf(b, a, v) + slant * sin(ang), 0.0, 1.0), ang, gap + 0.0015 * v + behind * smoothstep(0.0, 1.0, -cos(ang))), 0.0035, material, 18, 3)


static func _ronin_torso(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	# The cuirass: one smooth plate in front and one behind, cut round the
	# armholes, meeting under the arms.
	var chest := b.wrap(0.485, 0.87, -1.5, 1.5, 0.008, 0.02, 0.004, 0.0, DRAPE)
	edged(root, "Chest", chest, 0.01, m.plate2, m.metal, 24, 12, 0.002)
	var back := shaped(b.wrap(0.485, 0.9, PI - 1.52, PI + 1.52, 0.012, 0.03, 0.0, 0.0, 0.08), [[0.0, 1.0], [0.7, 0.97], [1.0, 0.86]])
	edged(root, "Back", back, 0.01, m.plate2, m.metal, 24, 12, 0.002)
	# Three laced lames round the belly, each lapped over the one above: a
	# broad one in front and behind, narrower ones under them at the sides.
	for k in 3:
		var top := 0.52 - k * 0.095
		var low := top - 0.112
		for side: float in [-1.0, 1.0]:
			edged(root, "Side", trunk_region(b, [[low, 0.68, PI - 0.6], [minf(top - 0.012, 0.476), 0.68, PI - 0.6]], 0.0, side, 0.007, 0.007), 0.006,
					m.plate, m.metal, 14, 3)
		for base: float in [0.0, PI]:
			var w := (0.84 if base == 0.0 else 0.74) - k * 0.02
			# Its top edge arches up in the middle.
			var arched := func(u: float, v: float) -> Vector3:
				var x := u * 2.0 - 1.0
				var f := lerpf(low, top - 0.018 * x * x, v)
				return b.at(f, base + x * w, 0.0135 + 0.0085 * v, clampf(minf(DRAPE, 0.9 - f), 0.0, DRAPE))
			edged(root, "Belly" if base == 0.0 else "BackLame", arched, 0.007, m.plate, m.metal, 14, 4)
			for u: float in [0.13, 0.87]:
				tie(root, arched, u, 0.007, m.metal)
	# A gold ring and its cord toggle each shoulder strap to the cuirass.
	var strap_x := absf(BodyFit.bone(b.build, "UpperArm").x) * 0.37
	for side: float in [-1.0, 1.0]:
		var a := 0.0
		while a < 1.2 and absf(b.at(0.875, a * side).x) < strap_x + 0.004:
			a += 0.01
		a *= side
		var reach := BodyFit.reach(b.build, b.y(0.875), a)
		var spot := func(x: float, y: float, off: float) -> Vector3:
			return b.at(0.875 + y / (b.high - b.low), a + x / reach, off)
		var n := b.normal(0.875, a, 0.014)
		var ring := PackedVector3Array()
		var ways := PackedVector3Array()
		for k in 12:
			ring.append(spot.call(0.011 * cos(TAU * k / 12), 0.013 + 0.008 * sin(TAU * k / 12), 0.0175))
			ways.append(n)
		G.add(root, "Toggle", G.bead(ring, ways, 0.006, 0.005, true), m.metal)
		G.add(root, "Toggle", G.bead(PackedVector3Array([spot.call(0.0, 0.011, 0.021), spot.call(0.0, -0.006, 0.0215), spot.call(0.0, -0.022, 0.0215)]),
				PackedVector3Array([n, n, n]), 0.007, 0.004), m.metal)
	return G.merge(root, true, m.wear)


static func _apex_torso(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	# Every edge is drawn clear of the armholes already.
	b.armhole = 0.0
	var g := SKIN_GAP
	for side: float in [-1.0, 1.0]:
		# The chest shell over the pec, its line running on down the belly to
		# the belt; split under the pec, where the body bends.
		var pec := trunk_region(b, [[0.5, 0.045, 0.78], [0.56, 0.04, 0.98], [0.64, 0.04, 0.97], [0.76, 0.045, 0.94], [0.91, 0.07, 0.9]],
				0.0, side, g, 0.0, 0.007, 0.075)
		plate(root, "Chest", pec, 0.01, m.plate, 14, 10, 0.003)
		var belly := trunk_region(b, [[0.205, 0.03, 0.36], [0.33, 0.035, 0.4], [0.43, 0.04, 0.55], [0.51, 0.045, 0.78]], 0.0, side, g - 0.002)
		plate(root, "Belly", belly, 0.008, m.plate, 10, 8, 0.002)
		# The stripe, up the belly's edge and round under the arm to the back,
		# on a dark bed.
		var sweep := [[0.44, 0.205, 0.016], [0.475, 0.31, 0.018], [0.62, 0.41, 0.026], [0.9, 0.485, 0.034], [1.3, 0.53, 0.03], [1.75, 0.55, 0.024], [2.3, 0.54, 0.018]]
		plate(root, "SideBed", trunk_ribbon(b, sweep, side, 0.002, 0.012), 0.004, m.rubber, 4, 20)
		plate(root, "Side", trunk_ribbon(b, sweep, side, 0.006, 0.0), 0.005, m.plate2, 5, 20)
		# Two fine seams down the shell.
		var u := func(x: float) -> float: return x if side > 0.0 else 1.0 - x
		line(root, "PanelLine", pec, [[u.call(0.86), 0.97], [u.call(0.66), 0.7], [u.call(0.58), 0.4], [u.call(0.56), 0.05]], 0.0098, m.rubber, 0.0045, 0.0022)
		line(root, "PanelLine", belly, [[u.call(0.56), 0.92], [u.call(0.5), 0.6], [u.call(0.48), 0.3], [u.call(0.46), 0.03]], 0.0078, m.rubber, 0.0045, 0.0022)
	# The channel between them.
	plate(root, "Channel", b.wrap(0.205, 0.9, -0.055, 0.055, 0.003, 0.0, 0.0, 0.0, DRAPE), 0.003, m.rubber, 2, 12)
	# The back: one long shield tapering to a point, its tail on its own,
	# with a low spine down it.
	var shield := trunk_region(b, [[0.47, -0.66, 0.66], [0.55, -0.84, 0.84], [0.64, -0.82, 0.82], [0.78, -0.74, 0.74], [0.9, -0.74, 0.74]],
			PI, 1.0, g, 0.0, 0.005)
	plate(root, "Back", shield, 0.01, m.plate, 20, 10, 0.003)
	var tail := trunk_region(b, [[0.215, -0.08, 0.08], [0.25, -0.2, 0.2], [0.36, -0.43, 0.43], [0.48, -0.67, 0.67]], PI, 1.0, g - 0.002)
	plate(root, "BackLow", tail, 0.008, m.plate, 14, 8, 0.002)
	for side: float in [-1.0, 1.0]:
		var u := func(x: float) -> float: return 0.5 + x * 0.5 * side
		line(root, "PanelLine", shield, [[u.call(0.98), 0.62], [u.call(0.66), 0.5], [u.call(0.56), 0.3], [u.call(0.72), 0.04]], 0.0098, m.rubber, 0.0045, 0.0022)
		line(root, "Stripe", shield, [[u.call(0.96), 0.8], [u.call(0.7), 0.9], [u.call(0.5), 0.985]], 0.0098, m.plate2, 0.006, 0.0022)
	return G.merge(root, true, m.wear)


## Shoulders and upper arms: the Ronin's big hanging guard on the left and a
## small close cap on the right, the Apex's teardrop cap with its stripe.
static func _ronin_pad(root: Node3D, m: Kit, arm: Limb, lateral: float, build: String) -> Node3D:
	var t0 := _pad_start(arm, build, 0.0)
	var guard := arm.side < 0.0
	edged(root, "Pad", arm.wrap(t0, 0.27, lateral, 1.25, SKIN_GAP, 0.004, 0.0, 0.012, 0.6), 0.008, m.plate2, m.metal, 14, 8, 0.002)
	edged(root, "Pad1", arm.wrap(0.245, 0.4, lateral, 1.15, 0.006), 0.006, m.plate2, m.metal, 12, 3)
	plate(root, "ArmTie", arm.wrap(0.5, 0.56, lateral, 1.9, 0.004), 0.004, m.fabric, 20, 1)
	if not guard:
		return G.merge(root, true, m.wear)
	# Four broad plates laced one over the other, hung from a rail that turns
	# out along the top: slightly curved, off the arm, parallel to it.
	var reach := 0.0
	for k in 8:
		reach = maxf(reach, absf(arm.at(k * 0.07, lateral, 0.0).x))
	var stand := reach + 0.024
	var half := 0.088
	var board := func(y: float, x: float, off: float) -> Vector3:
		return Vector3(arm.side * (stand + off - 0.026 * x * x), y, half * x * -arm.side)
	var top := 0.055
	var step := 0.062
	for k in 4:
		var high := top - k * step
		var lame := func(u: float, v: float) -> Vector3:
			return board.call(high - step * 1.16 * (1.0 - v), 1.0 - u * 2.0, 0.008 * v) * Vector3(1, 1, -1)
		edged(root, "Guard%d" % k, lame, 0.006, m.plate, m.metal, 8, 3)
		if k > 0:
			for u: float in [0.22, 0.78]:
				tie(root, lame, u, 0.006, m.dim)
	var rail := func(u: float, v: float) -> Vector3:
		return board.call(top - 0.004 + 0.026 * v, 1.0 - u * 2.0, 0.002 + 0.016 * v * v) * Vector3(1, 1, -1)
	edged(root, "GuardRail", rail, 0.005, m.plate2, m.metal, 8, 3)
	# Hung from the cap on two cords.
	for z: float in [-0.035, 0.035]:
		var a := arm.at(0.03, lateral, SKIN_GAP + 0.008)
		var end := Vector3(arm.side * (stand + 0.002), top - 0.012, z)
		a.z = z
		G.add(root, "Lace", G.bead(PackedVector3Array([a, end]), PackedVector3Array([Vector3.UP, Vector3.UP]), 0.007, 0.004), m.dim)
	return G.merge(root, true, m.wear)


static func _apex_pad(root: Node3D, m: Kit, arm: Limb, lateral: float, build: String) -> Node3D:
	var t0 := _pad_start(arm, build, 0.0)
	# Round over the shoulder, drawn in to a blunt point below.
	var cap := shaped(arm.wrap(t0, 0.36, lateral, 1.2, SKIN_GAP, 0.008, 0.0, 0.012, 0.62), [[0.0, 0.42], [0.12, 0.62], [0.3, 0.9], [0.45, 1.0], [1.0, 1.0]])
	plate(root, "Pad", cap, 0.01, m.plate, 18, 12, 0.004)
	line(root, "PadEdge", cap, [[0.1, 0.8], [0.09, 0.55], [0.12, 0.3], [0.24, 0.13], [0.5, 0.09], [0.76, 0.13], [0.88, 0.3], [0.91, 0.55], [0.9, 0.8]],
			0.0098, m.plate2, 0.005, 0.0008)
	return G.merge(root, true, m.wear)


## The waist: the Ronin's wound sash, knotted on the left with two short
## tails; the Apex's flat white belt in three pieces.
static func _set_belt(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	if m.cut.get("set", "") == "ronin":
		for k in 3:
			var f := 0.045 + k * 0.045
			var slant := 0.009 * (1.0 if k % 2 == 0 else -1.0)
			for half: float in [0.0, PI]:
				plate(root, "BeltPad" if k == 0 else "Belt", func(u: float, v: float) -> Vector3:
					var a := half + (u * 2.0 - 1.0) * PI * 0.5
					return b.at(f + 0.062 * v + slant * sin(a), a, SKIN_GAP - 0.002 + 0.003 * (2 - k) + 0.004 * sin(PI * v)), 0.006, m.fabric, 18, 4)
		# The knot and its tails.
		var a := -0.42
		var knot := b.at(0.11, a, 0.022)
		G.add(root, "Knot", G.rbox(Vector3(0.05, 0.05, 0.026), 0.011), m.fabric, knot, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.5))
		for k in 2:
			var turn := 0.3 - k * 0.45
			var tail := func(u: float, v: float) -> Vector3:
				var down := (1.0 - v) * (0.085 - k * 0.015)
				var wide := 0.034 + 0.014 * (1.0 - v)
				var across := (u - 0.5) * wide + turn * down
				return knot + b.out(a) * (0.012 - k * 0.006 + 0.003 * sin(PI * 2.0 * u)) + b.out(a + PI * 0.5) * across + Vector3(0, -0.012 - down, 0)
			G.add(root, "Tail", G.sheet(tail, 0.003, 4, 4, 0.004), m.fabric)
		return G.merge(root, true, m.wear)
	for half: float in [0.0, PI]:
		plate(root, "Belt", b.wrap(0.07, 0.165, half - PI * 0.5, half + PI * 0.5, SKIN_GAP - 0.002), 0.008, m.plate, 20, 3)
	var clasp := b.wrap(0.062, 0.173, -0.3, 0.3, SKIN_GAP + 0.0065)
	plate(root, "BeltBuckle", clasp, 0.005, m.plate, 6, 3)
	line(root, "PanelLine", clasp, [[0.5, 0.05], [0.5, 0.95]], 0.005, m.rubber, 0.003, 0.0008)
	return G.merge(root, true, m.wear)


## Forearms: the Ronin's dark splints tied over wound cloth, the left arm's
## heavier; the Apex's shell running up over the point of the elbow. The left
## one carries the display either way.
static func _set_forearm(root: Node3D, m: Kit, arm: Limb, out: float) -> Node3D:
	var lateral := PI * 0.5 * out
	var face := lateral
	var lift := SKIN_GAP + 0.01
	if m.cut.get("set", "") == "ronin":
		edged(root, "Elbow", arm.wrap(-0.13, 0.12, PI, 0.95, SKIN_GAP, 0.006), 0.008, m.plate2, m.metal, 12, 6, 0.002)
		wound(root, arm, 0.2, 0.84, 5, m.fabric)
		var splints := 4 if out > 0.0 else 5
		for k in splints:
			var x := (k - (splints - 1) * 0.5) * 0.44
			plate(root, "Bracer", arm.wrap(0.2 + 0.03 * absf(x), 0.9, lateral + x, 0.2, 0.011), 0.007, m.plate2, 4, 5, 0.001)
		for t: float in [0.34, 0.72]:
			cloth_tie(root, "ArmTie", arm, t, lateral, 1.0 if out < 0.0 else 0.8, 0.0185, 0.0105, m.fabric)
		lift = 0.0185
	else:
		var shell := limb_region(arm, [[-0.14, 2.5, 3.35], [0.0, 1.9, 3.5], [0.14, 0.95, 3.35], [0.35, 0.35, 2.9], [0.65, 0.4, 2.65], [0.9, 0.55, 2.5]],
				SKIN_GAP, 0.0, 0.004)
		plate(root, "Bracer", shell, 0.009, m.plate, 14, 14, 0.003)
	if out < 0.0:
		var at := arm.at(0.55, face, lift)
		on(root, "Display", Vector3(0.036, 0.024, 0.003), m.dim, at, arm.at(0.55, face) - arm.at(0.55, face + PI), 0.001)
	return G.merge(root, true, m.wear)


## Thighs: the Ronin's three laced panels, the Apex's blade sweeping from the
## hip in to the knee with the stripe down its outer edge.
static func _ronin_thigh(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	for k in 3:
		var top := 0.17 + k * 0.165
		var panel := limb_region(leg, [[top, -0.28 - k * 0.02, 1.62], [top + 0.19, -0.3 - k * 0.02, 1.66]], 0.0065, 0.0075)
		edged(root, "Tasset" if k == 0 else "Tasset%d" % k, panel, 0.0055, m.plate, m.metal, 12, 4)
		for u: float in [0.14, 0.86]:
			tie(root, panel, u, 0.0055, m.metal)
	return G.merge(root, true, m.wear, SOIL_THIGH)


static func _apex_thigh(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	var blade := [[0.1, 0.75, 1.5], [0.2, 0.3, 1.62], [0.4, 0.0, 1.5], [0.6, -0.22, 1.2], [0.78, -0.42, 0.92], [0.885, -0.42, 0.72]]
	plate(root, "Tasset", limb_region(leg, blade, SKIN_GAP, 0.0, 0.006), 0.01, m.plate, 14, 14, 0.003)
	var stripe := [[0.12, 1.6, 1.86], [0.2, 1.7, 1.98], [0.4, 1.58, 1.84], [0.6, 1.28, 1.52], [0.78, 1.0, 1.24], [0.9, 0.8, 1.02]]
	var bed := stripe.map(func(q: Array) -> Array: return [q[0], q[1] - 0.08, q[2] + 0.06])
	plate(root, "StripeBed", limb_region(leg, bed, 0.002), 0.004, m.rubber, 4, 12)
	plate(root, "Stripe", limb_region(leg, stripe, 0.0055), 0.005, m.plate2, 4, 12)
	return G.merge(root, true, m.wear, SOIL_THIGH)


## Knee and shin, on the leg: the Ronin's splinted greave tied over a wound
## calf, the Apex's slim shell with the stripe beside it and a calf fairing.
static func _set_shin(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	if m.cut.get("set", "") == "ronin":
		edged(root, "Knee", leg.wrap(-0.075, 0.1, 0.0, 0.95, SKIN_GAP, 0.006), 0.009, m.plate2, m.metal, 12, 6, 0.002)
		wound(root, leg, 0.17, 0.68, 5, m.fabric, 0.0045, 0.006)
		var greave := leg.wrap(0.15, 0.86, 0.0, 0.92, 0.0125)
		plate(root, "Greave", greave, 0.007, m.plate2, 12, 7, 0.001)
		for u: float in [0.2, 0.4, 0.6, 0.8]:
			line(root, "Splint", greave, [[u, 0.04], [u, 0.35], [u, 0.65], [u, 0.96]], 0.0068, m.metal, 0.005, 0.002)
		for t: float in [0.24, 0.7]:
			cloth_tie(root, "LegTie", leg, t, 0.0, 0.9, 0.022, 0.019, m.fabric)
		return G.merge(root, true, m.wear, SOIL_SHIN)
	plate(root, "Knee", shaped(leg.wrap(-0.085, 0.13, 0.12 * out, 0.82, SKIN_GAP, 0.006), [[0.0, 0.5], [0.25, 0.82], [0.5, 1.0], [0.75, 0.74], [1.0, 0.42]]),
			0.01, m.plate, 12, 8, 0.003)
	plate(root, "Greave", limb_region(leg, [[0.16, -0.62, 0.72], [0.3, -0.85, 0.88], [0.6, -0.85, 0.95], [0.86, -0.7, 0.98]], SKIN_GAP, 0.0, 0.004), 0.009,
			m.plate, 12, 9, 0.003)
	var stripe := [[0.13, 0.78, 1.0], [0.3, 0.98, 1.24], [0.6, 1.05, 1.32], [0.86, 1.08, 1.34]]
	var bed := stripe.map(func(q: Array) -> Array: return [q[0], q[1] - 0.08, q[2] + 0.06])
	plate(root, "StripeBed", limb_region(leg, bed, 0.002), 0.004, m.rubber, 4, 9)
	plate(root, "Stripe", limb_region(leg, stripe, 0.0055), 0.005, m.plate2, 4, 9)
	# A fairing over the calf, drawn back to a point.
	plate(root, "Calf", limb_region(leg, [[0.2, 1.62, 1.8], [0.36, 1.55, 2.45], [0.42, 1.52, 2.6], [0.54, 1.5, 1.8]], SKIN_GAP, 0.0, 0.003), 0.008,
			m.plate, 8, 9, 0.003)
	return G.merge(root, true, m.wear, SOIL_SHIN)


# The yoke ------------------------------------------------------------------

## A frame's yoke: the piece over the top of the shoulders and collarbone,
## from under the chest and back plates' tops up to the neck and out to the
## shoulder's point. Everything else is hung on a bone and laid over the
## widest the body gets in any stance, so up here, where a shrug lifts the
## shoulders, it stood off the resting body (Caleb: "the top part looks like
## its floating off the colorbone"). The yoke is laid on the body's own skin
## instead (the torso part shown, `PartBody`, at rest) and skinned with the
## skin's own weights, so it rests on the trapezius and collarbone in every
## pose and moves with them, as the skin under it does. Cut out of a grid of
## points cast down onto the skin over the top of each shoulder, its edges
## smooth curves (`_clip_cell`), with a rim down to the skin round them.
## The skin's mesh space: +Z front. Returns an ArrayMesh with the body's
## bone indices, to be drawn with that part's skin and skeleton; null with
## no skin to lay it on.
static func yoke(weight: String, style: Dictionary, build: String, body: Mesh) -> ArrayMesh:
	if body == null or body.get_surface_count() == 0:
		return null
	var job := yoke_job(weight, style, build, body)
	if job.has("done"):
		return job["done"]
	yoke_run(job)
	return yoke_finish(job)


## `yoke` in three steps, as `conform_job`: read the body on the main
## thread, cut the yoke anywhere (a few hundred milliseconds), make the
## mesh on the main thread.
static func yoke_job(weight: String, style: Dictionary, build: String, body: Mesh) -> Dictionary:
	if body == null or body.get_surface_count() == 0:
		return {"done": null}
	var key := "%d|%s|%d|%s" % [body.get_instance_id(), weight, str(style).hash(), build]
	if _yokes.has(key):
		return {"done": _yokes[key]}
	return {"key": key, "yoke": Yoke.new(body, build, Kit.new(style), weight)}


static func yoke_run(job: Dictionary) -> void:
	job["parts"] = (job["yoke"] as Yoke).make()


static func yoke_finish(job: Dictionary) -> ArrayMesh:
	if job.has("done"):
		return job["done"]
	if _yokes.has(job["key"]):
		return _yokes[job["key"]]
	var parts: Array = job.get("parts", [])
	var mesh: ArrayMesh = null
	if not parts.is_empty():
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[0], [], {}, G.SURFACE_FORMAT)
		mesh.surface_set_material(0, G.worn_surface())
		MeshArrays.keep(mesh, 0, parts[0])
	_yokes[job["key"]] = mesh
	return mesh


## Yokes cut, by body, weight, style and build.
static var _yokes := {}


## Lets go of every yoke and laid piece kept (`Look` calls it as it leaves
## at quit): a mesh kept in a static past the renderer's shutdown aborts
## the engine's.
static func release() -> void:
	_yokes.clear()
	_conformed.clear()
	_binds.clear()


## How a yoke is cut and laid (`yoke`).
class Yoke:
	## Grid columns across the shoulders, rows over them.
	const COLS := 44
	const ROWS := 64
	## How wide a shell's collar ring is, metres.
	const RING := 0.03
	## How wide a rolled neckline is, metres.
	const ROLL_WIDE := 0.022
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var per := 4
	var tris := PackedInt32Array()
	var m: Kit
	var weight: String
	var build: String
	## Where the rays start (y, z), the neck's axis (z) and reach, the
	## lowest the yoke comes front and back, how far out it goes.
	var from := Vector2.ZERO
	var neck_z := 0.0
	var neck_r := 0.0
	var neck_low := 0.0
	var front_low := 0.0
	var back_low := 0.0
	var side_x := 0.0
	## The height its sides start coming in from, and by how much a metre.
	var side_y := 0.0
	var taper := 0.4
	## How much lower its neckline dips in front.
	var scoop := 0.0
	## How much lower than behind it may climb the neck in front, where a
	## collarbone's hollow would leave its edge ragged.
	var dip := 0.0
	## Plate over the collarbone (a shell), not padded cloth.
	var heavy_yoke := false
	## What is being cut now (`_layers`): its name, how far its face stands
	## off the skin, and its foot.
	var layer := "all"
	## The straps' middle at the plates' tops, and how much a metre further
	## out they run as they climb.
	var strap_x := 0.0
	## Half their width.
	var strap_half := 0.019
	## How low they come, front and back: to the plates' tops.
	var strap_low := Vector2.ZERO
	## Off the skin: its face, and its rim's foot.
	var face := 0.009
	var foot := 0.003
	## How much higher it rolls at the neckline (`_face_at`).
	var roll := 0.0

	func _init(body: Mesh, b: String, kit: Kit, w: String) -> void:
		m = kit
		weight = w
		build = b
		for s in body.get_surface_count():
			var arr := MeshArrays.of(body, s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			if bo.is_empty() or v.is_empty():
				continue
			per = bo.size() / v.size()
			var base := verts.size()
			verts.append_array(v)
			normals.append_array(arr[Mesh.ARRAY_NORMAL])
			bones.append_array(bo)
			weights.append_array(we)
			var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			for i in index:
				tris.append(base + i)
		var trunk := Trunk.new(build, "Chest")
		var neck := BodyFit.bone(build, "Neck")
		var arm := BodyFit.bone(build, "UpperArm")
		# The neck's middle and reach, from the skin a little above its bone.
		var sum := Vector2.ZERO
		var n := 0
		for p in verts:
			if p.y > neck.y + 0.02 and p.y < neck.y + 0.05 and absf(p.x) < 0.08:
				sum += Vector2(p.x, p.z)
				n += 1
		neck_z = sum.y / maxi(1, n)
		var reach := 0.0
		for p in verts:
			if p.y > neck.y + 0.02 and p.y < neck.y + 0.05 and absf(p.x) < 0.08:
				reach += Vector2(p.x, p.z - neck_z).length()
		neck_r = reach / maxi(1, n) + float(m.cut.get("yoke_collar", 0.012))
		# How far up the neck it climbs: a heavy one rises into a gorget.
		neck_low = neck.y + float(m.cut.get("yoke_neck", -0.02 if weight == "heavy" else -0.04))
		from = Vector2(trunk.y(0.7), neck_z)
		# Down under the carrier's and the plates' tops.
		front_low = trunk.y(float(m.cut.get("yoke_front", 0.79)))
		back_low = trunk.y(float(m.cut.get("yoke_back", 0.9 if weight == "heavy" else 0.81)))
		side_x = absf(arm.x) - float(m.cut.get("yoke_in", 0.035))
		side_y = BodyFit.bone(build, "Shoulder").y
		scoop = float(m.cut.get("yoke_scoop", 0.01))
		dip = float(m.cut.get("yoke_dip", 0.0))
		var thick: float = {"light": 0.006, "medium": 0.008, "heavy": 0.011}.get(weight, 0.008)
		face = foot + thick
		heavy_yoke = str(m.cut.get("yoke", "plate" if weight == "heavy" else "fabric")) != "fabric"
		strap_x = absf(arm.x) * 0.37
		strap_half = float(m.cut.get("strap_half", strap_half))
		# Past a narrow plate they run on down to the carrier.
		strap_low = Vector2(trunk.y(0.876), trunk.y(0.922 if heavy_yoke else 0.896)) if float(m.cut.get("chest_w", 1.0)) > 0.9 else Vector2(front_low, back_low)

	## The yoke's layers from the skin out: [name, foot, thickness, how much
	## higher it rolls at the neck, face, rim]. A set has its own; a
	## carrier's padded cloth with a rolled collar and a buckled strap over
	## each shoulder; a shell's plate collar ring and collarbone plates over
	## thin cloth, under the same straps.
	func _layers() -> Array:
		if m.cut.get("set", "") != "":
			if m.cut["set"] == "ronin":
				# Broad lacquered straps edged in gold (`_ronin_torso` hangs
				# their toggles).
				return [["all", 0.002, 0.004, 0.0, m.plate2, m.metal], ["edge", 0.006, 0.004, 0.0, m.metal, m.metal],
						["strap", 0.0085, 0.0045, 0.0, m.plate2, m.plate2]]
			# White, with the stripe along the chest shell's top edge.
			return [["all", foot, face - foot, 0.0, m.plate, m.plate], ["stripe", face, 0.0015, 0.0, m.plate2, m.plate2],
					["channel", face, 0.0012, 0.0, m.rubber, m.rubber]]
		var clip: Material = m.metal if heavy_yoke else m.rubber
		var band := [["strap", face + 0.0005, 0.004, 0.0, m.strap, m.strap], ["buckle", face + 0.004, 0.006, 0.0, clip, clip]]
		if heavy_yoke:
			return [["all", 0.002, 0.003, 0.0, m.fabric, m.strap], ["plates", 0.004, face - 0.004, 0.0, m.plate, m.plate],
					["ring", 0.004, face + 0.005, 0.0, m.plate, m.plate]] + band
		return [["all", foot, face - foot, 0.009, m.fabric, m.strap]] + band

	## How far a point is inside the layer being cut.
	func inside(p: Vector3, front: bool) -> float:
		if layer == "all":
			return outline(p, front)
		if layer == "ring":
			return minf(outline(p, front), RING - _off_neck(p, front))
		if layer == "plates":
			var plate := minf(outline(p, front) - 0.008, _off_neck(p, front) - RING - 0.005)
			# On the back they stop at the blades' tops.
			return plate if front else minf(plate, p.y - strap_low.y + 0.012)
		if layer == "stripe":
			# Down from the neck toward the arm.
			var line_y := front_low + 0.094 - absf(p.x) * 0.55
			return minf(minf(outline(p, front) - 0.003, 0.009 - absf(p.y - line_y)), absf(p.x) - 0.016) if front else -1.0
		if layer == "channel":
			return minf(outline(p, front), 0.0065 - absf(p.x)) if front else -1.0
		# The straps, slanting in to the plates' corners, end on their
		# tops; the buckle sits on the front.
		var low := strap_low.x if front else strap_low.y
		var x := absf(p.x) - strap_x - minf(p.y - low, 0.12) * 0.42
		var run := minf(strap_half - absf(x), p.y - low)
		if layer == "strap":
			return minf(run, _off_neck(p, front) - 0.004)
		if layer == "edge":
			return minf(run, _off_neck(p, front)) + 0.004
		return minf(0.023 - absf(x), 0.016 - absf(p.y - low - 0.024)) if front else -1.0

	## How far off the neckline.
	func _off_neck(p: Vector3, front: bool) -> float:
		return Vector2(p.x, p.z - neck_z).length() - neck_r - (scoop if front else 0.0)

	## How far inside the yoke's outline a point of skin is (metres; below
	## 0 outside): above the plates' tops, off the neck, in from the arm.
	func outline(p: Vector3, front: bool) -> float:
		var low := p.y - (front_low if front else back_low)
		var collar := maxf(Vector2(p.x, p.z - neck_z).length() - neck_r - (scoop if front else 0.0), neck_low - (dip if front else 0.0) - p.y)
		# In from the arm, more so lower down, so its sides follow the
		# armholes round instead of ending square.
		var side := side_x - absf(p.x) - maxf(0.0, side_y - p.y) * taper
		return minf(minf(low, collar), side)

	## The skin under the grid: a point of skin (`_point`) for each place on
	## it, or null where the ray finds no skin.
	func _cast() -> Array:
		var out_x := side_x + 0.03
		# The skin's outline in each column's plane: segments, each end a
		# point between two vertices.
		var outline_of: Array[Array] = []
		for c in COLS:
			outline_of.append([])
		for t in tris.size() / 3:
			var p0 := verts[tris[t * 3]]
			var p1 := verts[tris[t * 3 + 1]]
			var p2 := verts[tris[t * 3 + 2]]
			# Only the trunk's top is ever met.
			if maxf(p0.y, maxf(p1.y, p2.y)) <= from.y - 0.05:
				continue
			var first := (minf(p0.x, minf(p1.x, p2.x)) + out_x) / (out_x * 2.0) * (COLS - 1.0)
			var last := (maxf(p0.x, maxf(p1.x, p2.x)) + out_x) / (out_x * 2.0) * (COLS - 1.0)
			for c in range(maxi(0, floori(first)), mini(COLS - 1, ceili(last)) + 1):
				var x := lerpf(-side_x - 0.03, side_x + 0.03, c / (COLS - 1.0))
				var ends := []
				for k in 3:
					var i := tris[t * 3 + k]
					var j := tris[t * 3 + (k + 1) % 3]
					var a := verts[i]
					var b := verts[j]
					if (a.x - x) * (b.x - x) < 0.0 or (a.x == x and b.x != x):
						var u := (x - a.x) / (b.x - a.x)
						ends.append([a.lerp(b, u), i, j, u])
				if ends.size() == 2:
					outline_of[c].append(ends)
		var dirs := PackedVector2Array()
		for r in ROWS:
			var phi := _row_turn(r)
			dirs.append(Vector2(sin(phi), cos(phi)))
		var grid := []
		for segs: Array in outline_of:
			# The furthest skin each row's ray meets: how far, which segment
			# and how far along it.
			var best := PackedFloat64Array()
			best.resize(ROWS)
			best.fill(-INF)
			var hits := []
			hits.resize(ROWS)
			for seg: Array in segs:
				var p0: Vector3 = seg[0][0]
				var p1: Vector3 = seg[1][0]
				var a := Vector2(p0.y, p0.z) - from
				var e := Vector2(p1.y - p0.y, p1.z - p0.z)
				var across := a.x * e.y - a.y * e.x
				for rows: Vector2i in _rows_over(a, a + e):
					for r in range(rows.x, rows.y + 1):
						var dir := dirs[r]
						var den := dir.x * e.y - dir.y * e.x
						if absf(den) < 1e-9:
							continue
						# from + dir s = p0 + e w
						var s := across / den
						var w := (a.x * dir.y - a.y * dir.x) / den
						if w < 0.0 or w > 1.0 or s <= best[r]:
							continue
						best[r] = s
						hits[r] = [seg, w]
			var column := []
			for hit: Variant in hits:
				if hit == null:
					column.append(null)
					continue
				var shares := {}
				for end_i in 2:
					var end: Array = hit[0][end_i]
					var share: float = (1.0 - hit[1]) if end_i == 0 else hit[1]
					shares[end[1]] = shares.get(end[1], 0.0) + share * (1.0 - end[3])
					shares[end[2]] = shares.get(end[2], 0.0) + share * end[3]
				column.append(_point(shares))
			grid.append(column)
		return grid

	## Which way row `r`'s ray leaves: 0 straight ahead, a quarter turn up.
	static func _row_turn(r: float) -> float:
		return lerpf(-0.35, PI + 0.35, r / (ROWS - 1.0))

	## The rows whose rays, or the lines they lie on, can cross the segment
	## from `a` to `b` (both seen from the rays' start), [first, last] each:
	## those between its two ends, and a row to spare.
	static func _rows_over(a: Vector2, b: Vector2) -> Array[Vector2i]:
		var turn := atan2(a.x, a.y)
		var wide := wrapf(atan2(b.x, b.y) - turn, -PI, PI)
		if absf(wide) > PI * 0.5:
			return [Vector2i(0, ROWS - 1)]
		var out: Array[Vector2i] = []
		for half in range(-1, 3):
			var one := turn + PI * half
			var low := floori((minf(one, one + wide) + 0.35) / (PI + 0.7) * (ROWS - 1.0)) - 1
			var high := ceili((maxf(one, one + wide) + 0.35) / (PI + 0.7) * (ROWS - 1.0)) + 1
			if high >= 0 and low < ROWS:
				out.append(Vector2i(maxi(low, 0), mini(high, ROWS - 1)))
		return out

	## A point of skin from its vertices' shares: [place, normal, shares, how
	## far inside the layer being cut, the bones it moves with and by how
	## much].
	func _point(shares: Dictionary) -> Array:
		var p := Vector3.ZERO
		var nn := Vector3.ZERO
		for i: int in shares:
			p += verts[i] * shares[i]
			nn += normals[i] * shares[i]
		return [p, nn.normalized(), shares, 0.0, _moved_by(shares)]

	## The skin's weights at a point of it: its vertices' bones, by share, the
	## four heaviest, [bones, weights].
	func _moved_by(shares: Dictionary) -> Array:
		var by_bone := {}
		for i: int in shares:
			for j in per:
				var w := weights[i * per + j] * float(shares[i])
				if w > 0.0:
					var bone := bones[i * per + j]
					by_bone[bone] = by_bone.get(bone, 0.0) + w
		var ranked := by_bone.keys()
		ranked.sort_custom(func(x: int, y: int) -> bool: return by_bone[x] > by_bone[y])
		var bi := PackedInt32Array([0, 0, 0, 0])
		var bw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var total := 0.0
		for k in mini(4, ranked.size()):
			bi[k] = ranked[k]
			bw[k] = by_bone[ranked[k]]
			total += bw[k]
		for k in 4:
			bw[k] /= maxf(total, 1e-6)
		return [bi, bw]

	## Between two points of skin, `u` of the way.
	func _between(a: Array, b: Array, u: float) -> Array:
		var shares := {}
		for i: int in a[2]:
			shares[i] = shares.get(i, 0.0) + a[2][i] * (1.0 - u)
		for i: int in b[2]:
			shares[i] = shares.get(i, 0.0) + b[2][i] * u
		return _point(shares)

	## The part of a grid cell inside the outline, as a polygon, and which of
	## its edges are cut (the yoke's edge there).
	func _clip_cell(corners: Array) -> Array:
		var poly := []
		var cut := []
		for k in 4:
			var a: Array = corners[k]
			var b: Array = corners[(k + 1) % 4]
			var ia: bool = a[3] >= 0.0
			var ib: bool = b[3] >= 0.0
			if ia:
				poly.append(a)
			if ia != ib:
				var u: float = a[3] / (a[3] - b[3])
				poly.append(_between(a, b, u))
				# Leaving: the edge from here to where it comes back in is cut.
				if ia:
					cut.append(poly.size() - 1)
		return [poly, cut]

	## The yoke's surface (`GearShapes.surface`); empty with no skin.
	func make() -> Array:
		if verts.is_empty():
			return []
		var grid := _cast()
		# One surface a material, whichever layers wear it.
		var by := {}
		for l: Array in _layers():
			layer = l[0]
			foot = l[1]
			face = foot + float(l[2])
			roll = l[3]
			for mat: Material in [l[4], l[5]]:
				if not by.has(mat):
					by[mat] = _surface()
			var laid := []
			for column: Array in grid:
				laid.append(column.map(func(q: Variant) -> Variant:
					return null if q == null else [q[0], q[1], q[2], inside(q[0], (q[0] as Vector3).z > neck_z), q[4]]))
			_cut(laid, by[l[4]], by[l[5]])
		var out := []
		for mat: Material in by:
			var st: SurfaceTool = by[mat]
			if not st.has_meta("used"):
				continue
			out.append([st.commit_to_arrays(), mat])
		return G.surface(out, m.wear) if not out.is_empty() else []

	## The layer's face and rim.
	func _cut(grid: Array, top: SurfaceTool, rim: SurfaceTool) -> void:
		for c in COLS - 1:
			var here: Array = grid[c]
			var beside: Array = grid[c + 1]
			for r in ROWS - 1:
				var corners := [here[r], beside[r], beside[r + 1], here[r + 1]]
				# Most of the grid is outside a strap or a buckle.
				if corners.has(null) or (corners[0][3] < 0.0 and corners[1][3] < 0.0 and corners[2][3] < 0.0 and corners[3][3] < 0.0):
					continue
				var clipped := _clip_cell(corners)
				var poly: Array = clipped[0]
				if poly.size() < 3:
					continue
				for k in range(1, poly.size() - 1):
					_tri(top, [poly[0], poly[k], poly[k + 1]])
				for k: int in clipped[1]:
					_wall(rim, poly[k], poly[(k + 1) % poly.size()])

	## How far off the skin the layer's face stands at a point: more at the
	## neckline where it rolls over.
	func _face_at(q: Array) -> float:
		if roll <= 0.0:
			return face
		var p: Vector3 = q[0]
		var d := clampf(_off_neck(p, p.z > neck_z) / ROLL_WIDE, 0.0, 1.0)
		return face + roll * sqrt(1.0 - d * d)

	## Which way the layer's face looks at a point: turned out from the neck
	## down the side of its roll.
	func _normal_at(q: Array) -> Vector3:
		var n: Vector3 = q[1]
		if roll <= 0.0:
			return n
		var p: Vector3 = q[0]
		var d := clampf(_off_neck(p, p.z > neck_z) / ROLL_WIDE, 0.0, 1.0)
		if d >= 1.0:
			return n
		var away := Vector3(p.x, 0.0, p.z - neck_z).slide(n).normalized()
		return (n + away * minf(1.2, roll / ROLL_WIDE * d / sqrt(1.0 - d * d))).normalized()

	func _surface() -> SurfaceTool:
		var st := SurfaceTool.new()
		st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		return st

	## A triangle of the face, off the skin by `_face_at`, facing out.
	func _tri(st: SurfaceTool, pts: Array) -> void:
		var off := pts.map(_face_at)
		var a: Vector3 = pts[0][0] + pts[0][1] * off[0]
		var b: Vector3 = pts[1][0] + pts[1][1] * off[1]
		var c: Vector3 = pts[2][0] + pts[2][1] * off[2]
		var turn := (b - a).cross(c - a)
		if turn.length_squared() < 1e-14:
			return
		var outward: Vector3 = pts[0][1] + pts[1][1] + pts[2][1]
		# Godot's front faces wind clockwise.
		var order := [0, 2, 1] if turn.dot(outward) > 0.0 else [0, 1, 2]
		for k: int in order:
			_vertex(st, pts[k], off[k], _normal_at(pts[k]))

	## The rim from the face down to the skin along an edge, both ways round.
	func _wall(st: SurfaceTool, a: Array, b: Array) -> void:
		var along: Vector3 = b[0] - a[0]
		if along.length_squared() < 1e-12:
			return
		var out: Vector3 = along.cross(a[1] + b[1]).normalized()
		for side: float in [1.0, -1.0]:
			var nrm: Vector3 = out * side
			var fa := _face_at(a)
			var fb := _face_at(b)
			var quad := [[a, fa], [b, fb], [b, foot], [a, fa], [b, foot], [a, foot]]
			var p0: Vector3 = a[0] + a[1] * fa
			var p1: Vector3 = b[0] + b[1] * fb
			var p2: Vector3 = b[0] + b[1] * foot
			var flip := (p1 - p0).cross(p2 - p0).dot(nrm) > 0.0
			for k in 6:
				var q: Array = quad[k if not flip else [0, 2, 1, 3, 5, 4][k]]
				_vertex(st, q[0], q[1], nrm)

	func _vertex(st: SurfaceTool, pt: Array, off: float, nrm: Vector3) -> void:
		st.set_meta("used", true)
		st.set_normal(nrm)
		st.set_bones(pt[4][0])
		st.set_weights(pt[4][1])
		st.add_vertex(pt[0] + pt[1] * off)


# Laid on the body -------------------------------------------------------------

## A piece's mesh skinned to the body under it (Caleb: all of the armor
## should be attached to the body, not floating on top of it): each vertex
## takes the bone weights of the skin under it (`Bind`, smoothed over a
## hand's width so a plate bends gently, never creases), so the piece moves
## with the skin in every pose instead of riding one bone stiffly while the
## body bends away under it. `keep` (the body skin's bind indices) limits
## the skin it is laid on to what those bones move most, so a shoulder pad
## takes the arm's weights, never the ribs' beside it. `to_body` puts the mesh where it sits at rest in
## the body's mesh space (the skeleton's); the result is drawn with the
## torso part's skin and skeleton. Built once per mesh, place and body.
static func conform(mesh: Mesh, to_body: Transform3D, body: Mesh, keep := PackedInt32Array()) -> ArrayMesh:
	var job := conform_job(mesh, to_body, body, keep)
	if job.has("done"):
		return job["done"]
	conform_run(job)
	return conform_finish(job)


## `conform` in three steps, so the costly middle one can run on a worker
## thread (`ActorSkin._lay_on_body`; a new piece took a few hundred
## milliseconds): `conform_job` on the main thread reads the meshes (a
## finished copy is in "done", null for none), `conform_run` anywhere
## works the weights out, `conform_finish` on the main thread makes the
## mesh and keeps it for every body after.
static func conform_job(mesh: Mesh, to_body: Transform3D, body: Mesh, keep := PackedInt32Array()) -> Dictionary:
	if mesh == null or body == null or body.get_surface_count() == 0:
		return {"done": null}
	# Bodies of one build but other heights hang a piece in the same place
	# in the skeleton's space, give or take rounding: one copy for all.
	var place := PackedFloat32Array()
	for v: Vector3 in [to_body.basis.x, to_body.basis.y, to_body.basis.z, to_body.origin]:
		place.append_array([snappedf(v.x, 0.0005), snappedf(v.y, 0.0005), snappedf(v.z, 0.0005)])
	var key := "%d|%s|%d|%s" % [mesh.get_instance_id(), str(place), body.get_instance_id(), str(keep)]
	if _conformed.has(key):
		return {"done": _conformed[key]}
	var bind: Bind = _binds.get(body.get_instance_id())
	if bind == null:
		bind = Bind.new(body)
		_binds[body.get_instance_id()] = bind
	if bind.verts.is_empty():
		_conformed[key] = null
		return {"done": null}
	var surfaces := []
	var materials := []
	# The hard parts of each surface: [first corner, corners] (`GearShapes.surface`).
	var rigid_list := []
	# A piece whose worn surface is still being worked out is laid with that.
	var waits: Variant = mesh.get_meta("unfinished") if mesh.has_meta("unfinished") else null
	for s in mesh.get_surface_count():
		if waits == null:
			surfaces.append(MeshArrays.copy_of(mesh, s))
		materials.append(mesh.surface_get_material(s))
		rigid_list.append(rigid_groups(mesh.get_meta("groups", [])) if materials[s] == G.worn_surface() else [])
	return {"key": key, "to_body": to_body, "bind": bind, "keep": keep, "surfaces": surfaces, "materials": materials, "rigid": rigid_list, "waits": waits}


## The hard parts, plate and metal, of a worn surface's `groups`
## (`GearShapes.surface`), each [first corner, corners].
static func rigid_groups(groups: Array) -> Array:
	return groups.filter(func(group: Array) -> bool: return group[2]) \
			.map(func(group: Array) -> Array: return [group[0], group[1]])


static func conform_run(job: Dictionary) -> void:
	var to_body: Transform3D = job["to_body"]
	var bind: Bind = job["bind"]
	var keep: PackedInt32Array = job["keep"]
	var rigid_list: Array = job.get("rigid", [])
	if job["waits"] != null:
		var made: Array = (job["waits"] as G.Unfinished).made()
		var own := (made[0] as Array).duplicate()
		# Its own places and normals: the hung piece keeps these arrays too.
		for a: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
			own[a] = (own[a] as PackedVector3Array).duplicate()
		job["surfaces"] = [own]
		rigid_list = [rigid_groups(made[1])]
	var cells := bind.grid(keep)
	# Pieces are flat shaded: the same corner comes again and again. And a
	# point takes its weights from round the skin's nearest vertex, so all
	# those over one vertex share them.
	var seen := {}
	var mixed := {}
	var normal_basis := to_body.basis.inverse().transposed()
	for s_idx in (job["surfaces"] as Array).size():
		var arr: Array = job["surfaces"][s_idx]
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(v.size() * 4)
		weights.resize(v.size() * 4)
		for i in v.size():
			v[i] = to_body * v[i]
			var cell := Vector3i((v[i] / 0.004).round())
			var w: Array = seen.get(cell, [])
			if w.is_empty():
				var near := bind.nearest(v[i], cells)
				if not mixed.has(near):
					mixed[near] = bind.mix(near, cells)
				w = mixed[near]
				seen[cell] = w
			for k in 4:
				bones[i * 4 + k] = w[0][k]
				weights[i * 4 + k] = w[1][k]
		for group: Array in rigid_list[s_idx] if s_idx < rigid_list.size() else []:
			_cluster_rigid_weights(v, arr[Mesh.ARRAY_INDEX], bones, weights, group[0], group[1])
		arr[Mesh.ARRAY_VERTEX] = v
		# Where each corner is at rest, for the marks of hits, which ride with
		# the piece (`plate_wear.gdshader`): drawn, it is skinned already.
		arr[Mesh.ARRAY_CUSTOM0] = v.to_byte_array().to_float32_array()
		if arr[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in n.size():
				n[i] = (normal_basis * n[i]).normalized()
			arr[Mesh.ARRAY_NORMAL] = n
		if arr[Mesh.ARRAY_TANGENT] != null:
			var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
			for i in t.size() / 4:
				var d := (to_body.basis * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])).normalized()
				t[i * 4] = d.x
				t[i * 4 + 1] = d.y
				t[i * 4 + 2] = d.z
			arr[Mesh.ARRAY_TANGENT] = t
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights


## Groups connected vertex-cell islands on a rigid part of a surface (its
## `n` corners from `first`) and assigns
## each island the averaged top-4 bone weights of its vertices so hard metal
## plates follow spine motion rigidly without rubber-bending.
static func _cluster_rigid_weights(verts: PackedVector3Array, indices: Variant,
		bones: PackedInt32Array, weights: PackedFloat32Array, first: int, n: int) -> void:
	if n == 0:
		return
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in n:
		parent[i] = i
	var find_root := func(x: int) -> int:
		var r := x
		while parent[r] != r:
			r = parent[r]
		while parent[x] != r:
			var nxt := parent[x]
			parent[x] = r
			x = nxt
		return r
	var union := func(a: int, b: int) -> void:
		var ra: int = find_root.call(a)
		var rb: int = find_root.call(b)
		if ra != rb:
			parent[rb] = ra
	var cell_rep := {}
	for i in n:
		var cell := Vector3i((verts[first + i] / 0.004).round())
		if cell_rep.has(cell):
			union.call(int(cell_rep[cell]), i)
		else:
			cell_rep[cell] = i
	var idx: PackedInt32Array = indices if indices != null else PackedInt32Array()
	if not idx.is_empty():
		for t in range(0, idx.size(), 3):
			var i0 := idx[t] - first
			var i1 := idx[t + 1] - first
			var i2 := idx[t + 2] - first
			if i0 < 0 or i0 >= n:
				continue
			union.call(i0, i1)
			union.call(i0, i2)
	else:
		for t in range(0, n - 2, 3):
			union.call(t, t + 1)
			union.call(t, t + 2)
	var sums := {}
	for i in n:
		var r: int = find_root.call(i)
		if not sums.has(r):
			sums[r] = {}
		var map: Dictionary = sums[r]
		for k in 4:
			var w := weights[(first + i) * 4 + k]
			if w > 0.0:
				var bi := bones[(first + i) * 4 + k]
				map[bi] = float(map.get(bi, 0.0)) + w
	var island_pack := {}
	for r: int in sums:
		var map: Dictionary = sums[r]
		var pairs := []
		for bi in map:
			pairs.append([float(map[bi]), int(bi)])
		pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var pb := PackedInt32Array([0, 0, 0, 0])
		var pw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var total := 0.0
		for k in mini(4, pairs.size()):
			total += float(pairs[k][0])
		for k in mini(4, pairs.size()):
			pb[k] = int(pairs[k][1])
			pw[k] = float(pairs[k][0]) / total if total > 1e-6 else 0.0
		island_pack[r] = [pb, pw]
	for i in n:
		var r: int = find_root.call(i)
		var pack: Array = island_pack[r]
		var pb: PackedInt32Array = pack[0]
		var pw: PackedFloat32Array = pack[1]
		for k in 4:
			bones[(first + i) * 4 + k] = pb[k]
			weights[(first + i) * 4 + k] = pw[k]


static func conform_finish(job: Dictionary) -> ArrayMesh:
	if job.has("done"):
		return job["done"]
	if _conformed.has(job["key"]):
		return _conformed[job["key"]]
	var out := ArrayMesh.new()
	for s in (job["surfaces"] as Array).size():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job["surfaces"][s], [], {},
				G.SURFACE_FORMAT if job["surfaces"][s][Mesh.ARRAY_CUSTOM1] != null \
				else Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		out.surface_set_material(s, job["materials"][s])
	# The body's shadow is made from them (`Look.shadow_body`).
	for s in out.get_surface_count():
		MeshArrays.keep(out, s, job["surfaces"][s])
	_conformed[job["key"]] = out
	return out


## Pieces laid, by piece, place, body and bones.
static var _conformed := {}
static var _binds := {}


## The skin's weights anywhere near it (`conform`): the weights of the skin's
## vertices round a point, by how near each is, the four heaviest bones.
class Bind:
	## How far round a point the skin's weights are mixed, metres.
	const REACH := 0.045
	const CELL := 0.05
	## The cells to look in, by how far out from the point's own.
	static var rings: Array[Array] = [_ring(0), _ring(1), _ring(2)]
	var verts := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var per := 4
	## Each vertex's heaviest bone.
	var main := PackedInt32Array()

	func _init(body: Mesh) -> void:
		for s in body.get_surface_count():
			var arr := MeshArrays.of(body, s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if v.is_empty() or arr[Mesh.ARRAY_BONES] == null:
				continue
			per = (arr[Mesh.ARRAY_BONES] as PackedInt32Array).size() / v.size()
			verts.append_array(v)
			bones.append_array(arr[Mesh.ARRAY_BONES])
			weights.append_array(arr[Mesh.ARRAY_WEIGHTS])
		main.resize(verts.size())
		for i in verts.size():
			var top := 0.0
			for j in per:
				if weights[i * per + j] > top:
					top = weights[i * per + j]
					main[i] = bones[i * per + j]

	static func _ring(out: int) -> Array[Vector3i]:
		var cells: Array[Vector3i] = []
		for x in range(-out, out + 1):
			for y in range(-out, out + 1):
				for z in range(-out, out + 1):
					if maxi(absi(x), maxi(absi(y), absi(z))) == out:
						cells.append(Vector3i(x, y, z))
		return cells

	## The vertices the bones `keep` move most (all of them for none), by the
	## cell they are in.
	func grid(keep: PackedInt32Array) -> Dictionary:
		var kept := {}
		for bone in keep:
			kept[bone] = true
		var cells := {}
		for i in verts.size():
			if not kept.is_empty() and not kept.has(main[i]):
				continue
			var key := Vector3i((verts[i] / CELL).floor())
			if not cells.has(key):
				cells[key] = PackedInt32Array()
			cells[key].append(i)
		return cells

	## The vertex of `cells` (`grid`) nearest `p`, or -1 with none near: the
	## skin a piece standing off the body takes after is the skin under it.
	func nearest(p: Vector3, cells: Dictionary) -> int:
		var near := -1
		var least := INF
		var cell := Vector3i((p / CELL).floor())
		for out in rings.size():
			for step: Vector3i in rings[out]:
				var within: Variant = cells.get(cell + step)
				if within == null:
					continue
				for i: int in within:
					var d := p.distance_squared_to(verts[i])
					if d < least:
						least = d
						near = i
			if near >= 0 and sqrt(least) < out * CELL:
				break
		return near

	## [bones, weights] round the vertex `near`, four each.
	func mix(near: int, cells: Dictionary) -> Array:
		if near < 0:
			return [PackedInt32Array([0, 0, 0, 0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0])]
		var by_bone := {}
		var centre := verts[near]
		var cell := Vector3i((centre / CELL).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for i: int in cells.get(cell + Vector3i(x, y, z), PackedInt32Array()):
						var d := centre.distance_to(verts[i])
						if d > REACH:
							continue
						var share := 1.0 - d / REACH
						share *= share
						for j in per:
							var w := weights[i * per + j]
							if w > 0.0:
								by_bone[bones[i * per + j]] = by_bone.get(bones[i * per + j], 0.0) + w * share
		var ranked := by_bone.keys()
		ranked.sort_custom(func(a: int, b: int) -> bool: return by_bone[a] > by_bone[b])
		var bi := PackedInt32Array([0, 0, 0, 0])
		var bw := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var total := 0.0
		for k in mini(4, ranked.size()):
			bi[k] = ranked[k]
			bw[k] = by_bone[ranked[k]]
			total += bw[k]
		for k in 4:
			bw[k] /= maxf(total, 1e-6)
		return [bi, bw]
