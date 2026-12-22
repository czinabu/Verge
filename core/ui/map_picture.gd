class_name MapPicture
extends RefCounted
## The ground of a running world seen from straight above, as one picture
## the watch map and the visor's minimap both draw from (Caleb's ask: maps
## you can read). Lines of light like every hologram: the ground shaded by
## its height and slope, and anything solid standing over it (walls,
## buildings, wrecks: boxes on `Actor.LAYER_WORLD`) filled in brighter.
## North up: the picture's x runs east (world +x) and its y south (world +z).
##
## View only. Built once per map the first time it is asked for, from what
## every client already has (the map's collision and `ground_height`), and
## shared after; headless it is never built (`of` returns {}). It names no
## world.

## The picture's side in pixels.
const PIXELS := 512
## The heights are sampled on a coarser grid, then smoothed up to `PIXELS`.
const HEIGHT_SAMPLES := 160
## A solid counts as standing over the ground (a wall, not a kerb) from this
## many metres up.
const STANDS_FROM := 1.2
## The bounds of the solids are only trusted inside this many metres from
## the map's middle (a far-off backdrop box never stretches the picture).
const REACH := 2500.0
## A hull or mesh wider than this many metres is ground or a whole level,
## not something standing on it, and is left off.
const PIECE_MOST := 60.0
## The colours: low ground, high ground and solids.
const LOW := Color(0.02, 0.1, 0.13, 0.55)
const HIGH := Color(0.2, 0.55, 0.62, 0.75)
const SOLID := Color(0.55, 0.95, 1.0, 0.95)

static var _cache := {}


## The picture of `p_raid`'s map: {"texture": ImageTexture, "origin":
## Vector2 (the world x, z of its top left corner), "size": float (metres
## across), "heights": ImageTexture (the ground's height alone, from 0 to 1,
## for the watch's carved map) and "tall": float (metres that 0 to 1 spans)},
## or {} headless or with no map.
static func of(p_raid: Raid) -> Dictionary:
	if p_raid == null or p_raid.map == null or not is_instance_valid(p_raid.map):
		return {}
	if DisplayServer.get_name() == "headless":
		return {}
	var key := p_raid.map.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	for old: int in _cache.keys():
		if not is_instance_id_valid(old):
			_cache.erase(old)
	var built := build(p_raid.map)
	_cache[key] = built
	return built


## Where on the picture `at` (world x, z) is, from 0 to 1 each way.
static func uv(picture: Dictionary, at: Vector2) -> Vector2:
	return (at - (picture.origin as Vector2)) / maxf(float(picture.size), 1.0)


## Builds the picture of `map` (see `of`).
static func build(map: Node3D) -> Dictionary:
	var solids := _solids(map)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corners: PackedVector2Array in solids:
		for c in corners:
			lo = lo.min(c)
			hi = hi.max(c)
	var terrain: Variant = map.get("terrain")
	if terrain is Terrain and is_instance_valid(terrain):
		var half := (terrain as Terrain).extent() * 0.5
		var mid := Vector2((terrain as Terrain).global_position.x, (terrain as Terrain).global_position.z)
		lo = lo.min(mid - Vector2(half, half))
		hi = hi.max(mid + Vector2(half, half))
	if not lo.is_finite() or not hi.is_finite():
		lo = Vector2(-200, -200)
		hi = Vector2(200, 200)
	var size := maxf(maxf(hi.x - lo.x, hi.y - lo.y), 50.0) * 1.04
	var origin := (lo + hi) * 0.5 - Vector2(size, size) * 0.5
	var image := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	var ground := _shade_ground(image, map, origin, size)
	var per_pixel := size / PIXELS
	for corners: PackedVector2Array in solids:
		var pix := PackedVector2Array()
		for c in corners:
			pix.append((c - origin) / per_pixel)
		_fill(image, pix, SOLID)
	# A clear rim, so past the world's edge the maps show nothing rather
	# than the edge smeared outwards.
	for i in PIXELS:
		for edge: Vector2i in [Vector2i(i, 0), Vector2i(i, PIXELS - 1), Vector2i(0, i), Vector2i(PIXELS - 1, i)]:
			image.set_pixelv(edge, Color(0, 0, 0, 0))
	return {"texture": ImageTexture.create_from_image(image), "origin": origin, "size": size,
			"heights": ground.heights, "tall": ground.tall}


