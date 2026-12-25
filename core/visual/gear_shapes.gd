extends RefCounted
## The shapes and finishes worn gear is built from (`helmet_model.gd`,
## `armor_model.gd`): chamfered boxes, shells cut from (super)ellipsoids,
## the materials, and a merge that bakes a finished piece into one mesh in
## one worn surface (`surface`), so a dressed body costs a few draw calls.
## View only, like everything `Look` builds. Front is -Z.
##
## A shape is a surface's arrays, plain numbers, and stays that until its
## piece is merged: nothing reaches the renderer before, so a worker can
## build a whole piece (`prepare`) and only its mesh is left to make.
##
## Load with `const GearShapes := preload("res://core/visual/gear_shapes.gd")`.

const LongJobs := preload("res://core/visual/long_jobs.gd")

## Materials shared by every piece built with the same finish, so many
## bodies in the same gear draw from the same few materials.
static var _mats := {}
## Held while the materials' tables are read or added to: pieces are built on
## several threads at once.
static var _mats_lock := Mutex.new()


## A box `size` with its edges cut at `r` (a chamfer, flat shaded).
static func rbox(size: Vector3, r: float) -> Array:
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			var u_axis := (axis + 1) % 3
			var v_axis := (axis + 2) % 3
			var us := [-h[u_axis], -h[u_axis] + r, h[u_axis] - r, h[u_axis]]
			var vs := [-h[v_axis], -h[v_axis] + r, h[v_axis] - r, h[v_axis]]
			var grid := []
			for j in 4:
				var row := []
				for i in 4:
					var p := Vector3.ZERO
					p[axis] = h[axis] * sgn
					p[u_axis] = us[i]
					p[v_axis] = vs[j]
					var inner := Vector3(clampf(p.x, -h.x + r, h.x - r), clampf(p.y, -h.y + r, h.y - r),
							clampf(p.z, -h.z + r, h.z - r))
					var d := p - inner
					# Pulled onto the cut's plane where two or three faces meet.
					var k := 0
					for c in 3:
						if absf(d[c]) > 0.0001:
							k += 1
					if k > 1:
						d /= float(k)
					row.append(inner + d)
				grid.append(row)
			var out := Vector3.ZERO
			out[axis] = sgn
			for j in 3:
				for i in 3:
					var a: Vector3 = grid[j][i]
					var b: Vector3 = grid[j][i + 1]
					var c2: Vector3 = grid[j + 1][i + 1]
					var d2: Vector3 = grid[j + 1][i]
					var tri := [a, b, c2, a, c2, d2]
					if (b - a).cross(c2 - a).dot(out) > 0.0:
						tri = [a, c2, b, a, d2, c2]
					for p: Vector3 in tri:
						st.add_vertex(p)
	st.index()
	st.generate_normals()
	return st.commit_to_arrays()


## A shell cut from the ellipsoid of radii `r`, from polar angle `top(az)`
## to `bot(az)` (0 straight up, PI straight down) across azimuths `from`
## to `to` (0 at -Z, PI/2 at +X), `thick` outward. `push(polar, az)` scales
## the radius there (a brow, a crest, a prow); `power` over 2 squares the
## ellipsoid off (a superellipsoid), and `flat` shades it in facets.
static func cap(r: Vector3, top: Callable, bot: Callable, from: float, to: float, thick: float,
		az_steps := 24, pol_steps := 10, flat := false, push := Callable(), power := 2.0) -> Array:
	var full := absf(to - from - TAU) < 0.001
	var outer := []
	var inner := []
	for i in az_steps + 1:
		var a := lerpf(from, to, float(i) / az_steps)
		var p0: float = top.call(a)
		var p1: float = bot.call(a)
		var col_o := []
		var col_i := []
		for j in pol_steps + 1:
			var p := lerpf(p0, p1, float(j) / pol_steps)
			var dir := Vector3(sin(p) * sin(a), cos(p), -sin(p) * cos(a))
			var k := 1.0 if not push.is_valid() else float(push.call(p, a))
			if power != 2.0:
				k /= pow(pow(absf(dir.x), power) + pow(absf(dir.y), power) + pow(absf(dir.z), power), 1.0 / power)
			var at := dir * r * k
			var n := (dir / (r * r)).normalized()
			col_i.append(at)
			col_o.append(at + n * thick)
		outer.append(col_o)
		inner.append(col_i)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1 if flat else 0)
	var quad := func(q: Array) -> void:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	for i in az_steps:
		for j in pol_steps:
			quad.call([outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1]])
			quad.call([inner[i][j], inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j]])
	for i in az_steps:
		quad.call([inner[i][pol_steps], inner[i + 1][pol_steps], outer[i + 1][pol_steps], outer[i][pol_steps]])
		if float(top.call(0.0)) > 0.001:
			quad.call([outer[i][0], outer[i + 1][0], inner[i + 1][0], inner[i][0]])
	if not full:
		for j in pol_steps:
			quad.call([outer[0][j], outer[0][j + 1], inner[0][j + 1], inner[0][j]])
			quad.call([inner[az_steps][j], inner[az_steps][j + 1], outer[az_steps][j + 1], outer[az_steps][j]])
	if flat:
		st.index()
	st.generate_normals()
	return st.commit_to_arrays()


## A curved band round an upright elliptical cylinder of radii `rx` and
## `rz`, from angle `from` to `to` (0 at -Z) and height `low` to `high`,
## `thick` thick and thinning to a bevel at its edges. `bulge` swells its
## middle, `flare` widens its top (negative narrows it).
static func band(rx: float, rz: float, from: float, to: float, low: float, high: float, thick: float,
		bulge := 0.0, flare := 0.0) -> Array:
	var cols := maxi(4, ceili((to - from) / 0.12))
	var rows := 5
	var bevel := minf(0.022, 0.3 * minf(high - low, (to - from) * rx))
	var outer := []
	var inner := []
	var normals := []
	for j in rows + 1:
		var v := float(j) / rows
		var row_o := []
		var row_i := []
		var row_n := []
		for i in cols + 1:
			var u := float(i) / cols
			var a := lerpf(from, to, u)
			var grow := 1.0 + flare * (v - 0.5) + bulge * sin(PI * v) * sin(PI * u) / maxf(rx, 0.01)
			var at := Vector3(rx * grow * sin(a), lerpf(low, high, v), -rz * grow * cos(a))
			var n := Vector3(sin(a) / rx, 0.0, -cos(a) / rz).normalized()
			var edge := minf(minf(u, 1.0 - u) * (to - from) * rx, minf(v, 1.0 - v) * (high - low))
			var t := thick * lerpf(0.3, 1.0, smoothstep(0.0, bevel, edge))
			row_i.append(at)
			row_o.append(at + n * t)
			row_n.append(n)
		outer.append(row_o)
		inner.append(row_i)
		normals.append(row_n)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(q: Array, n: Array, sgn: float) -> void:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal((n[k] as Vector3) * sgn)
			st.add_vertex(q[k])
	for j in rows:
		for i in cols:
			var n := [normals[j][i], normals[j][i + 1], normals[j + 1][i + 1], normals[j + 1][i]]
			quad.call([outer[j][i], outer[j][i + 1], outer[j + 1][i + 1], outer[j + 1][i]], n, 1.0)
			quad.call([inner[j][i], inner[j][i + 1], inner[j + 1][i + 1], inner[j + 1][i]], n, -1.0)
	for i in cols:
		for j: int in [0, rows]:
			var d: Vector3 = Vector3.DOWN if j == 0 else Vector3.UP
			quad.call([inner[j][i], inner[j][i + 1], outer[j][i + 1], outer[j][i]], [d, d, d, d], 1.0)
	for j in rows:
		for i: int in [0, cols]:
			var side: Vector3 = (inner[j][mini(i + 1, cols)] - inner[j][maxi(i - 1, 0)]).normalized() \
					* (1.0 if i == cols else -1.0)
			quad.call([inner[j][i], inner[j + 1][i], outer[j + 1][i], outer[j][i]], [side, side, side, side], 1.0)
	return st.commit_to_arrays()


