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
## say what it does. Every piece is merged into a mesh per material
## (`GearShapes.merge`), listing its parts in the "parts" meta.
##
## Built in the body's own metres (the measured rig, before `Look` sizes
## it): `ActorSkin` scales a piece by the body's size as it hangs it. The
## torso is built round the "Chest" bone, the belt round the "Hips" bone;
## a limb piece stands up its limb (Y from the far joint toward this one,
## front -Z, +X out on the right) from the joint it hangs on.

const G := preload("res://core/visual/gear_shapes.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")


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

	func _init(style: Dictionary) -> void:
		var rough: float = style.get("rough", 0.62)
		plate = G.mat(style["plate"], rough, style.get("metal_finish", 0.15), "plate")
		plate2 = G.mat(style["plate2"], minf(1.0, rough + 0.08), 0.2, "plate")
		fabric = G.mat(style["fabric"], 0.97, 0.0, "fabric")
		strap = G.mat(style["strap"], 0.95, 0.0, "webbing")
		metal = G.mat(style["metal"], 0.32, 0.85)
		rubber = G.mat(Color(0.05, 0.05, 0.055), 0.92, 0.0, "rubber")
		glow = G.glow(style["accent"], style.get("glow", 2.6))
		dim = G.glow(style["accent"], style.get("glow", 2.6) * 0.35)
		details = style.get("details", [])
		cut = style.get("cut", {})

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
	## How the plates come in at the top (`at`): anything laid `hug_from`
	## or further off the skin is brought `hug_by` closer as it rises from
	## `hug_f.x` to `hug_f.y`, so a plate's top edge sits down on the
	## collarbone instead of standing off it (Caleb: the top read as
	## floating off the neck). What lies under the plates is left as it is.
	var hug_from := 9.0
	var hug_by := 0.0
	var hug_f := Vector2(0.7, 0.9)
	## Straps laid over the shoulders read the skin unbridged (`cast`).
	var raw := false

	func _init(b: String, bone: String, side := -1.0) -> void:
		build = b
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
		var r := BodyFit.reach(build, y(f), a)
		for k in 4:
			if drape != 0.0:
				r = maxf(r, BodyFit.reach(build, y(f + drape * (k + 1) / 4.0), a))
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
		while d < 0.4 and BodyFit.inside(build, from + dir * d, gap, raw):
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
		var e: Vector4 = ARMHOLE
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
			var top := f1 - scoop * w * w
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

	func _init(b: String, limb: String, out: float) -> void:
		build = b
		name = limb
		side = out
		length = BodyFit.limb_length(b, limb)
		var next: String = {"UpperArm": "LowerArm", "LowerArm": "Wrist", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}[limb]
		parent = {"LowerArm": "UpperArm", "LowerLeg": "UpperLeg"}.get(limb, "")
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
			return BodyFit.inside(build, p, gap)
		for pose: Transform3D in BodyFit.arm_poses(build, side):
			if BodyFit.inside(build, pose * p, gap):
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
		return BodyFit.limb_point(build, name, t * length, a, side, gap)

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
					r = maxf(r, maxf(BodyFit.limb_reach(build, name, 0.0, a + da, side),
							BodyFit.limb_reach(build, parent, pt, a + da, side)))
				r += g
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
static func plate(root: Node3D, part: String, point: Callable, thick: float, material: Material, cols := 16, rows := 7) -> void:
	# Marked as a plate laid over the body, so `tools/armor_fit` checks it
	# against the other plates of its piece.
	G.add(root, part, G.sheet(point, thick, cols, rows, minf(0.02, thick * 1.4 + 0.006)), material).set_meta("sheet", true)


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


## ---------------------------------------------------------------- torso

## The torso round the chest bone. Named plates: "Chest" and "Back" always,
## "Carrier" under them, "Strap" over the shoulders, "Side" for a
## cummerbund (not light), "Collar" (the gorget) and "Belly" lames on heavy.
## How far down the trunk the front pieces hang straight from the fullest
## point above them (a share of it) before following the body in again:
## enough to fall from the chest, not so much a plate drops from the bust
## like a slab.
const DRAPE := 0.15
## The armhole each torso is cut round (`Trunk.armhole`): its middle's
## angle from the front (x), how wide it is round the trunk (y), and the
## height of its middle (z) and how far it reaches up and down (w), as
## shares of the trunk. Its top is past the shoulders, so the cut opens
## out at the plate's top corners like a real carrier's.
const ARMHOLE := Vector4(1.55, 0.85, 0.8, 0.32)