## The ground by its height (low dark, high bright) and lit from the north
## west, so hills and gullies read. Returns the picture's "heights" and
## "tall" (see `of`).
static func _shade_ground(image: Image, map: Node3D, origin: Vector2, size: float) -> Dictionary:
	var n := HEIGHT_SAMPLES
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var low := INF
	var high := -INF
	var has_ground := map.has_method("ground_height")
	for row in n:
		for col in n:
			var at := origin + Vector2(col + 0.5, row + 0.5) / n * size
			var h := float(map.call("ground_height", at.x, at.y)) if has_ground else 0.0
			heights[row * n + col] = h
			low = minf(low, h)
			high = maxf(high, h)
	var span := maxf(high - low, 1.0)
	var step := size / n
	var small := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for row in n:
		for col in n:
			var h := heights[row * n + col]
			var east := heights[row * n + mini(col + 1, n - 1)] - heights[row * n + maxi(col - 1, 0)]
			var south := heights[mini(row + 1, n - 1) * n + col] - heights[maxi(row - 1, 0) * n + col]
			var light := clampf(0.5 - (east + south) / (4.0 * step) * 0.8, 0.0, 1.0)
			var c := LOW.lerp(HIGH, clampf((h - low) / span * 0.7 + light * 0.3, 0.0, 1.0))
			small.set_pixel(col, row, c)
	small.resize(image.get_width(), image.get_height(), Image.INTERPOLATE_BILINEAR)
	image.blit_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), Vector2i.ZERO)
	var lie := PackedFloat32Array()
	lie.resize(n * n)
	for i in heights.size():
		lie[i] = (heights[i] - low) / span
	var shape := Image.create_from_data(n, n, false, Image.FORMAT_RF, lie.to_byte_array())
	# Half floats: every graphics card can blend between their pixels.
	shape.convert(Image.FORMAT_RH)
	return {"heights": ImageTexture.create_from_image(shape), "tall": span}


## Every solid box on the world layer that stands over the ground, as its
## footprint's four corners (world x, z).
static func _solids(map: Node3D) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var has_ground := map.has_method("ground_height")
	var middle := Vector2(map.global_position.x, map.global_position.z)
	for node in map.find_children("*", "CollisionShape3D", true, false):
		var shape := node as CollisionShape3D
		var body := shape.get_parent() as StaticBody3D
		if body == null or shape.disabled or (body.collision_layer & Actor.LAYER_WORLD) == 0:
			continue
		var bounds := _local_bounds(shape.shape)
		if bounds.size == Vector3.ZERO:
			continue
		var xf := shape.global_transform * Transform3D(Basis(), bounds.get_center())
		var half := bounds.size * 0.5
		var top := -INF
		var corners := PackedVector2Array()
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var c := xf * Vector3(half.x * sx, half.y * sy, half.z * sz)
					top = maxf(top, c.y)
					if sy < 0.0:
						corners.append(Vector2(c.x, c.z))
		var centre := xf.origin
		if Vector2(centre.x, centre.z).distance_to(middle) > REACH:
			continue
		var ground := float(map.call("ground_height", centre.x, centre.z)) if has_ground else 0.0
		if top - ground < STANDS_FROM:
			continue
		# Corners in turn round the box: (-,-), (-,+), (+,+), (+,-).
		out.append(PackedVector2Array([corners[0], corners[1], corners[3], corners[2]]))
	return out


## The box round a collision shape in its own space: boxes, cylinders,
## capsules and spheres as they are, a hull or mesh by its points, at most
## `PIECE_MOST` across (a whole level's mesh is not one building). Empty
## for anything else.
static func _local_bounds(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		return AABB(-size * 0.5, size)
	if shape is CylinderShape3D:
		var c := shape as CylinderShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is CapsuleShape3D:
		var c := shape as CapsuleShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	var points := PackedVector3Array()
	if shape is ConvexPolygonShape3D:
		points = (shape as ConvexPolygonShape3D).points
	elif shape is ConcavePolygonShape3D:
		points = (shape as ConcavePolygonShape3D).get_faces()
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	if maxf(box.size.x, box.size.z) > PIECE_MOST:
		return AABB()
	return box


## Fills a convex four-sided `quad` (in pixels) on `image`.
static func _fill(image: Image, quad: PackedVector2Array, color: Color) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in quad:
		lo = lo.min(c)
		hi = hi.max(c)
	var x0 := clampi(floori(lo.x), 0, image.get_width() - 1)
	var x1 := clampi(ceili(hi.x), 0, image.get_width() - 1)
	var y0 := clampi(floori(lo.y), 0, image.get_height() - 1)
	var y1 := clampi(ceili(hi.y), 0, image.get_height() - 1)
	if hi.x - lo.x < 1.5 or hi.y - lo.y < 1.5:
		# Thinner than a pixel: still marked, so a thin wall shows.
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				image.set_pixel(x, y, color)
		return
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var inside := true
			var sign_seen := 0.0
			for i in 4:
				var a := quad[i]
				var b := quad[(i + 1) % 4]
				var cross := (b - a).cross(p - a)
				if absf(cross) < 0.0001:
					continue
				if sign_seen == 0.0:
					sign_seen = signf(cross)
				elif signf(cross) != sign_seen:
					inside = false
					break
			if inside:
				image.set_pixel(x, y, color)