## A plate laid over any surface: `point(u, v)` (u and v from 0 to 1) is
## where its inner face lies, with u running round to the right as seen
## from outside and v running up, so the plate stands out toward
## dv x du. `thick` thick, thinning to a bevel `bevel` metres in from its
## edges, `cols` by `rows` faces. Fitted armor is laid this way over the
## body's own shape (`body_fit.gd`). A line of the grid runs along the
## bevel's foot, so its edge is a crisp rounded one that catches the light,
## however few faces the plate has. `tuck` brings the plate in by that much
## at its edges, eased over `TUCK_REACH`, so it closes down onto the body
## instead of ending in mid-air.
static func sheet(point: Callable, thick: float, cols := 16, rows := 8, bevel := 0.018, tuck := 0.0) -> Array:
	# Rough lengths across and up, for the bevel.
	var lu := 0.0
	var lv := 0.0
	for i in cols:
		lu += (point.call((i + 1.0) / cols, 0.5) - point.call(float(i) / cols, 0.5)).length()
	for j in rows:
		lv += (point.call(0.5, (j + 1.0) / rows) - point.call(0.5, float(j) / rows)).length()
	var us := _stops(cols, lu, bevel)
	var vs := _stops(rows, lv, bevel)
	cols = us.size() - 1
	rows = vs.size() - 1
	var inner := []
	for v in vs:
		var row := []
		for u in us:
			row.append(point.call(u, v))
		inner.append(row)
	var outer := []
	var normals := []
	var faces := []
	var tucked := []
	for j in rows + 1:
		var row_o := []
		var row_n := []
		var row_f := []
		var row_t := []
		for i in cols + 1:
			var du: Vector3 = inner[j][mini(i + 1, cols)] - inner[j][maxi(i - 1, 0)]
			var dv: Vector3 = inner[mini(j + 1, rows)][i] - inner[maxi(j - 1, 0)][i]
			var n := dv.cross(du)
			n = n.normalized() if n.length() > 0.0000001 else Vector3.FORWARD
			var from_u := minf(us[i], 1.0 - us[i]) * lu
			var from_v := minf(vs[j], 1.0 - vs[j]) * lv
			var edge := minf(from_u, from_v)
			var t := thick * lerpf(0.35, 1.0, smoothstep(0.0, bevel, edge))
			var foot: Vector3 = inner[j][i] - n * tuck * (1.0 - smoothstep(0.0, TUCK_REACH, edge))
			row_t.append(foot)
			row_o.append(foot + n * t)
			row_n.append(n)
			# The edge turns over: lit as a rounded corner, not a flat card's.
			var lean := Vector3.ZERO
			if i == 0 or i == cols:
				lean += du.normalized() * (-1.0 if i == 0 else 1.0)
			if j == 0 or j == rows:
				lean += dv.normalized() * (-1.0 if j == 0 else 1.0)
			row_f.append((n + lean * 0.9).normalized())
		outer.append(row_o)
		normals.append(row_n)
		faces.append(row_f)
		tucked.append(row_t)
	inner = tucked
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(q: Array, n: Array, sgn: float) -> void:
		var order: Array = [0, 1, 2, 0, 2, 3] if sgn > 0.0 else [0, 2, 1, 0, 3, 2]
		for k: int in order:
			st.set_normal((n[k] as Vector3) * sgn)
			st.add_vertex(q[k])
	for j in rows:
		for i in cols:
			var n := [normals[j][i], normals[j][i + 1], normals[j + 1][i + 1], normals[j + 1][i]]
			var f := [faces[j][i], faces[j][i + 1], faces[j + 1][i + 1], faces[j + 1][i]]
			quad.call([outer[j][i], outer[j][i + 1], outer[j + 1][i + 1], outer[j + 1][i]], f, 1.0)
			quad.call([inner[j][i], inner[j][i + 1], inner[j + 1][i + 1], inner[j + 1][i]], n, -1.0)
	# The rims: square to the face along each edge.
	for i in cols:
		for j: int in [0, rows]:
			var d: Vector3 = (inner[j][i + 1] - inner[j][i]).cross(normals[j][i]).normalized() * (1.0 if j == 0 else -1.0)
			quad.call([inner[j][i], inner[j][i + 1], outer[j][i + 1], outer[j][i]], [d, d, d, d], 1.0)
	for j in rows:
		for i: int in [0, cols]:
			var d: Vector3 = (inner[j + 1][i] - inner[j][i]).cross(normals[j][i]).normalized() * (-1.0 if i == 0 else 1.0)
			quad.call([inner[j][i], inner[j + 1][i], outer[j + 1][i], outer[j][i]], [d, d, d, d], 1.0)
	return st.commit_to_arrays()


## How far in from its edges a plate's `tuck` is eased (`sheet`), metres.
const TUCK_REACH := 0.03