static func torso(weight: String, style: Dictionary, build := "m", mags := true) -> Node3D:
	var root := _root("FrameModel")
	var m := Kit.new(style)
	var b := Trunk.new(build, "Chest")
	b.armhole = 1.0
	b.hug_from = 0.03
	b.hug_by = 0.012
	match m.cut.get("set", ""):
		"ronin":
			return _ronin_torso(root, m, b)
		"apex":
			return _apex_torso(root, m, b)
	var heavy := weight == "heavy"
	var light := weight == "light"
	# Scrap is strapped on crooked.
	var skew := 0.08 if "patches" in m.details else 0.0
	# The carrier (fabric) under the plates, front and back.
	var cw := 1.1 if light else 1.25
	var cg := 0.009
	# Its top kept under the plates' (and the straps start there): over the
	# collarbone it stood off the body as a shelf (Caleb).
	plate(root, "Carrier", b.wrap(0.36 if light else 0.3, 0.82, -cw, cw, cg, 0.07, 0.0, 0.0, DRAPE), 0.01, m.fabric)
	var bw := cw * 0.78
	plate(root, "Carrier", b.wrap(0.34 if light else 0.3, 0.84, PI - bw, PI + bw, cg, 0.03, 0.0, 0.18, 0.08), 0.01, m.fabric)
	# The hard plates: sculpted over the chest, thicker and further out the
	# heavier the frame.
	# Out past the carrier (and the straps' ends) under it.
	# (A cuirass a little further: its high neckline goes over the straps.)
	var pg := 0.036 if heavy else 0.034
	var pt: float = {"light": 0.012, "medium": 0.016, "heavy": 0.018}[weight]
	var pw: float = m.cut.get("chest_w", {"light": 0.85, "medium": 0.98, "heavy": 1.12}[weight])
	var chest_low := 0.42 if heavy else 0.5
	# Heavy is a cuirass with a keel down its middle, narrowing to the
	# shoulders so it never reads as a box.
	plate(root, "Chest", b.wrap(chest_low, 0.88, -pw + skew, pw + skew, pg, 0.1 if heavy else 0.07, 0.014 if heavy else 0.008, 0.2 if heavy else 0.12,
			DRAPE), pt, m.plate, 20, 9)
	# The back plate stays between the shoulder blades and narrows to the
	# top, so from behind it never reads wider than the back.
	var back_w: float = {"light": 0.68, "medium": 0.76, "heavy": 0.88}[weight]
	plate(root, "Back", b.wrap(0.44 if heavy else 0.48, 0.9, PI - back_w, PI + back_w, pg, 0.03, 0.004, 0.2, 0.2), pt, m.plate, 20, 9)
	_plate_lines(root, m, b, chest_low, pw, pg + pt, heavy, back_w)
	if heavy:
		# The cuirass closes down the sides, layered abdominal lames under it,
		# each edged in steel.
		for side: float in [-1.0, 1.0]:
			plate(root, "SidePlate", b.wrap(0.42, 0.55, side * 1.5 - 0.26, side * 1.5 + 0.26, 0.048, 0.0, 0.0, 0.0, DRAPE), pt * 0.7, m.plate2, 8, 6)
		# Edge to edge down from the chest plate, over the carrier; the
		# lowest stops above the belt.
		# Under a chest rig (no `mags`) only the top lame, so the rig's
		# placard sits on the carrier where the others were, never over them.
		for k in 3 if mags else 1:
			var top := chest_low - k * 0.075
			var w := 1.05 - k * 0.08
			plate(root, "Belly" if k == 0 else "Belly%d" % k, b.wrap(top - 0.073, top - 0.002, -w, w, 0.027 + k * 0.004, 0.0, 0.004, 0.0, DRAPE),
					pt * 0.8,
					m.plate2 if k % 2 else m.plate, 16, 4)
			plate(root, "LameEdge", b.wrap(top - 0.078, top - 0.063, -w + 0.04, w - 0.04, 0.027 + pt * 0.8 + k * 0.004, 0.0, 0.0, 0.0, DRAPE), 0.004,
					m.metal, 16, 1)
		# A keel down the middle of the cuirass, and a pressed V from each
		# shoulder to it, so the chest reads sculpted, not boxed.
		plate(root, "Keel", b.wrap(0.5, 0.82, -0.07, 0.07, pg + pt - 0.002, 0.0, 0.006), 0.008, m.plate2, 3, 6)
		for side: float in [-1.0, 1.0]:
			var points := []
			for k in 5:
				var s := float(k) / 4.0
				var vf := lerpf(0.84, 0.6, s)
				# Starting in from the armhole's edge, on the plate.
				points.append(b.at(vf, side * lerpf(minf(0.95, b.armhole_edges(vf).x - 0.1), 0.08, s), pg + pt - 0.001))
			_strap(root, m, points, 0.01, 0.004, m.plate2, "VLine")
		# The gorget round the neck, edged in steel.
		# Over the shoulder straps.
		# Laid on the neck and shoulders as they are (`Trunk.raw`), so it
		# sits down on the collarbone rather than flaring off it.
		b.raw = true
		plate(root, "Collar", b.collar(0.25, 0.7, 1.9, 0.044), 0.014, m.plate2, 20, 5)
		plate(root, "CollarEdge", b.collar(0.67, 0.71, 1.85, 0.059), 0.005, m.metal, 20, 1)
		b.raw = false
	_shoulder_straps(root, m, b, heavy, cg, true)
	# The cummerbund round the sides with webbing rows; elastic on light.
	for side: float in [-1.0, 1.0]:
		var a0 := side * (cw - 0.15)
		var a1 := side * (PI - cw + 0.15)
		if light:
			for k in 2:
				var f := 0.42 + k * 0.08
				# Hung as the carrier is, so it rides over it where it drapes.
				plate(root, "Elastic", b.wrap(f, f + 0.035, minf(a0, a1), maxf(a0, a1), 0.025, 0.0, 0.0, 0.0, DRAPE), 0.006, m.strap, 10, 1)
			continue
		# Over the carrier's edges.
		plate(root, "Side", b.wrap(0.28, 0.5, minf(a0, a1), maxf(a0, a1), 0.023, 0.0, 0.0, 0.0, DRAPE), 0.009, m.fabric, 10, 4)
		for k in 3:
			var f := 0.32 + k * 0.07
			plate(root, "Webbing", b.wrap(f, f + 0.018, minf(a0, a1) + 0.06, maxf(a0, a1) - 0.06, 0.034, 0.0, 0.0, 0.0, DRAPE), 0.004, m.strap, 10, 1)
	# Magazine pouches across the front below the plate, each with its cell's
	# lit gauge.
	var mag_count := (2 if light else 3) if mags else 0
	var pf := 0.36 if heavy else 0.42
	for i in mag_count:
		var a := (i - (mag_count - 1) * 0.5) * 0.36
		var at := b.at(pf, a, pg + pt + (0.004 if not heavy else 0.008))
		pouch(root, m, Vector3(0.058, 0.09, 0.036), at, b.out(a), m.plate2 if heavy else m.fabric)
		on(root, "Gauge", Vector3(0.022, 0.005, 0.004), m.dim, at + b.out(a) * 0.036 + Vector3(0, -0.012, 0), b.out(a), 0.001)
	if not heavy:
		# A thin status strip high on the plate.
		on(root, "Status", Vector3(0.045, 0.006, 0.004), m.glow, b.at(0.8, -0.32, pg + pt), b.out(-0.32), 0.001)
	# A drag handle at the top of the back plate.
	on(root, "Handle", Vector3(0.08, 0.02, 0.014), m.strap, b.at(0.9, PI, pg + pt), b.out(PI) + Vector3(0, 0.3, 0), 0.005)
	_torso_details(root, m, b, pg + pt, light, heavy)
	return G.merge(root)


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