## The grid lines of a sheet `length` long in `n` even faces, with one more
## along the foot of the bevel at each end. A sheet too narrow for that (a
## strap, a trim) keeps its even faces.
static func _stops(n: int, length: float, bevel: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var in_by := bevel / maxf(length, 0.0001)
	if n < 4 or in_by > 0.3:
		for i in n + 1:
			out.append(float(i) / n)
		return out
	out.append(0.0)
	for i in n - 1:
		out.append(lerpf(in_by, 1.0 - in_by, float(i) / (n - 2)))
	out.append(1.0)
	return out


## How flat a facet of a `panel` is lit: 0 as the body under it curves, 1
## as one flat face.
const FLATNESS := 0.7


## A hard-edged armor plate with facets of its own, laid over a surface:
## `point(u, v)` as `sheet` takes it. `pts` are its corners [u, v, height
## off the surface in metres] and `faces` the flat facets between them (each
## a list of corners in order round it, convex). The creases between facets
## stay sharp while every facet bends with the body. Round its outline runs
## a chamfer `bevel` wide and a wall down to `foot` metres off the surface,
## so it always closes onto what is under it and never shows a hollow.
## `grow` pushes the whole outline out by that much: the same plate again,
## bigger and lower, is the backing it is mounted on. `fine` is how far
## a facet may cut the corner of a curve it bends round, metres.
static func panel(point: Callable, pts: Array, faces: Array, bevel := 0.004, foot := -0.012, grow := 0.0, fine := 0.0016) -> Array:
	# Triangles of corners, and which edges are on the outline.
	var tris := []
	var uses := {}
	# Which facet each triangle is of.
	var of := []
	for face: Array in faces:
		for k in range(1, face.size() - 1):
			tris.append([face[0], face[k], face[k + 1]])
			of.append(tris.size() - k)
		for k in face.size():
			var a: int = face[k]
			var b: int = face[(k + 1) % face.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = int(uses.get(key, 0)) + 1
	# The surface and which way is out from it at (u, v), read once each.
	var seen := {}
	var lay := func(q: Vector3) -> Array:
		var key := Vector2i(roundi(q.x * 4096.0), roundi(q.y * 4096.0))
		if not seen.has(key):
			# Read toward the middle, so an edge never looks past the plate.
			var here: Vector3 = point.call(q.x, q.y)
			var eu := 0.02 if q.x < 0.5 else -0.02
			var ev := 0.02 if q.y < 0.5 else -0.02
			var du: Vector3 = (point.call(q.x + eu, q.y) - here) / eu
			var dv: Vector3 = (point.call(q.x, q.y + ev) - here) / ev
			seen[key] = [here, dv.cross(du).normalized(), du, dv]
		return seen[key]
	var at := func(q: Vector3) -> Vector3:
		var s: Array = lay.call(q)
		return s[0] + s[1] * q.z
	var corner := func(i: int) -> Vector3:
		return Vector3(pts[i][0], pts[i][1], pts[i][2])
	# Every facet is cut into the same number of steps, so shared edges meet.
	# As many as keep a straight step from cutting into what it bends round.
	var bow := 0.0
	for key: Vector2i in uses:
		var a: Vector3 = corner.call(key.x)
		var b: Vector3 = corner.call(key.y)
		bow = maxf(bow, (at.call(a.lerp(b, 0.5)) - (at.call(a) + at.call(b)) * 0.5).length())
	var n := clampi(ceili(sqrt(bow / fine)), 1, 5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var emit := func(p: Array, nrm: Array) -> void:
		var out: Vector3 = nrm[0] + nrm[1] + nrm[2]
		var turn: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
		if turn.length_squared() < 1e-14:
			return
		for k: int in ([0, 2, 1] if turn.dot(out) > 0.0 else [0, 1, 2]):
			st.set_normal(nrm[k])
			st.add_vertex(p[k])
	# The outline, pushed out: at each corner of it, the two edges' ways out.
	var ways := {}
	for tri: Array in tris:
		for k in 3:
			var a: int = tri[k]
			var b: int = tri[(k + 1) % 3]
			if int(uses.get(Vector2i(mini(a, b), maxi(a, b)), 0)) != 1:
				continue
			var pa: Vector3 = at.call(corner.call(a))
			var pb: Vector3 = at.call(corner.call(b))
			var away: Vector3 = (pb - pa).cross((lay.call(corner.call(a)) as Array)[1]).normalized()
			if away.dot(at.call(corner.call(tri[(k + 2) % 3])) - pa) > 0.0:
				away = -away
			for i: int in [a, b]:
				if not ways.has(i):
					ways[i] = []
				(ways[i] as Array).append(away)
	var way_of := func(i: int) -> Vector3:
		var sum := Vector3.ZERO
		for w: Vector3 in ways[i]:
			sum += w
		var mid := sum.normalized()
		return mid / maxf(0.5, mid.dot(ways[i][0]))
	# Each facet's own way out: its light is mostly that of a flat face, so
	# it reads as cut plate, not as the soft body it follows.
	var flat := {}
	for k in tris.size():
		var c: Array = (tris[k] as Array).map(corner).map(at)
		var turn: Vector3 = (c[1] - c[0]).cross(c[2] - c[0])
		var out: Vector3 = (lay.call(corner.call(tris[k][0])) as Array)[1]
		flat[of[k]] = flat.get(of[k], Vector3.ZERO) + turn * signf(turn.dot(out))
	for index in tris.size():
		var tri: Array = tris[index]
		var c: Array = tri.map(corner)
		var facing := (flat[of[index]] as Vector3).normalized()
		# How the height climbs over this facet, for its normal.
		var e1: Vector3 = c[1] - c[0]
		var e2: Vector3 = c[2] - c[0]
		var den := e1.x * e2.y - e1.y * e2.x
		if absf(den) < 1e-9:
			continue
		var hu := (e1.z * e2.y - e1.y * e2.z) / den
		var hv := (e1.x * e2.z - e1.z * e2.x) / den
		if grow == 0.0:
			var grid := {}
			for i in n + 1:
				for j in n + 1 - i:
					var q: Vector3 = c[0] + e1 * (float(i) / n) + e2 * (float(j) / n)
					var s: Array = lay.call(q)
					var nrm: Vector3 = ((s[3] as Vector3) + s[1] * hv).cross((s[2] as Vector3) + s[1] * hu).normalized().lerp(facing, FLATNESS).normalized()
					grid[Vector2i(i, j)] = [s[0] + s[1] * q.z, nrm]
			for i in n:
				for j in n - i:
					var quad := [[Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1)]]
					if i + j < n - 1:
						quad.append([Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)])
					for t: Array in quad:
						emit.call([grid[t[0]][0], grid[t[1]][0], grid[t[2]][0]], [grid[t[0]][1], grid[t[1]][1], grid[t[2]][1]])
		# The chamfer and the wall along its outline edges.
		for k in 3:
			var a: int = tri[k]
			var b: int = tri[(k + 1) % 3]
			if int(uses.get(Vector2i(mini(a, b), maxi(a, b)), 0)) != 1:
				continue
			var wa: Vector3 = way_of.call(a)
			var wb: Vector3 = way_of.call(b)
			var rows := []
			for i in n + 1:
				var x := float(i) / n
				var q: Vector3 = (corner.call(a) as Vector3).lerp(corner.call(b), x)
				var s: Array = lay.call(q)
				# Between the corners an edge goes straight out.
				var way: Vector3 = wa.lerp(wb, x)
				var face: Vector3 = s[0] + s[1] * q.z
				rows.append([face, face + way * (bevel + grow) - s[1] * bevel, s[0] + way * (bevel + grow) + s[1] * foot, s[1], way.normalized()])
			for i in n:
				var r0: Array = rows[i]
				var r1: Array = rows[i + 1]
				var slant0: Vector3 = (r0[3] + r0[4]).normalized()
				var slant1: Vector3 = (r1[3] + r1[4]).normalized()
				emit.call([r0[0], r1[0], r1[1]], [slant0, slant1, slant1])
				emit.call([r0[0], r1[1], r0[1]], [slant0, slant1, slant0])
				emit.call([r0[1], r1[1], r1[2]], [r0[4], r1[4], r1[4]])
				emit.call([r0[1], r1[2], r0[2]], [r0[4], r1[4], r0[4]])
	return st.commit_to_arrays()


## The corners and facets of a plate that is the same on both sides, from
## its right half: `pts` with u from 0 (the middle) to 1 (the right edge),
## `faces` between them. Corners on the middle are shared. For `panel`, u
## comes out from 0 (left) to 1 (right).
static func mirrored(pts: Array, faces: Array) -> Array:
	var all := []
	var other := []
	for p: Array in pts:
		all.append([0.5 + p[0] * 0.5, p[1], p[2]])
	for i in pts.size():
		if pts[i][0] < 0.0001:
			other.append(i)
			continue
		other.append(all.size())
		all.append([0.5 - pts[i][0] * 0.5, pts[i][1], pts[i][2]])
	var both := faces.duplicate(true)
	for face: Array in faces:
		var back := []
		for i: int in face:
			back.push_front(other[i])
		# A facet across the middle would come out twice: author it in halves.
		both.append(back)
	return [all, both]


## A raised bead `wide` across and `high`, laid along `points` on a surface
## whose ways out are `ways`: the metal edging round a plate, a cord, a
## painted line. Two faces a step, open underneath, so many cost little.
static func bead(points: PackedVector3Array, ways: PackedVector3Array, wide: float, high: float, closed := false) -> Array:
	var n := points.size()
	var rows := []
	for i in n:
		var prev := points[(i - 1 + n) % n] if closed or i > 0 else points[i]
		var next := points[(i + 1) % n] if closed or i < n - 1 else points[i]
		var across := (next - prev).cross(ways[i]).normalized()
		rows.append([points[i] - across * wide * 0.5, points[i] + ways[i] * high, points[i] + across * wide * 0.5, across, ways[i]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n if closed else n - 1:
		var a: Array = rows[i]
		var b: Array = rows[(i + 1) % n]
		for side in 2:
			var lean_a: Vector3 = (a[4] + a[3] * (side * 2.0 - 1.0)).normalized()
			var lean_b: Vector3 = (b[4] + b[3] * (side * 2.0 - 1.0)).normalized()
			var low := side * 2
			for t: Array in [[a[low], b[low], b[1], lean_a, lean_b, b[4]], [a[low], b[1], a[1], lean_a, b[4], a[4]]]:
				var turn: Vector3 = (t[1] - t[0]).cross(t[2] - t[0])
				if turn.length_squared() < 1e-16:
					continue
				for k: int in ([0, 2, 1] if turn.dot(t[3] + t[4] + t[5]) > 0.0 else [0, 1, 2]):
					st.set_normal(t[3 + k])
					st.add_vertex(t[k])
	return st.commit_to_arrays()


## The polar angle at height `y` (a share of the radius, 1 the top).
static func pol(y: float) -> float:
	return acos(clampf(y, -1.0, 1.0))


static func const_of(v: float) -> Callable:
	return func(_a: float) -> float: return v


## ---------------------------------------------------------------- materials

## A matte or metal finish, shared by everything asking for the same one.
## `finish` (a key of `FINISHES`, or "" for none) lays that surface's
## texture over the colour (`dress_finish`), or with `sleek` leaves
## it smooth: lacquer or bare ceramic instead of chipped paint, which still
## wears as that finish does once it is hit.
static func mat(color: Color, rough := 0.8, metal := 0.0, finish := "", sleek := false) -> StandardMaterial3D:
	var key := "m%s/%.2f/%.2f/%s%s" % [color.to_html(), rough, metal, finish, "/sleek" if sleek else ""]
	_mats_lock.lock()
	var m: StandardMaterial3D = _mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if finish != "":
			m.set_meta("finish", [finish, color, rough, metal, sleek])
			dress_finish(m)
		_mats[key] = m
	_mats_lock.unlock()
	return m


## ---------------------------------------------------------------- finishes

## Surface textures for worn gear, made in Material Maker from the graphs in
## `tools/materials/` (see its README): painted plate with chips and
## scratches, woven nylon, webbing and rubber. Each is a neutral grey the
## finish's colour (a frame's paint) tints, projected three ways in the
## piece's own space (`uv1_triplanar`), so the built pieces need no UVs and
## a texture rides with the bone a piece hangs on. Folder under
## `FINISH_DIR`, metres one texture covers, and the texture's mean albedo
## (linear, as the shader sees it), roughness (ORM green) and metalness
## (ORM blue), measured by `tools/materials/texcheck.ps1`: the colour, roughness and
## metal asked for are divided by those, so a finish keeps the look its
## flat colour had on average and only adds detail.
const FINISH_DIR := "res://assets/textures/gear/"
const FINISHES := {
	"plate": {"tile": 0.45, "albedo": 0.2385, "rough": 0.5363, "metal": 0.139, "chips": true, "relief": 0.45},
	"fabric": {"tile": 0.12, "albedo": 0.2222, "rough": 0.8938, "metal": 0.0},
	"webbing": {"tile": 0.1, "albedo": 0.2209, "rough": 0.8428, "metal": 0.0},
	"rubber": {"tile": 0.25, "albedo": 0.1858, "rough": 0.8972, "metal": 0.0},
	# Pack guns (`Look.GUN_FINISHES`, drawn by `gear.gdshader`).
	"gunmetal": {"tile": 0.25, "albedo": 0.2575, "rough": 0.4205, "metal": 0.8482},
	"polymer": {"tile": 0.15, "albedo": 0.2038, "rough": 0.7654, "metal": 0.0},
	# Vehicles and pack props (`Look.vehicle_finish`, `Look.prop_finishes`).
	# Rusted paint's means are the paint's alone (not the rust's), so the
	# paint keeps its own shade and the rust only darkens it.
	"carpaint": {"tile": 1.0, "albedo": 0.2881, "rough": 0.2662, "metal": 0.3565},
	"rustpaint": {"tile": 0.6, "albedo": 0.2237, "rough": 0.6425, "metal": 0.0985},
}
## A finish with "chips" has a `Mask.png` (white where the paint is worn
## through, made from its ORM by `tools/materials/make_mask.py`): there the
## bare metal (`CHIP_COLOR`) is laid over after the paint's tint, so a chip
## reads bright and grey on any paint, not as a dark speck of it.
## Its alpha is how much of the metal shows through at most: a chip keeps a
## little of the paint's shade. Dark paints wear less (`chip_strength`):
## any metal shows against black, so full wear there reads as speckle.
const CHIP_COLOR := Color(0.5, 0.51, 0.52, 0.33)
## Whether finishes are laid on (the "Fine surface detail" setting, off on
## the Low and Lowest picks: the flat colours then cost nothing).
static var detail := true
## False on a headless server, which draws nothing (a test may set it).
static var drawn := DisplayServer.get_name() != "headless"
static var _finish_tex := {}


## Lays the finish recorded on `m` on it, or takes it off without `detail`
## or on a headless server (which draws nothing).
static func dress_finish(m: StandardMaterial3D) -> void:
	var meta: Array = m.get_meta("finish")
	var def: Dictionary = FINISHES[meta[0]]
	var color: Color = meta[1]
	var on: bool = detail and drawn and not bool(meta[4]) and _finish_ready(meta[0])
	m.albedo_texture = _finish_tex[meta[0] + "/Color"] if on else null
	m.normal_enabled = on
	m.normal_texture = _finish_tex[meta[0] + "/NormalGL"] if on else null
	m.normal_scale = float(def.get("relief", 1.0))
	m.roughness_texture = _finish_tex[meta[0] + "/ORM"] if on else null
	m.metallic_texture = m.roughness_texture
	m.ao_enabled = on
	m.ao_texture = m.roughness_texture
	m.uv1_triplanar = on
	# Sharp: a face between two axes takes mostly one, not a smeared blend.
	m.uv1_triplanar_sharpness = 10.0
	var chips: bool = on and bool(def.get("chips", false))
	m.detail_enabled = chips
	m.detail_mask = _finish_tex[meta[0] + "/Mask"] if chips else null
	m.detail_albedo = _chip_texture(chip_strength(color)) if chips else null
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	var scale := 1.0 / float(def["tile"])
	m.uv1_scale = Vector3(scale, scale, scale) if on else Vector3.ONE
	if on:
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		# The texture multiplies the colour in linear light; dividing by its
		# mean there (above 1 is fine) keeps the paint's average shade.
		var lin := color.srgb_to_linear() * (1.0 / maxf(float(def["albedo"]), 0.05))
		lin.a = color.a
		m.albedo_color = lin.linear_to_srgb()
		m.roughness = clampf(float(meta[2]) / maxf(float(def["rough"]), 0.05), 0.0, 1.0)
		var mean_metal := float(def["metal"])
		m.metallic = clampf(float(meta[3]) / mean_metal, 0.0, 1.0) if mean_metal > 0.01 else 0.0
	else:
		m.albedo_color = color
		m.roughness = meta[2]
		m.metallic = meta[3]


## Turns finishes on or off on every material built so far, so the bodies
## already dressed change at once (`GameSettings.apply_graphics`).
static func set_detail(on: bool) -> void:
	if on == detail:
		return
	_mats_lock.lock()
	detail = on
	for m: Variant in _mats.values():
		if m is StandardMaterial3D and (m as StandardMaterial3D).has_meta("finish"):
			dress_finish(m)
	_mats_lock.unlock()


## ---------------------------------------------------------------- wear

## What a part of worn gear is made of, in the order of the tables in
## `armor_surface.gdshaderinc`.
const KINDS: Array[String] = ["plate", "lacquer", "metal", "fabric", "webbing", "rubber", "glow", "plain"]
## How worn gear is when nothing says otherwise: 0 as issued, 1 a wreck.
const WEAR_USUAL := 0.45
const SURFACE_SHADER := "res://assets/shaders/armor_surface.gdshader"
const HIT_SHADER := "res://assets/shaders/plate_wear.gdshader"
const DETAIL_MAP := "res://assets/textures/gear/armor_detail.png"
## A lit part's brightness is kept in eighths, in a byte.
const GLOW_MOST := 8.0
## How far (m) an edge that folds less than a square corner stands off
## itself, so it wears less (`_creases`), and the least fold (degrees) that
## is an edge at all.
const SOFT_EDGE := 0.011
const LEAST_FOLD := 14.0
## Further (m) from any edge than wear reaches.
const NO_EDGE := 1.0
const NO_CREASE := Color(NO_EDGE, NO_EDGE, NO_EDGE)
## How far (m) over a corner a neighbour still keeps the weather off it.
const SEAM_REACH := 0.035
## Corners asked at one go how open they are (`surface`).
const STRETCH := 1200


## The one material all worn gear is drawn in: what each part is painted and
## made of is in its vertices (`surface`), so frames in different paints
## still share it.
static func worn_surface() -> ShaderMaterial:
	return _surface_mat("worn_surface", SURFACE_SHADER)


## The same surface once it has been hit (`plate_wear.gd`): the damage over
## it is set by each mesh (instance uniforms `hurt`, `dark` and `mark0` to
## `mark3`), so bodies share this one too.
static func hit_surface() -> ShaderMaterial:
	return _surface_mat("hit_surface", HIT_SHADER)


static func _surface_mat(key: String, shader: String) -> ShaderMaterial:
	_mats_lock.lock()
	var m: ShaderMaterial = _mats.get(key)
	if m == null:
		m = ShaderMaterial.new()
		# What reads colours off a body goes by the name (`PoseBaker`).
		m.resource_name = "WornGear"
		m.shader = load(shader) as Shader
		if drawn and ResourceLoader.exists(DETAIL_MAP):
			m.set_shader_parameter("detail_map", load(DETAIL_MAP))
		_mats[key] = m
	_mats_lock.unlock()
	return m


## Which of `KINDS` a material asked for with `mat` or `glow` is, or -1 for
## one that stays a material of its own (glass, a glint).
static func kind_of(material: Material) -> int:
	var m := material as StandardMaterial3D
	if m == null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or _glassy(m) \
			or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return -1
	if m.has_meta("finish"):
		var finish: Array = m.get_meta("finish")
		return KINDS.find("lacquer" if bool(finish[4]) else str(finish[0]))
	if m.emission_enabled:
		return KINDS.find("glow")
	return KINDS.find("metal" if m.metallic >= 0.4 else "plain")


static func _glassy(m: StandardMaterial3D) -> bool:
	return m.metallic > 0.8 and m.roughness < 0.1 or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


## One surface in `worn_surface` out of `parts`, each [a triangle surface's
## arrays, the material it was built in]: [arrays, groups], a group for each
## part, [first corner, corners, whether it is hard, its material]. Every
## corner carries its paint (colour), what it is made of and how worn (the
## colour's alpha), how much dirt it picks up all over, how open to the air
## it is, its roughness and metal (CUSTOM1), how far it is from the edges of
## its triangle that are the piece's own (CUSTOM2), where it is at rest
## (CUSTOM0), and where on the grain it falls (UV, metres, the flattest way
## round the piece). `wear` is how worn it all is (`WEAR_USUAL`). Touches
## nothing in the scene, so it may run on a worker thread.
static func surface(parts: Array, wear := WEAR_USUAL, soil := 0.0) -> Array:
	var made: Array = []
	made.resize(parts.size())
	_each(parts.size(), func(i: int) -> void: made[i] = _on_grain(parts[i][0], _hard(parts[i][1])))
	var groups: Array = []
	var from := 0
	var soup := PackedVector3Array()
	for i in parts.size():
		var verts: PackedVector3Array = made[i][Mesh.ARRAY_VERTEX]
		groups.append([from, verts.size(), _hard(parts[i][1]), parts[i][1]])
		from += verts.size()
		for k: int in made[i][Mesh.ARRAY_INDEX]:
			soup.append(verts[k])
	var shape := TriangleMesh.new()
	if not shape.create_from_faces(soup):
		shape = null
	# How open every corner is, a stretch of corners a job: the big parts would
	# keep one worker long after the rest are done.
	var stretches := []
	for i in parts.size():
		for start in range(0, groups[i][1], STRETCH):
			stretches.append([i, start, mini(start + STRETCH, groups[i][1]), PackedByteArray()])
	if shape != null:
		_each(stretches.size(), func(k: int) -> void:
			var each: Array = stretches[k]
			each[3] = _opens(shape, made[each[0]][Mesh.ARRAY_VERTEX], made[each[0]][Mesh.ARRAY_NORMAL], each[1], each[2]))
	for i in parts.size():
		_paint(made[i], parts[i][1], wear, soil)
	for each: Array in stretches:
		var about: PackedByteArray = made[each[0]][Mesh.ARRAY_CUSTOM1]
		var opens: PackedByteArray = each[3]
		for k in opens.size():
			about[(each[1] + k) * 4 + 1] = opens[k]
		made[each[0]][Mesh.ARRAY_CUSTOM1] = about
	return [_joined(made, groups), groups]


## `surface` without what takes long to work out: right in its paint, with no
## grain, wear or dirt yet. What a merged piece is drawn with for the moment
## until a worker has the rest (`Unfinished`).
static func _sketch(parts: Array, wear: float, soil: float) -> Array:
	var made := []
	var groups := []
	var from := 0
	for part: Array in parts:
		var st := SurfaceTool.new()
		st.create_from_arrays(part[0])
		st.index()
		var arrays := st.commit_to_arrays()
		var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for lost: int in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV2]:
			arrays[lost] = null
		var flat := PackedVector2Array()
		flat.resize(count)
		arrays[Mesh.ARRAY_TEX_UV] = flat
		var none := PackedColorArray()
		none.resize(count)
		none.fill(NO_CREASE)
		arrays[Mesh.ARRAY_COLOR] = none
		_paint(arrays, part[1], wear, soil)
		made.append(arrays)
		groups.append([from, count, _hard(part[1]), part[1]])
		from += count
	return [_joined(made, groups), groups]


## The parts' arrays end to end, each part's corners from where its group says.
static func _joined(made: Array, groups: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for g in made.size():
		var arrays: Array = made[g]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in index.size():
			index[i] += groups[g][0]
		arrays[Mesh.ARRAY_INDEX] = index
		for a in Mesh.ARRAY_MAX:
			if arrays[a] == null:
				continue
			if out[a] == null:
				out[a] = arrays[a]
			else:
				out[a].append_array(arrays[a])
	return out


## The worn surface of a merged piece still being worked out: a worker does it
## (a frame's ten pieces would hold a frame up a quarter of a second), then the
## mesh is changed in place, so every body and stand wearing it gets it.
class Unfinished:
	## `surface`, bound to what it works from.
	var work: Callable
	var mesh: WeakRef
	var task := -1
	var _lock := Mutex.new()
	var _made: Array = []

	## `surface`'s answer, worked out by whoever asks first. Any thread.
	func made() -> Array:
		_lock.lock()
		if _made.is_empty():
			_made = work.call()
			work = Callable()
		_lock.unlock()
		return _made


## Pieces still being worked out.
static var _unfinished: Array[Unfinished] = []


## Gives `mesh` its worn surface now, even if a worker still has it: for what
## reads a mesh's corners once and keeps them (`MeshArrays`), which finds them
## there. The frame waits for it: whoever can wait instead asks `ready`.
static func settle(mesh: Mesh) -> void:
	if not mesh.has_meta("unfinished"):
		return
	var job: Unfinished = mesh.get_meta("unfinished")
	mesh.remove_meta("unfinished")
	var made := job.made()
	var piece := mesh as ArrayMesh
	# Quietly: a mesh instance told its mesh has no surfaces for a moment
	# would forget the materials laid over it (a cloak, a hit).
	piece.set_block_signals(true)
	piece.clear_surfaces()
	piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], {}, SURFACE_FORMAT)
	piece.surface_set_material(0, worn_surface())
	piece.set_block_signals(false)
	piece.set_meta("groups", made[1])
	MeshArrays.keep(piece, 0, made[0])


## Whether every merged piece under `root` has its worn surface.
static func ready(root: Node) -> bool:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh != null and mesh.has_meta("unfinished"):
			return false
	return true


static func _finish(job: Unfinished) -> void:
	if not job in _unfinished:
		return
	WorkerThreadPool.wait_for_task_completion(job.task)
	_unfinished.erase(job)
	var mesh: Variant = job.mesh.get_ref()
	if mesh != null:
		settle(mesh)


## Waits for the workers still on a piece (`Look` calls it as it leaves).
static func release() -> void:
	for job in _unfinished:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_unfinished.clear()
	for key: String in _coming.keys():
		var coming: Coming = _coming[key]
		LongJobs.finish(coming.job)
		if coming.root != null:
			coming.root.free()
	_coming.clear()


## A piece being built on a worker (`prepare`).
class Coming:
	var job: LongJobs.Job
	var root: Node3D


## Pieces being built on workers, or built there and not asked for yet, by
## key.
static var _coming := {}


## Has a worker build the piece `cached` will be asked for with `key` and
## `make`, so all that is left then is to make its mesh. True once it is
## there; ask again every frame until it is, since only so many are built
## side by side (`LongJobs`). `make` must touch nothing but numbers and nodes of its own
## (`add`): no files, no mesh, nothing in the tree.
static func prepare(key: String, make: Callable) -> bool:
	if _built.has(key):
		return true
	var coming: Coming = _coming.get(key)
	if coming == null:
		if not LongJobs.has_room():
			return false
		if drawn and detail and not _finishes_in:
			_load_finishes()
		coming = Coming.new()
		coming.job = LongJobs.start(func() -> void: coming.root = make.call())
		_coming[key] = coming
	return LongJobs.is_done(coming.job)


## The finishes worn gear is made in, and whether their maps are in memory.
const WORN_FINISHES: Array[String] = ["plate", "fabric", "webbing", "rubber"]
static var _finishes_in := false


## Loads those maps on the game's own thread before a worker builds anything
## of them. A worker would load them holding the materials, and whoever asks
## for one of those meanwhile would wait for the disk with it.
static func _load_finishes() -> void:
	_finishes_in = true
	_mats_lock.lock()
	for finish in WORN_FINISHES:
		_finish_ready(finish)
	_mats_lock.unlock()


## The piece a worker has built for `key`, or null. One still being built is
## not waited for: the worker may be waiting for this thread itself.
static func _come(key: String) -> Node3D:
	var coming: Coming = _coming.get(key)
	if coming == null or not LongJobs.is_done(coming.job):
		return null
	_coming.erase(key)
	return _hang(coming.root)


## Runs `job` for each of `count` parts, side by side on the workers, so a
## frame put on mid-game holds the main thread up less. One that is already
## on a worker (a yoke's) does them in turn: waiting there could block it.
static func _each(count: int, job: Callable) -> void:
	if count < 2 or OS.get_thread_caller_id() != OS.get_main_thread_id():
		for i in count:
			job.call(i)
		return
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, count, -1, true, "worn surface"))


## The format `surface`'s arrays are added to a mesh with.
const SURFACE_FORMAT := (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)


## Whether a part in `material` is stiff: a plate or metal, not cloth.
static func _hard(material: Material) -> bool:
	var m := material as StandardMaterial3D
	if m == null:
		return false
	if m.has_meta("finish"):
		return str((m.get_meta("finish") as Array)[0]) == "plate"
	return m.metallic >= 0.4


## A surface's arrays with UVs that lay the grain on it, each triangle from
## the side it most faces, and a `hard` part's creases in the colours. No
## tangents: the shader works the grain's lean out by itself.
static func _on_grain(arrays: Array, hard: bool) -> Array:
	var st := SurfaceTool.new()
	if arrays[Mesh.ARRAY_INDEX] != null:
		st.create_from_arrays(arrays)
		st.deindex()
		arrays = st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs := PackedVector2Array()
	uvs.resize(verts.size())
	for t in range(0, verts.size() - 2, 3):
		match (verts[t + 1] - verts[t]).cross(verts[t + 2] - verts[t]).abs().max_axis_index():
			Vector3.AXIS_X:
				for i in range(t, t + 3):
					uvs[i] = Vector2(verts[i].z, verts[i].y)
			Vector3.AXIS_Y:
				for i in range(t, t + 3):
					uvs[i] = Vector2(verts[i].x, verts[i].z)
			_:
				for i in range(t, t + 3):
					uvs[i] = Vector2(verts[i].x, verts[i].y)
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TANGENT] = null
	if hard:
		arrays[Mesh.ARRAY_COLOR] = _creases(verts, arrays[Mesh.ARRAY_NORMAL])
	else:
		var none := PackedColorArray()
		none.resize(verts.size())
		none.fill(NO_CREASE)
		arrays[Mesh.ARRAY_COLOR] = none
	st = SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.index()
	return st.commit_to_arrays()