## Depth on the chest and back plates, so they read as moulded armor: a
## raised rim round the top, a pressed line under the pecs and down the
## middle, and an ID placard on the chest.
static func _plate_lines(root: Node3D, m: Kit, b: Trunk, low: float, front_w: float, out: float, heavy: bool,
		back_w := 0.8) -> void:
	for back: float in [0.0, PI]:
		var pw := front_w if back == 0.0 else back_w * 0.85
		var top := 0.88 if back == 0.0 else 0.9
		var scoop := 0.07 if back == 0.0 else 0.03
		plate(root, "PlateRim", b.wrap(top - 0.03, top, back - pw + 0.04, back + pw - 0.04, out - 0.004, scoop), 0.007, m.plate2, 18, 1)
		# Under the pecs (front) or the shoulder blades (back).
		var f := lerpf(low, top, 0.42)
		plate(root, "PanelLine", b.wrap(f, f + 0.012, back - pw * 0.8, back + pw * 0.8, out - 0.002, -0.05), 0.004, m.plate2, 16, 1)
		# Down the middle.
		plate(root, "PanelLine", b.wrap(low + 0.04, top - 0.12, back - 0.02, back + 0.02, out - 0.002), 0.004, m.plate2, 1, 6)
	if heavy or front_w > 0.9:
		var at := b.at(0.78, 0.0, out)
		on(root, "Placard", Vector3(0.09, 0.034, 0.008), m.plate2, at, Vector3.FORWARD)
		on(root, "PlacardTag", Vector3(0.024, 0.01, 0.004), m.dim, at + Vector3(-0.026, 0, -0.008), Vector3.FORWARD, 0.001)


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
		on(root, "Radio", Vector3(0.05, 0.11, 0.04), m.fabric, b.at(0.45, a, 0.034), b.out(a), 0.008)
		on(root, "RadioHead", Vector3(0.035, 0.03, 0.045), m.plate2, b.at(0.45 + up, a, 0.038), b.out(a), 0.005)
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
		plate(root, "Hydration", b.wrap(0.48, 0.82, PI - 0.5, PI + 0.5, out + 0.008, 0.0, 0.0, 0.0, 0.2), 0.022, m.fabric, 10, 6)
		for k in 4:
			var f := 0.52 + k * 0.08
			plate(root, "Webbing", b.wrap(f, f + 0.014, PI - 0.51, PI + 0.51, out + 0.032, 0.0, 0.0, 0.0, 0.2), 0.004, m.strap, 10, 1)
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
		# A padded collar and quilted rings at the waist.
		plate(root, "Quilt", b.collar(0.55, 0.85, PI, 0.05), 0.016, m.fabric, 24, 4)
		# Between the belt and the carrier.
		plate(root, "Quilt", b.wrap(0.205, 0.28, -PI, PI, 0.008, 0.0, 0.006), 0.012, m.fabric, 24, 2)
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
		plate(root, "BeltPad", b.wrap(f0, f1, half - PI * 0.5, half + PI * 0.5, 0.006), 0.014, m.fabric, 16, 3)
		plate(root, "Belt", b.wrap(f0 + 0.025, f1 - 0.025, half - PI * 0.5, half + PI * 0.5, 0.028), 0.01, m.strap, 16, 2)
	var mid := (f0 + f1) * 0.5
	on(root, "BeltBuckle", Vector3(0.075, 0.05, 0.014), m.metal, b.at(mid, 0.0, 0.03), Vector3.FORWARD, 0.004)
	on(root, "BeltBuckle", Vector3(0.03, 0.022, 0.006), m.strap, b.at(mid, 0.0, 0.04), Vector3.FORWARD, 0.002)
	# Loops of webbing round the belt, and a ring each side to hang kit from.
	for a: float in [-2.6, -2.0, -0.9, 0.9, 2.0, 2.6]:
		on(root, "BeltLoop", Vector3(0.018, 0.072, 0.008), m.strap, b.at(mid, a, 0.034), b.out(a), 0.002)
	for a: float in [-1.15, 1.15]:
		on(root, "BeltRing", Vector3(0.022, 0.026, 0.006), m.metal, b.at(f0 - 0.005, a, 0.03), b.out(a), 0.004)
	var pouches := [[-1.4, Vector3(0.06, 0.08, 0.045)], [1.4, Vector3(0.06, 0.08, 0.045)], [2.35, Vector3(0.085, 0.07, 0.045)],
			[-2.35, Vector3(0.07, 0.07, 0.045)]]
	if weight == "light":
		pouches = [[-1.45, Vector3(0.055, 0.07, 0.038)], [2.35, Vector3(0.075, 0.065, 0.04)]]
	for p: Array in pouches:
		var a: float = p[0]
		pouch(root, m, p[1], b.at(mid - 0.03, a, 0.03), b.out(a))
	# Nothing over the backside (Caleb's call: no plates there): the suit's
	# own seat spans the cleft (`SuitShape`), and a dark cloth panel hung
	# below the belt read as a flap tucked into it.
	if weight == "heavy":
		# Faulds: plates hung from the belt over the front of the hips.
		for side: float in [-1.0, 1.0]:
			plate(root, "Fauld", b.wrap(0.03, f0 + 0.01, minf(side * 0.18, side * 1.15), maxf(side * 0.18, side * 1.15), 0.045, 0.0, 0.006,
					-0.15), 0.016, m.plate, 10, 4)
	return G.merge(root)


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
		return G.merge(root)
	var big := kind == "big"
	var soft := kind == "soft"
	var lames: int = {"light": 1, "medium": 2, "heavy": 3}[weight] + (1 if big else 0)
	var gap: float = {"light": 0.006, "medium": 0.009, "heavy": 0.01}[weight]
	var thick: float = {"light": 0.009, "medium": 0.012, "heavy": 0.014}[weight]
	var spread: float = {"light": 1.3, "medium": 1.5, "heavy": 1.5}[weight] + (0.15 if big else 0.0)
	var shell := m.fabric if soft else m.plate
	var shell2 := m.fabric if soft else m.plate2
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
	var stand := arm_shortfall(build) + float({"light": 0.008, "medium": 0.013, "heavy": 0.01}[weight]) + (0.004 if big else 0.0)
	gap += stand
	# The cap: over the top of the shoulder, from in past the joint out
	# over the deltoid, swelling at its crown.
	var cap_end: float = {"light": 0.24, "medium": 0.29, "heavy": 0.34}[weight] + (0.05 if big else 0.0)
	# Clear of the straps and the gorget on the trunk, and ending short of
	# the strap's run over the shoulder (`torso`) so it rides on it.
	var joint := absf(BodyFit.bone(build, "UpperArm").x)
	# A pad stood off a slim arm is broader at its inner end too, so it
	# starts that much further out, clear of a heavy frame's collar.
	var t0 := -minf(0.16, (joint * 0.4 - 0.0275 - 0.015 - stand) / arm.length)
	plate(root, "Pad", arm.wrap(t0, cap_end, lateral, spread, gap, 0.004 + thick * 0.4 + (0.006 if soft else 0.0), 0.0, 0.034, 0.6), thick,
			shell, 14, 9)
	plate(root, "PadEdge", arm.wrap(cap_end - 0.025, cap_end, lateral, spread - 0.05, gap + thick + 0.002), 0.005,
			m.strap if soft else (m.plate2 if weight == "light" else m.metal), 14, 1)
	for i in lames:
		var top := cap_end - 0.06 + i * 0.1
		var g := gap + 0.004 + i * 0.002
		plate(root, "Pad%d" % (i + 1), arm.wrap(top, top + 0.12, lateral, spread - 0.25 - i * 0.12, g, 0.006), thick,
				shell2 if i % 2 == 0 else shell, 12, 4)
		plate(root, "LameEdge", arm.wrap(top + 0.11, top + 0.12, lateral, spread - 0.3 - i * 0.12, g + thick),
				0.004, m.strap if soft else (m.metal if weight == "heavy" else m.rubber), 12, 1)
	if big:
		# Bolted together from scrap: a rivet row along the cap's crown.
		for k in 5:
			var a := lateral + (k - 2) * 0.32
			on(root, "Rivet", Vector3.ONE * 0.011, m.metal, arm.at(0.06, a, gap + thick + 0.002), arm.at(0.06, a) - arm.at(0.06, a + PI), 0.003)
	if m.cut_of("ridge", out, false):
		# A raised ridge along the crown, standing up like a fin: the
		# heavy frame's shoulders read from across a field.
		plate(root, "Ridge", arm.wrap(t0 * 0.6, cap_end - 0.04, lateral, 0.1, gap + thick, 0.0, 0.0), 0.016, m.plate2, 2, 8)
	if "admin" in m.details or "stripe" in m.details:
		# A unit patch on the cap.
		on(root, "Patch", Vector3(0.036, 0.026, 0.004), m.glow, arm.at(0.12, lateral, gap + thick + 0.012), arm.at(0.12, lateral) - arm.at(0.12, lateral + PI))
	if weight == "heavy":
		# All the way round the upper arm, from under the lames to the
		# elbow, its top flared out to meet them: the arm reads armored
		# down its length, not a cap over a bare limb (Caleb).
		plate(root, "Rerebrace", arm.wrap(0.55, 0.97, lateral, 1.4, 0.012, 0.0, gap - 0.014), thick * 0.8, m.plate, 14, 5)
	elif weight != "light" and not soft:
		plate(root, "Rerebrace", arm.wrap(0.5, 0.82, lateral, 1.3, gap * 0.6), thick * 0.8, m.plate, 10, 4)
	_puffs(root, m, arm, lateral)
	return G.merge(root)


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
	var thick := 0.008 if weight == "light" else 0.012
	var lateral := PI * 0.5 * out
	# The elbow: round the point of it, at the back in the rest pose.
	plate(root, "Elbow", arm.wrap(-0.12, 0.12, PI, 1.2, 0.01, 0.014), thick, m.plate if weight == "heavy" else m.rubber, 10, 5)
	var half: float = {"light": 1.3, "medium": 1.6, "heavy": 2.5}[weight]
	# A heavy vambrace starts at the elbow cop, so the forearm is armored
	# its whole length.
	var top := 0.13 if weight == "heavy" else 0.3
	plate(root, "Bracer", arm.wrap(top, 0.9, lateral, half, 0.013, 0.004, -0.005), thick, m.plate, 14, 6)
	if weight != "light":
		plate(root, "BracerEdge", arm.wrap(top, top + 0.03, lateral, half - 0.05, 0.01 + thick), 0.004, m.metal, 14, 1)
	if out < 0.0:
		var at := arm.at(0.62, lateral, 0.012 + thick)
		on(root, "Display", Vector3(0.04, 0.028, 0.004), m.dim, at, arm.at(0.62, lateral) - arm.at(0.62, lateral + PI), 0.001)
	return G.merge(root)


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
		plate(root, "Tasset", leg.wrap(0.13, 0.48, centre, 0.85, 0.012, 0.01), 0.014, m.fabric, 14, 5)
		plate(root, "LameEdge", leg.wrap(0.46, 0.48, centre, 0.8, 0.026), 0.004, m.strap, 14, 1)
	match "" if kind != "plate" else weight:
		"":
			if kind == "none" and out < 0.0:
				# No plate: a strap round the thigh, so the leg still reads kitted.
				plate(root, "LegStrap", leg.wrap(0.3, 0.335, PI * 0.5 * out, 2.3, 0.008), 0.006, m.strap, 20, 1)
		"heavy":
			# A full cuisse: three lames down the front and outside, and a
			# plate over the back of the thigh.
			for k in 3:
				var top := 0.13 + k * 0.24
				plate(root, "Tasset" if k == 0 else "Tasset%d" % k, leg.wrap(top, top + (0.24 if k < 2 else 0.26), centre, 1.3 - k * 0.08, 0.018 + (2 - k) * 0.004, 0.006),
						0.016, m.plate if k % 2 == 0 else m.plate2, 14, 5)
				var end := top + (0.24 if k < 2 else 0.26)
				plate(root, "LameEdge", leg.wrap(end - 0.02, end, centre, 1.25 - k * 0.08, 0.034 + (2 - k) * 0.004), 0.004, m.metal, 14, 1)
			# Its inner edge kept back from the other leg's (a slim build's
			# thighs stand close), its outer edge round to the tassets.
			plate(root, "ThighBack", leg.wrap(0.3, 0.74, PI - 0.11 * out, 0.94, 0.014, 0.006), 0.014, m.plate2, 12, 5)
		"medium":
			# Two plates down the front and outside, the lower one over the
			# knee's top.
			# Narrower than the leg is round, so the pads, not the thighs,
			# carry the frame's width.
			plate(root, "Tasset", leg.wrap(0.13, 0.5, centre, 0.95, 0.016, 0.006), 0.013, m.plate, 14, 5)
			plate(root, "Tasset1", leg.wrap(0.51, 0.8, centre * 0.6, 0.88, 0.013, 0.005), 0.012, m.plate2, 12, 4)
		_:
			plate(root, "Tasset", leg.wrap(0.13, 0.55, centre, 0.72, 0.012, 0.005), 0.009, m.plate, 12, 5)
	if out > 0.0:
		for k in 2:
			var t := 0.32 + k * 0.2
			plate(root, "LegStrap", leg.wrap(t, t + 0.035, PI, PI - 0.001, 0.008), 0.006, m.strap, 24, 1)
		var at := leg.at(0.38, PI * 0.5, 0.01)
		pouch(root, m, Vector3(0.075, 0.13, 0.032), at, Vector3(1, 0, 0))
		if "spine" in m.details:
			on(root, "LegLight", Vector3(0.006, 0.05, 0.004), m.glow, at + Vector3(0.034, -0.01, -0.02), Vector3(1, 0, 0), 0.001)
	_puffs(root, m, leg, centre)
	return G.merge(root)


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
	var knee_gap: float = {"light": 0.016, "medium": 0.016, "heavy": 0.02}[weight]
	plate(root, "Knee", leg.wrap(-0.1, 0.1, 0.0, 1.25, knee_gap, 0.02), 0.016, m.rubber if weight == "light" else m.plate, 12, 6)
	plate(root, "KneeCap", leg.wrap(-0.06, 0.06, 0.0, 0.6, knee_gap + 0.046, 0.01), 0.008, m.plate if weight == "light" else m.plate2, 8, 4)
	for k in 2:
		var t := 0.05 + k * 0.13
		plate(root, "KneeStrap", leg.wrap(t, t + 0.03, PI, PI - 0.001, 0.003), 0.006, m.strap, 20, 1)
	match weight:
		"heavy":
			# A full greave: the front shell, a calf plate behind and wings
			# off the sides of the knee.
			# Where the ankles stand close (a slim build), the greave and calf
			# plate leave the inside of the leg open, so a boot thruster's
			# cuff still fits round the ankle without reaching the other.
			var trim := 0.27 if absf(BodyFit.bone(build, "Foot").x) < TIGHT_ANKLES else 0.0
			plate(root, "Greave", leg.wrap(0.14, 0.9, trim * out, 1.9 - trim, 0.014, 0.006), 0.016, m.plate, 16, 8)
			plate(root, "GreaveRidge", leg.wrap(0.16, 0.86, 0.0, 0.12, 0.032), 0.006, m.metal, 2, 8)
			plate(root, "Calf", leg.wrap(0.18, 0.8, PI - trim * out, 1.15 - trim, 0.012, 0.008), 0.014, m.plate2, 12, 7)
			# On the outside only: inside, the knees meet.
			for side: float in [out]:
				plate(root, "KneeWing", leg.wrap(-0.08, 0.12, side * 1.35, 0.4, knee_gap + 0.03, 0.01), 0.012, m.plate2, 6, 4)
		"medium":
			plate(root, "Greave", leg.wrap(0.15, 0.86, 0.0, 1.4, 0.013, 0.005), 0.012, m.plate2, 14, 7)
			plate(root, "Calf", leg.wrap(0.24, 0.66, PI, 0.9, 0.01, 0.006), 0.01, m.plate, 10, 5)
		_:
			plate(root, "Greave", leg.wrap(0.18, 0.8, 0.0, 1.0, 0.011, 0.004), 0.008, m.plate, 12, 6)
	return G.merge(root)