## How far each corner of a triangle soup is from its triangle's three edges
## (red, green, blue, metres), for those that are edges of the piece: folded
## outward, or with nothing beyond. The rest are `NO_EDGE` off. The nearest of
## the three, drawn, is then the true distance to an edge anywhere on it.
static func _creases(verts: PackedVector3Array, normals: PackedVector3Array) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(verts.size())
	out.fill(NO_CREASE)
	var ids := {}
	var id := PackedInt32Array()
	id.resize(verts.size())
	for i in verts.size():
		var spot := Vector3i((verts[i] * 5000.0).round())
		var known: int = ids.get(spot, -1)
		if known < 0:
			known = ids.size()
			ids[spot] = known
		id[i] = known
	# Each edge's triangles, by its two ends: the first and the second.
	var first := {}
	var second := {}
	var count := ids.size()
	for i in verts.size():
		var next := i + 1 if i % 3 != 2 else i - 2
		var key := mini(id[i], id[next]) * count + maxi(id[i], id[next])
		if not first.has(key):
			first[key] = i / 3
		elif not second.has(key):
			second[key] = i / 3
	var least := cos(deg_to_rad(LEAST_FOLD))
	for key: int in first:
		var t: int = first[key]
		var u: int = second.get(key, -1)
		var sharp := 0.75
		if u >= 0:
			var n := _facing(verts, normals, t)
			var m := _facing(verts, normals, u)
			var fold := n.dot(m)
			if fold > least:
				continue
			# Folded in, it is a seam, which stays painted.
			var over := (verts[u * 3] + verts[u * 3 + 1] + verts[u * 3 + 2] - verts[t * 3] - verts[t * 3 + 1] - verts[t * 3 + 2]) / 3.0
			if over.dot(n) > 0.0:
				continue
			sharp = clampf((1.0 - fold) / 0.3, 0.0, 1.0)
		for tri: int in [t, u]:
			if tri < 0:
				continue
			for k in 3:
				var a := tri * 3 + k
				var b := tri * 3 + (k + 1) % 3
				if mini(id[a], id[b]) * count + maxi(id[a], id[b]) != key:
					continue
				var soft := (1.0 - sharp) * SOFT_EDGE
				var c := tri * 3 + (k + 2) % 3
				var along := verts[b] - verts[a]
				var far := along.cross(verts[c] - verts[a]).length() / maxf(along.length(), 1e-6)
				# Filled in order, so neighbours along one edge share corners.
				var slot := 0 if out[a].r == NO_EDGE and out[c].r == NO_EDGE else (1 if out[a].g == NO_EDGE and out[c].g == NO_EDGE else 2)
				out[a][slot] = soft
				out[b][slot] = soft
				out[c][slot] = soft + far
	return out


## Which way triangle `t` of a soup faces, by its normals: not every shape
## winds its inside and its rims the same way round.
static func _facing(verts: PackedVector3Array, normals: PackedVector3Array, t: int) -> Vector3:
	var out := (verts[t * 3 + 2] - verts[t * 3]).cross(verts[t * 3 + 1] - verts[t * 3]).normalized()
	return out if out.dot(normals[t * 3] + normals[t * 3 + 1] + normals[t * 3 + 2]) >= 0.0 else -out


## Writes what `material` is into `arrays`' corners (`surface`), each of them
## open to the air.
static func _paint(arrays: Array, material: Material, wear: float, soil: float) -> void:
	var m := material as StandardMaterial3D
	var kind := maxi(kind_of(m), 0)
	var meta: Array = m.get_meta("finish", ["", m.albedo_color, m.roughness, m.metallic, false])
	var color: Color = m.emission if KINDS[kind] == "glow" else meta[1]
	color.a8 = kind * 32 + roundi(clampf(wear, 0.0, 1.0) * 31.0)
	var rough := roundi(clampf(float(meta[2]), 0.0, 1.0) * 255.0)
	var metal := roundi(clampf(m.emission_energy_multiplier / GLOW_MOST if KINDS[kind] == "glow" else float(meta[3]), 0.0, 1.0) * 255.0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# The three nears of `_creases`, as the renderer takes them.
	arrays[Mesh.ARRAY_CUSTOM2] = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array().to_float32_array()
	var colors := PackedColorArray()
	colors.resize(verts.size())
	colors.fill(color)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = verts.to_byte_array().to_float32_array()
	# Four bytes a corner, all the same but the second, so filled at one go.
	var same := PackedInt32Array()
	same.resize(verts.size())
	same.fill(roundi(clampf(soil, 0.0, 1.0) * 255.0) | 255 << 8 | rough << 16 | metal << 24)
	arrays[Mesh.ARRAY_CUSTOM1] = same.to_byte_array()


## How open the corners from `start` up to `end` are (`_open`), a byte each.
static func _opens(shape: TriangleMesh, verts: PackedVector3Array, normals: PackedVector3Array, start: int, end: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(end - start)
	var known := {}
	for i in range(start, end):
		# One answer for a centimetre of one side of the piece.
		var v := verts[i] * 100.0
		var n := normals[i]
		var key := (roundi(v.x) + 512) << 26 | (roundi(v.y) + 512) << 16 | (roundi(v.z) + 512) << 6 \
				| (roundi(n.x) + 1) << 4 | (roundi(n.y) + 1) << 2 | (roundi(n.z) + 1)
		var open: int = known.get(key, -1)
		if open < 0:
			open = roundi(_open(shape, verts[i], n) * 255.0)
			known[key] = open
		out[i - start] = open
	return out


## How much of the sky over a corner is open (0 to 1): low down where one
## part meets another, where dirt gathers.
static func _open(shape: TriangleMesh, at: Vector3, normal: Vector3) -> float:
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized() * 1.2
	var other := normal.cross(side)
	var from := at + normal * 0.0015
	var open := 0.0
	for way: Vector3 in [normal, normal + side, normal - side, normal + other, normal - other]:
		var hit := shape.intersect_segment(from, from + way.normalized() * SEAM_REACH)
		open += 0.2 if hit.is_empty() else 0.2 * from.distance_to(hit["position"]) / SEAM_REACH
	return open


## A finish's maps by name ("Color", "NormalGL", "ORM", and "Mask" for
## one with chips), or empty when they are missing or nothing is drawn.
static func finish_maps(finish: String) -> Dictionary:
	var maps := {}
	_mats_lock.lock()
	if drawn and FINISHES.has(finish) and _finish_ready(finish):
		for map: String in ["Color", "NormalGL", "ORM", "Mask"]:
			if _finish_tex.has(finish + "/" + map):
				maps[map] = _finish_tex[finish + "/" + map]
	_mats_lock.unlock()
	return maps


static func _finish_ready(finish: String) -> bool:
	if _finish_tex.has(finish + "/Color"):
		return true
	var dir := FINISH_DIR + finish + "/"
	var maps: Array[String] = ["Color", "NormalGL", "ORM"]
	if FINISHES[finish].get("chips", false):
		maps.append("Mask")
	for map: String in maps:
		if not ResourceLoader.exists(dir + map + ".png"):
			return false
	# Loaded at runtime, not preloaded: a fresh checkout has not imported them.
	for map: String in maps:
		_finish_tex[finish + "/" + map] = load(dir + map + ".png")
	return true


## Bare metal for chips: one colour, so a tiny texture.
## How much a chip shows on `paint`: `CHIP_COLOR`'s alpha on mid and light
## paints, about half that on near-black ones (by the paint's linear luma).
static func chip_strength(paint: Color) -> float:
	var lin := paint.srgb_to_linear()
	var luma := lin.r * 0.2126 + lin.g * 0.7152 + lin.b * 0.0722
	return CHIP_COLOR.a * lerpf(0.5, 1.0, smoothstep(0.01, 0.2, luma))


## Bare metal for chips at `strength`: one colour, so a tiny texture, kept
## per strength in steps of a twentieth.
static func _chip_texture(strength: float) -> Texture2D:
	var step := roundi(clampf(strength, 0.0, 1.0) * 20.0)
	var key := "chip/%d" % step
	if not _finish_tex.has(key):
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(CHIP_COLOR.r, CHIP_COLOR.g, CHIP_COLOR.b, step / 20.0))
		_finish_tex[key] = ImageTexture.create_from_image(img)
	return _finish_tex[key]


## A lit part: an accent, a seam, a gauge.
static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "g%s/%.2f" % [color.to_html(), energy]
	_mats_lock.lock()
	var m: StandardMaterial3D = _mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = color.darkened(0.3)
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	_mats_lock.unlock()
	return m


## Smoked visor glass, tinted a touch toward the display's colour, glossy
## so the sky and the room show in it.
static func glass(color: Color) -> StandardMaterial3D:
	return mat(Color(0.02, 0.025, 0.03).lerp(color, 0.07), 0.05, 0.85)


## A faint highlight across glass.
static func glint() -> StandardMaterial3D:
	_mats_lock.lock()
	var m: StandardMaterial3D = _mats.get("glint")
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = Color(0.8, 0.88, 1.0, 0.35)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(0.8, 0.88, 1.0)
		m.emission_energy_multiplier = 0.18
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats["glint"] = m
	_mats_lock.unlock()
	return m


## ---------------------------------------------------------------- building

## Adds `shape` in `material` to `root` under the name `part`: a plain node
## that carries the two until its piece is merged. Names say what a piece is
## (tests look for them); `merge` keeps them in the "parts" meta.
static func add(root: Node3D, part: String, shape: Array, material: Material, at := Vector3.ZERO,
		basis := Basis.IDENTITY) -> Node3D:
	var node := Node3D.new()
	node.name = part
	node.set_meta("part", part)
	node.set_meta("shape", shape)
	node.set_meta("paint", material)
	node.transform = Transform3D(basis, at)
	root.add_child(node)
	return node


static func box(root: Node3D, part: String, size: Vector3, material: Material, at: Vector3, r := 0.004,
		basis := Basis.IDENTITY) -> Node3D:
	return add(root, part, rbox(size, r), material, at, basis)


static func cyl(root: Node3D, part: String, radius: float, height: float, material: Material, at: Vector3,
		basis := Basis.IDENTITY, sides := 12) -> Node3D:
	var shape := MeshArrays.Shapes.Shape.new()
	shape.cylinder(radius, radius, height, sides, 1)
	return add(root, part, shape.arrays(), material, at, basis)


## The parts added under `root` (`add`), in the order they went in.
static func _parts(root: Node3D) -> Array[Node]:
	return root.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node.has_meta("shape"))