## ---------------------------------------------------------------- sets
## Frames of their own vibe, not the tactical kit recoloured (`FRAME_STYLES`
## "cut" "set"): every piece is still laid over the measured body, cut
## round the armholes and left clear of the arms, as the tactical frames are.
##
## Ronin: lacquered lamellar, row on row of plates laced together with lit
## cord, a standing collar, a crest on the chest, sode (broad laced plates)
## hung down the outside of each upper arm so the arm moves free under them,
## splinted bracers and greaves and a laced skirt down each thigh, over an
## indigo robe with an obi sash.
##
## Apex: a seamless ceramic hardsuit: one moulded chest shell and back
## shell over a graphite undersuit, two hard abdominal segments, smooth
## shoulder shells, thigh and shin shells, lit seams where a racer's
## livery would be, a high smooth neck ring and no straps or pouches.

static func _ronin_torso(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	var cg := 0.009
	# The robe under the lames, front and back.
	plate(root, "Carrier", b.wrap(0.3, 0.86, -1.25, 1.25, cg, 0.07, 0.0, 0.0, DRAPE), 0.01, m.fabric)
	plate(root, "Carrier", b.wrap(0.3, 0.88, PI - 0.98, PI + 0.98, cg, 0.03, 0.0, 0.18, 0.08), 0.01, m.fabric)
	_shoulder_straps(root, m, b, false, cg)
	# The lamellar: rows laid edge to edge from the waist to the collar
	# bone, each row standing a little further out than the one under it
	# so they read as lapped, a lit cord along the foot of each.
	var lo := 0.4
	var hi := 0.88
	var rows := 6
	var step := (hi - lo) / rows
	for k in rows:
		var f0 := lo + k * step
		var g := 0.03 + 0.003 * k
		for back: float in [0.0, PI]:
			var w := 1.02 if back == 0.0 else 0.8
			var drape := DRAPE if back == 0.0 else 0.2
			var top_row := k == rows - 1
			var name := ("Chest" if back == 0.0 else "Back") + ("" if k == rows - 1 else str(k + 1))
			# The top row (the breast plate) in black lacquer.
			plate(root, name, b.wrap(f0 + 0.002, f0 + step - 0.002, back - w, back + w, g, 0.05 if top_row and back == 0.0 else 0.0,
					0.004, 0.0, drape), 0.012, m.plate2 if top_row else m.plate, 18, 3)
			plate(root, "Lace", b.wrap(f0 + 0.004, f0 + 0.011, back - w + 0.04, back + w - 0.04, g + 0.012, 0.0, 0.0, 0.0, drape), 0.003,
					m.dim, 18, 1)
	# Laced side panels under the arms, kept below the armholes.
	for side: float in [-1.0, 1.0]:
		var a0 := side * 1.1
		var a1 := side * (PI - 0.85)
		for k in 2:
			var f0 := 0.3 + k * 0.095
			plate(root, "Side", b.wrap(f0 + 0.002, f0 + 0.093, minf(a0, a1), maxf(a0, a1), 0.026 + k * 0.003, 0.0, 0.0, 0.0, DRAPE), 0.01,
					m.plate, 10, 3)
			plate(root, "Lace", b.wrap(f0 + 0.004, f0 + 0.011, minf(a0, a1) + 0.04, maxf(a0, a1) - 0.04, 0.038 + k * 0.003, 0.0, 0.0, 0.0, DRAPE),
					0.003, m.dim, 10, 1)
	# A standing collar, edged in lit cord.
	plate(root, "Collar", b.collar(0.3, 0.62, 1.35, 0.045), 0.012, m.plate2, 18, 4)
	plate(root, "CollarEdge", b.collar(0.6, 0.63, 1.3, 0.058), 0.004, m.dim, 18, 1)
	# A lit crest on the breast plate, turned as a diamond, and a smaller one
	# between the shoulder blades.
	var out := 0.03 + 0.003 * (rows - 1) + 0.012
	on(root, "Mon", Vector3(0.036, 0.036, 0.005), m.metal, b.at(0.83, 0.0, out), Vector3.FORWARD, 0.003, PI * 0.25)
	on(root, "MonGlow", Vector3(0.018, 0.018, 0.004), m.glow, b.at(0.83, 0.0, out + 0.005), Vector3.FORWARD, 0.001, PI * 0.25)
	on(root, "Mon", Vector3(0.03, 0.03, 0.005), m.metal, b.at(0.8, PI, out), b.out(PI), 0.003, PI * 0.25)
	return G.merge(root)


static func _apex_torso(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	var cg := 0.009
	# The graphite undersuit's own hard layer.
	plate(root, "Carrier", b.wrap(0.28, 0.86, -1.25, 1.25, cg, 0.07, 0.0, 0.0, DRAPE), 0.01, m.fabric)
	plate(root, "Carrier", b.wrap(0.28, 0.88, PI - 0.98, PI + 0.98, cg, 0.03, 0.0, 0.18, 0.08), 0.01, m.fabric)
	# One moulded chest shell, swelling over the pecs, and a back shell.
	plate(root, "Chest", b.wrap(0.47, 0.9, -1.08, 1.08, 0.03, 0.09, 0.014, 0.12, DRAPE), 0.016, m.plate, 22, 10)
	plate(root, "Back", b.wrap(0.45, 0.91, PI - 0.86, PI + 0.86, 0.03, 0.04, 0.008, 0.18, 0.2), 0.016, m.plate, 22, 10)
	# Two hard abdominal segments, graphite gaps between.
	for k in 2:
		var top := 0.455 - k * 0.085
		var w := 0.78 - k * 0.06
		plate(root, "Belly" if k == 0 else "Belly1", b.wrap(top - 0.08, top - 0.004, -w, w, 0.026, 0.0, 0.006, 0.0, DRAPE), 0.013,
				m.plate, 16, 4)
	# Graphite side panels.
	for side: float in [-1.0, 1.0]:
		var a0 := side * 1.05
		var a1 := side * (PI - 0.8)
		plate(root, "Side", b.wrap(0.28, 0.5, minf(a0, a1), maxf(a0, a1), 0.022, 0.0, 0.0, 0.0, DRAPE), 0.01, m.plate2, 10, 4)
	# Lit seams: a V from each shoulder to the sternum, a line under the
	# chest shell and one down the spine.
	var top := 0.03 + 0.016
	for side: float in [-1.0, 1.0]:
		var points := []
		for k in 5:
			var s := float(k) / 4.0
			var vf := lerpf(0.84, 0.58, s)
			points.append(b.at(vf, side * lerpf(minf(0.9, b.armhole_edges(vf).x - 0.12), 0.05, s), top - 0.001))
		_strap(root, m, points, 0.006, 0.003, m.glow, "Seam")
	plate(root, "Seam", b.wrap(0.49, 0.497, -0.8, 0.8, top - 0.001, 0.0, 0.0, 0.0, DRAPE), 0.003, m.glow, 16, 1)
	# A racer's livery: a broad stripe in the second colour swept across
	# the chest shell from the left shoulder, and a number block under it.
	# Laid on the shell's own face (the same wrap, out past it), running
	# from high on the left down across to the right.
	var face := b.wrap(0.47, 0.9, -1.08, 1.08, 0.03 + 0.016 + 0.0015, 0.09, 0.014, 0.12, DRAPE)
	var stripe := func(u: float, v: float) -> Vector3:
		var across := lerpf(0.62, 0.18, v)
		return face.call(clampf(across + (u - 0.5) * 0.24, 0.0, 1.0), lerpf(0.15, 0.97, v))
	plate(root, "Livery", stripe, 0.002, m.metal, 4, 12)
	# A thin pinstripe beside it.
	var pin := func(u: float, v: float) -> Vector3:
		var across := lerpf(0.62, 0.18, v) + 0.17
		return face.call(clampf(across + (u - 0.5) * 0.035, 0.0, 1.0), lerpf(0.15, 0.97, v))
	plate(root, "Livery", pin, 0.002, m.metal, 2, 12)
	on(root, "Number", Vector3(0.05, 0.03, 0.004), m.plate2, b.at(0.62, -0.42, top), b.out(-0.42), 0.002)
	on(root, "SpineLight", Vector3(0.008, 0.2, 0.004), m.glow, b.at(0.68, PI, top), b.out(PI), 0.001)
	on(root, "Port", Vector3(0.07, 0.05, 0.014), m.plate2, b.at(0.82, PI, top), b.out(PI), 0.006)
	# A high smooth neck ring.
	plate(root, "Collar", b.collar(0.35, 0.8, PI, 0.04), 0.012, m.plate2, 24, 4)
	plate(root, "CollarEdge", b.collar(0.78, 0.81, PI, 0.052), 0.004, m.glow, 24, 1)
	return G.merge(root)


## Shoulder straps from under the chest plate, over the top of each
## shoulder between the neck and the joint, to under the back plate, laid
## on the skin all the way across.
static func _shoulder_straps(root: Node3D, m: Kit, b: Trunk, heavy: bool, cg: float, ends_at_plates := false) -> void:
	var joint := absf(BodyFit.bone(b.build, "UpperArm").x)
	var sw := 0.055 if heavy else 0.045
	for side: float in [-1.0, 1.0]:
		var sx := side * joint * 0.6
		var from := Vector3(sx, b.y(0.8), BodyFit.axis_z())
		# A cuirass's straps go under its gorget, which they hold up.
		var cap := BodyFit.bone(b.build, "Shoulder").y + STRAP_OVER_SHOULDER - b.origin.y if not heavy else INF
		# Over the carrier, tucked under the plates at each end; a cuirass's
		# wider strap rises a little over the shoulder, clear of the carrier.
		var strap := func(u: float, v: float) -> Vector3:
			var phi := lerpf(0.12, PI - 0.12, v)
			var p := b.cast(from + Vector3((u - 0.5) * sw, 0.0, 0.0), Vector3(0.0, sin(phi), -cos(phi)), cg + 0.015 + (0.002 * minf(1.0, v * 2.0) if heavy else 0.0))
			p = b.over(p, 0.3, 0.88, cg + 0.015, DRAPE, 0.08)
			# Kept down on the top of the shoulder: the trunk is measured at
			# its widest over every stance, shoulders shrugged by raised arms
			# included, and a strap laid on that stood up off a resting
			# shoulder beside the neck like a board (Caleb: floating).
			p.y = minf(p.y, cap)
			if not ends_at_plates:
				return p
			# Starting from the plates' top edges, where they come in to the
			# collarbone (`Trunk.hug_by`), instead of tucked under them.
			var q := p + b.origin
			var f := (q.y - b.low) / (b.high - b.low)
			var top := 0.89 if q.z < BodyFit.axis_z() else 0.91
			if f < top:
				var a := atan2(q.x, -(q.z - BodyFit.axis_z()))
				return b.at(top, a, cg + 0.015)
			return p
		# Laid on the skin as it is over the shoulder, not on the trunk with
		# its hollows bridged.
		b.raw = true
		plate(root, "Strap", strap, 0.008, m.fabric, 2, 14)
		b.raw = false


## How far over the shoulder bone a strap runs at its highest
## (`_shoulder_straps`): on the trapezius of a body at rest.
const STRAP_OVER_SHOULDER := 0.06


## Where a pad's dome starts in past the joint (`pauldron`'s), stood off by
## `stand`.
static func _pad_start(arm: Limb, build: String, stand: float) -> float:
	var joint := absf(BodyFit.bone(build, "UpperArm").x)
	return -minf(0.16, (joint * 0.4 - 0.0275 - 0.015 - stand) / arm.length)


## Sode: a small black cap over the shoulder and broad laced lames hung
## from it down the outside of the upper arm, each standing further out
## than the one above, so the arm moves under them.
static func _ronin_pad(root: Node3D, m: Kit, arm: Limb, lateral: float, build: String) -> Node3D:
	var stand := arm_shortfall(build) + 0.01
	var t0 := _pad_start(arm, build, stand)
	plate(root, "Pad", arm.wrap(t0, 0.12, lateral, 1.2, 0.008 + stand, 0.006, 0.0, 0.034, 0.6), 0.011, m.plate2, 12, 8)
	# Broad and square: the sode reads from across a field.
	for k in 5:
		var top := 0.09 + k * 0.1
		var g_top := 0.03 + stand + k * 0.011
		var g_bot := g_top + 0.012
		plate(root, "Pad%d" % (k + 1), arm.wrap(top, top + 0.096, lateral, 1.45, g_bot, 0.0, g_top - g_bot), 0.01,
				m.plate2 if k == 0 else m.plate, 14, 3)
		plate(root, "Lace", arm.wrap(top + 0.082, top + 0.094, lateral, 1.4, g_bot + 0.012), 0.003, m.dim, 14, 1)
	return G.merge(root)


## A smooth ceramic shell over the shoulder, no lames, a lit seam round
## its foot.
static func _apex_pad(root: Node3D, m: Kit, arm: Limb, lateral: float, build: String) -> Node3D:
	var stand := arm_shortfall(build) + 0.01
	var gap := 0.008 + stand
	var t0 := _pad_start(arm, build, stand)
	plate(root, "Pad", arm.wrap(t0, 0.3, lateral, 1.35, gap, 0.012, 0.0, 0.034, 0.6), 0.013, m.plate, 16, 10)
	plate(root, "PadEdge", arm.wrap(0.27, 0.3, lateral, 1.3, gap + 0.015), 0.004, m.glow, 14, 1)
	plate(root, "Rerebrace", arm.wrap(0.42, 0.78, lateral, 1.15, gap * 0.6), 0.01, m.plate2, 10, 4)
	return G.merge(root)


## The set's sash or hard belt round the hips.
static func _set_belt(root: Node3D, m: Kit, b: Trunk) -> Node3D:
	var ronin: bool = m.cut.get("set", "") == "ronin"
	var f0 := 0.06
	var f1 := 0.2 if ronin else 0.17
	for half: float in [0.0, PI]:
		# An obi sash: a wide cloth band, a lit cord along it; or the
		# hardsuit's graphite belt.
		plate(root, "BeltPad", b.wrap(f0, f1, half - PI * 0.5, half + PI * 0.5, 0.006), 0.016 if ronin else 0.012,
				m.fabric if ronin else m.plate2, 16, 3)
		plate(root, "Belt", b.wrap(f0 + 0.05, f0 + 0.062, half - PI * 0.5, half + PI * 0.5, 0.032), 0.004, m.dim, 16, 1)
	var mid := (f0 + f1) * 0.5
	if ronin:
		# The sash's knot, off to the left.
		on(root, "BeltBuckle", Vector3(0.07, 0.06, 0.03), m.fabric, b.at(mid, -0.45, 0.024), b.out(-0.45), 0.012, 0.4)
		on(root, "BeltBuckle", Vector3(0.03, 0.09, 0.02), m.fabric, b.at(mid - 0.06, -0.5, 0.03), b.out(-0.5), 0.008, -0.3)
	else:
		on(root, "BeltBuckle", Vector3(0.06, 0.04, 0.012), m.plate, b.at(mid, 0.0, 0.02), Vector3.FORWARD, 0.006)
		on(root, "BeltBuckle", Vector3(0.03, 0.006, 0.004), m.glow, b.at(mid, 0.0, 0.032), Vector3.FORWARD, 0.001)
	return G.merge(root)


## Bracers: the Ronin's black kote with lacquered splints, the Apex's
## smooth shell with a lit line; the left one's display either way.
static func _set_forearm(root: Node3D, m: Kit, arm: Limb, out: float) -> Node3D:
	var ronin: bool = m.cut.get("set", "") == "ronin"
	var lateral := PI * 0.5 * out
	plate(root, "Elbow", arm.wrap(-0.12, 0.12, PI, 1.2, 0.01, 0.014), 0.011, m.plate2 if ronin else m.plate, 10, 5)
	plate(root, "Bracer", arm.wrap(0.24, 0.9, lateral, 1.6, 0.013, 0.004, -0.005), 0.01, m.plate2 if ronin else m.plate, 14, 6)
	if ronin:
		for k in 3:
			var a := lateral + (k - 1) * 0.42
			plate(root, "Splint", arm.wrap(0.3, 0.86, a, 0.12, 0.024), 0.006, m.plate, 3, 6)
	else:
		plate(root, "BracerEdge", arm.wrap(0.3, 0.84, lateral, 0.03, 0.024), 0.003, m.glow, 2, 6)
	if out < 0.0:
		var at := arm.at(0.62, lateral + (0.6 if ronin else 0.0), 0.023)
		on(root, "Display", Vector3(0.04, 0.028, 0.004), m.dim, at, arm.at(0.62, lateral) - arm.at(0.62, lateral + PI), 0.001)
	return G.merge(root)


## Haidate: a laced skirt of lames down the front and outside of the thigh,
## each lower one standing further out, so it hangs like a skirt and moves
## with the leg.
static func _ronin_thigh(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	var centre := 0.65 * out
	for k in 4:
		var top := 0.14 + k * 0.12
		var g_top := 0.014 + k * 0.008
		var g_bot := g_top + 0.01
		plate(root, "Tasset" if k == 0 else "Tasset%d" % k, leg.wrap(top, top + 0.115, centre, 1.0 - k * 0.04, g_bot, 0.0, g_top - g_bot), 0.011,
				m.plate if k % 2 == 0 else m.plate, 14, 3)
		plate(root, "Lace", leg.wrap(top + 0.1, top + 0.112, centre, 0.96 - k * 0.04, g_bot + 0.011), 0.003, m.dim, 14, 1)
	return G.merge(root)


## A smooth thigh shell with a lit seam down its outside.
static func _apex_thigh(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	var centre := 0.6 * out
	plate(root, "Tasset", leg.wrap(0.12, 0.62, centre, 0.95, 0.014, 0.008), 0.013, m.plate, 16, 7)
	plate(root, "LameEdge", leg.wrap(0.18, 0.56, PI * 0.5 * out, 0.03, 0.03), 0.003, m.glow, 2, 6)
	return G.merge(root)


## Knee and shin: the Ronin's black suneate with lacquered splints, the
## Apex's smooth greave with a graphite knee and a lit line.
static func _set_shin(root: Node3D, m: Kit, leg: Limb, out: float) -> Node3D:
	var ronin: bool = m.cut.get("set", "") == "ronin"
	plate(root, "Knee", leg.wrap(-0.1, 0.1, 0.0, 1.2, 0.016, 0.02), 0.014, m.plate if ronin else m.plate2, 12, 6)
	for k in 2:
		var t := 0.05 + k * 0.13
		plate(root, "KneeStrap", leg.wrap(t, t + 0.03, PI, PI - 0.001, 0.003), 0.006, m.strap, 20, 1)
	plate(root, "Greave", leg.wrap(0.15, 0.86, 0.0, 1.35, 0.013, 0.005), 0.011, m.plate2 if ronin else m.plate, 14, 7)
	if ronin:
		for k in 3:
			plate(root, "Splint", leg.wrap(0.2, 0.82, (k - 1) * 0.5, 0.13, 0.026), 0.006, m.plate, 3, 7)
	else:
		plate(root, "GreaveRidge", leg.wrap(0.18, 0.8, 0.0, 0.025, 0.026), 0.003, m.glow, 2, 7)
	return G.merge(root)