## Leaves every part a node of its own instead of merging (a tool that
## names the parts, `tools/armor_fit`). Never set in the game.
static var keep_parts := false

## What a round striking a built piece meets, by its material: "plate" or
## "cloth" (`solids`).
static func stuff(material: Material) -> String:
	if material is StandardMaterial3D and material.has_meta("finish"):
		return "plate" if str((material.get_meta("finish") as Array)[0]) == "plate" else "cloth"
	return "plate"


## What of `mesh` a round can meet: its plates and its cloth, each as a shape
## a ray can be tried against ({"plate": TriangleMesh, "cloth": ...}). Worked
## out on the first ask from the corners `merge` kept, so nothing is ever read
## back from the renderer, a few milliseconds once for each piece of a look:
## ask ahead of the fight (`PlateWear.step`).
static func solids(mesh: Mesh) -> Dictionary:
	if mesh.has_meta("solids"):
		return mesh.get_meta("solids")
	var out := {}
	var kept: Dictionary = mesh.get_meta("corners", {})
	for kind: String in kept:
		var soup := PackedVector3Array()
		for part: Array in kept[kind]:
			var verts: PackedVector3Array = part[0]
			for i: int in part[1]:
				soup.append(verts[i])
		var shape := TriangleMesh.new()
		if shape.create_from_faces(soup):
			out[kind] = shape
	mesh.set_meta("solids", out)
	mesh.remove_meta("corners")
	return out


## A merged piece as numbers, which any thread may work out: `_hang` makes its
## meshes of them, on the game's own thread.
class Merged:
	## What goes in the one worn surface, [arrays, material] each, and that
	## surface as far as it has been worked out: [arrays, groups] (`surface`).
	var parts := []
	var worn := []
	## Whether `worn` is only the sketch of it (`_sketch`).
	var sketched := false
	var wear := WEAR_USUAL
	var soil := 0.0
	## What keeps a material of its own, and the glass: [arrays, material].
	var plain := []
	var clear := []
	## What a round can meet, by what it is made of (`solids`).
	var corners := {}


## Bakes every part under `root` into one mesh in one worn surface
## (`surface`, which says what `wear` and `soil` are), named "Gear", and lists
## the parts it was made of in the "parts" meta. Glass casts no shadow, so it
## goes in a mesh of its own ("Glass"). `solid_shapes` keeps what rays need of
## it too (`solids`). On a worker it stops short of the meshes (`prepare`).
static func merge(root: Node3D, solid_shapes := false, wear := WEAR_USUAL, soil := 0.0) -> Node3D:
	if keep_parts:
		return _apart(root)
	var groups := {}
	var order: Array[Material] = []
	var names := PackedStringArray()
	for part: Node3D in _parts(root):
		var called: String = part.get_meta("part")
		if not called in names:
			names.append(called)
		var material: Material = part.get_meta("paint")
		if not groups.has(material):
			groups[material] = []
			order.append(material)
		(groups[material] as Array).append([part.get_meta("shape"), _to_root(root, part)])
	for child in root.get_children():
		root.remove_child(child)
		child.free()
	var piece := Merged.new()
	piece.wear = wear
	piece.soil = soil
	for material in order:
		if kind_of(material) >= 0:
			piece.parts.append([_soup(groups[material], false), material])
			continue
		var st := SurfaceTool.new()
		st.create_from_arrays(_soup(groups[material], true))
		st.index()
		var glassy := material is StandardMaterial3D and _glassy(material as StandardMaterial3D)
		(piece.clear if glassy else piece.plain).append([st.commit_to_arrays(), material])
	var on_worker := OS.get_thread_caller_id() != OS.get_main_thread_id()
	if not piece.parts.is_empty():
		# A piece with a material of its own beside the worn one is rare, and
		# is worked out at once.
		piece.sketched = piece.plain.is_empty() and not on_worker
		piece.worn = _sketch(piece.parts, wear, soil) if piece.sketched else surface(piece.parts, wear, soil)
		if solid_shapes:
			var verts: PackedVector3Array = piece.worn[0][Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = piece.worn[0][Mesh.ARRAY_INDEX]
			var at := 0
			for group: Array in piece.worn[1]:
				var end := at
				while end < index.size() and index[end] < int(group[0]) + int(group[1]):
					end += 1
				(piece.corners.get_or_add(stuff(group[3]), []) as Array).append([verts, index.slice(at, end)])
				at = end
	root.set_meta("parts", names)
	root.set_meta("merged", piece)
	return root if on_worker else _hang(root)


## Gives a merged piece its meshes.
static func _hang(root: Node3D) -> Node3D:
	var piece: Merged = root.get_meta("merged")
	root.remove_meta("merged")
	var solid := ArrayMesh.new()
	if not piece.worn.is_empty():
		solid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece.worn[0], [], {}, SURFACE_FORMAT)
		solid.surface_set_material(0, worn_surface())
		solid.set_meta("groups", piece.worn[1])
	if piece.sketched:
		var job := Unfinished.new()
		job.work = surface.bind(piece.parts, piece.wear, piece.soil)
		job.mesh = weakref(solid)
		solid.set_meta("unfinished", job)
		_unfinished.append(job)
		job.task = WorkerThreadPool.add_task(func() -> void:
			job.made()
			_finish.call_deferred(job), false, "worn surface")
	for own: Array in piece.plain:
		solid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, own[0])
		solid.surface_set_material(solid.get_surface_count() - 1, own[1])
	if not piece.corners.is_empty():
		solid.set_meta("corners", piece.corners)
	var clear := ArrayMesh.new()
	for own: Array in piece.clear:
		clear.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, own[0])
		clear.surface_set_material(clear.get_surface_count() - 1, own[1])
	var worn := [] if piece.sketched or piece.worn.is_empty() else [piece.worn]
	for each: Array in [["Gear", solid, worn + piece.plain], ["Glass", clear, piece.clear]]:
		var mesh: ArrayMesh = each[1]
		if mesh.get_surface_count() == 0:
			continue
		for s in (each[2] as Array).size():
			MeshArrays.keep(mesh, s, each[2][s][0])
		var mi := MeshInstance3D.new()
		mi.name = each[0]
		mi.mesh = mesh
		if each[0] == "Glass":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	return root


## `root` with a mesh of its own for each part (`keep_parts`).
static func _apart(root: Node3D) -> Node3D:
	for part: Node3D in _parts(root):
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.get_meta("shape"))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = part.get_meta("paint")
		mi.transform = part.transform
		mi.set_meta("part", part.get_meta("part"))
		mi.set_meta("sheet", part.get_meta("sheet", false))
		part.replace_by(mi)
		part.free()
	return root


## Every triangle of `items` ([shape, where it sits] each) placed, corner after
## corner: their points and normals, and with `all` what else a material of
## its own may read (UVs, tangents, colours; none where a piece has none).
static func _soup(items: Array, all: bool) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var kinds := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]
	if all:
		kinds += [Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]
	var count := 0
	for item: Array in items:
		var source: Array = item[0]
		var at: Transform3D = item[1]
		var turn := Transform3D(at.basis, Vector3.ZERO)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for kind: int in kinds:
			arrays[kind] = source[kind]
		var index: Variant = source[Mesh.ARRAY_INDEX]
		if index != null and not (index as PackedInt32Array).is_empty():
			arrays[Mesh.ARRAY_INDEX] = index
			var one := SurfaceTool.new()
			one.create_from_arrays(arrays)
			one.deindex()
			arrays = one.commit_to_arrays()
		var size := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for kind: int in kinds:
			var per := 4 if kind == Mesh.ARRAY_TANGENT else 1
			if arrays[kind] == null:
				if out[kind] != null:
					out[kind].resize((count + size) * per)
				continue
			if out[kind] == null:
				out[kind] = arrays[kind].duplicate()
				out[kind].clear()
				out[kind].resize(count * per)
			match kind:
				Mesh.ARRAY_VERTEX:
					out[kind].append_array(at * (arrays[kind] as PackedVector3Array))
				Mesh.ARRAY_NORMAL:
					out[kind].append_array(turn * (arrays[kind] as PackedVector3Array))
				Mesh.ARRAY_TANGENT:
					out[kind].append_array(_turned(arrays[kind], at.basis))
				_:
					out[kind].append_array(arrays[kind])
		count += size
	out[Mesh.ARRAY_NORMAL] = _rounded(out[Mesh.ARRAY_NORMAL])
	return out


## Normals rounded off at the third digit: corners that share a spot and a
## normal but for the noise in its last digits then count as one
## (`SurfaceTool.index`), a tenth fewer to draw.
static func _rounded(normals: PackedVector3Array) -> PackedVector3Array:
	var image := Image.create_from_data(normals.size(), 1, false, Image.FORMAT_RGBF, normals.to_byte_array())
	image.convert(Image.FORMAT_RGBH)
	image.convert(Image.FORMAT_RGBF)
	return image.get_data().to_vector3_array()


## Tangents (four numbers each) turned with their piece.
static func _turned(tangents: PackedFloat32Array, by: Basis) -> PackedFloat32Array:
	var out := tangents.duplicate()
	for i in range(0, out.size(), 4):
		var way := by * Vector3(out[i], out[i + 1], out[i + 2])
		out[i] = way.x
		out[i + 1] = way.y
		out[i + 2] = way.z
	return out


## Where `node` sits in `root`'s space, out of the tree.
static func _to_root(root: Node3D, node: Node3D) -> Transform3D:
	var xform := node.transform
	var parent := node.get_parent()
	while parent != null and parent != root:
		if parent is Node3D:
			xform = (parent as Node3D).transform * xform
		parent = parent.get_parent()
	return xform


## True if a merged piece was built with a part named `part`.
static func has_part(root: Node, part: String) -> bool:
	return root.has_meta("parts") and part in (root.get_meta("parts") as PackedStringArray)


## Built pieces by key: their meshes and parts, so the same piece on many
## bodies shares one mesh (`cached`).
static var _built := {}


## Whether the piece for `key` has its meshes, so `cached` only copies it.
static func is_made(key: String) -> bool:
	return _built.has(key)


## Makes the meshes of the piece a worker has built for `key` (`prepare`), a
## millisecond or so each: whoever puts on many has them made a few a frame.
static func take_in(key: String) -> void:
	if not _built.has(key):
		var made := _come(key)
		if made != null:
			_take(key, made)


## Keeps the meshes and parts of `made` for `key`.
static func _take(key: String, made: Node3D) -> void:
	var meshes := []
	for child in made.get_children():
		if child is MeshInstance3D:
			meshes.append([child.name, (child as MeshInstance3D).mesh, (child as MeshInstance3D).cast_shadow])
	_built[key] = {"name": made.name, "scale": made.scale, "meshes": meshes, "parts": made.get_meta("parts", PackedStringArray())}
	made.free()


## The piece `make` builds (a merged root), built once per `key` and after
## that copied, sharing its meshes and materials.
static func cached(key: String, make: Callable) -> Node3D:
	take_in(key)
	if not _built.has(key):
		_take(key, make.call())
	var entry: Dictionary = _built[key]
	var root := Node3D.new()
	root.name = entry["name"]
	root.scale = entry["scale"]
	for m: Array in entry["meshes"]:
		var mi := MeshInstance3D.new()
		mi.name = m[0]
		mi.mesh = m[1]
		mi.cast_shadow = m[2]
		root.add_child(mi)
	root.set_meta("parts", entry["parts"])
	return root
