extends RefCounted
## The Concourse's flying cars: the car's mesh (`worlds/plaza/skycar.gd`) is
## whole and light, their roads (`sky_lanes.gd`) keep out of the towers and
## the skyways and off the deck, and no car runs through another.

const MEGACITY := preload("res://worlds/plaza/megacity.gd")
const PLAZA := preload("res://worlds/plaza/map.gd")
const SKYCAR := preload("res://worlds/plaza/skycar.gd")
const SKYCRAFT := preload("res://worlds/plaza/skycraft.gd")
const SKY_LANES := preload("res://worlds/plaza/sky_lanes.gd")
const SKYSCRAPER_TESTS := preload("res://tests/skyscraper_tests.gd")


static func run(t: Node) -> void:
	print("Sky traffic")
	var car := MeshArrays.mesh_of(SKYCAR.new().build())
	var far := MeshArrays.mesh_of(SKYCAR.new().build(true))
	t.check(SKYSCRAPER_TESTS._tris(car) < 3500 and SKYSCRAPER_TESTS._tris(far) < 500 and car.get_surface_count() == 1,
			"a flying car is one draw of few triangles (%d, far off %d)" % [SKYSCRAPER_TESTS._tris(car), SKYSCRAPER_TESTS._tris(far)])
	t.check(SKYSCRAPER_TESTS._inside_out(car) + SKYSCRAPER_TESTS._inside_out(far) == 0, "none of its faces is inside out")
	var box := car.get_aabb()
	t.check(box.size.x < 3.0 and box.size.y < 1.8 and box.size.z > 4.5 and box.size.z < 5.6, "it is the size of a car (%s)" % box.size)

	for kind: int in SKYCRAFT.CRAFT:
		var craft := MeshArrays.mesh_of(SKYCRAFT.new(kind).build())
		var plain := MeshArrays.mesh_of(SKYCRAFT.new(kind).build(true))
		t.check(SKYSCRAPER_TESTS._tris(craft) < 4500 and SKYSCRAPER_TESTS._tris(plain) < 900 and SKYSCRAPER_TESTS._inside_out(craft) + SKYSCRAPER_TESTS._inside_out(plain) == 0,
				"%s is as light and as whole (%d, far off %d)" % [MEGACITY.CRAFT_NAMES[kind], SKYSCRAPER_TESTS._tris(craft), SKYSCRAPER_TESTS._tris(plain)])
		t.check(absf(craft.get_aabb().size.z - SKYCRAFT.CRAFT[kind].length) < 0.6 and craft.get_aabb().size.x < 5.0,
				"it is as long as its room in a lane is reckoned by (%s)" % craft.get_aabb().size)

	# The whole city, its roads worked out against its own towers.
	var near: Array = []
	for i in PLAZA.TOWER_HEIGHTS.size():
		near.append([MEGACITY._at(PLAZA.TOWER_RING, 360.0 * (i + 0.5) / PLAZA.TOWER_HEIGHTS.size()), PLAZA.TOWER_HEIGHTS[i]])
	var city: Node3D = MEGACITY.new(PLAZA.LAYOUT_SEED + 1, PLAZA.RADIUS)
	t.add_child(city)
	await city.build(near)
	var worst := INF
	var through := 0
	var inside := INF
	var sharpest := INF
	# The last road is the monorail's beam.
	for road: PackedVector3Array in city.roads.slice(0, MEGACITY.LANES.size()):
		for i in road.size():
			var p := road[i]
			var q := road[(i + 1) % road.size()]
			inside = minf(inside, Vector2(p.x, p.z).length())
			for solid: Array in city._solids:
				if solid[2] > p.y - 4.0:
					worst = minf(worst, Vector2(p.x - solid[0].x, p.z - solid[0].z).length() - solid[1])
			for span: Array in city._spans:
				if absf(span[0].y - p.y) < 6.0 and Geometry2D.segment_intersects_segment(Vector2(p.x, p.z), Vector2(q.x, q.z),
						Vector2(span[0].x, span[0].z), Vector2(span[1].x, span[1].z)) != null:
					through += 1
		sharpest = minf(sharpest, SKY_LANES.tightest(road))
	t.check(worst > 13.0, "the roads clear every tower by more than a car's reach (%.1f m)" % worst)
	t.check(through == 0, "none runs through a skyway (%d)" % through)
	t.check(inside > 252.0, "none comes over the deck (%.0f m out)" % inside)
	t.check(sharpest > 40.0, "no bend is too tight to fly (%.0f m)" % sharpest)

	var close := INF
	var laps := 0.0
	for row in city.cars.size():
		var loop := SKY_LANES.length(city.roads[row])
		var streams := {}
		for one: Array in city.cars[row]:
			var key := [one[0].x, one[1].a]
			if not streams.has(key):
				streams[key] = []
			streams[key].append([one[1].g, SKY_LANES.LONGER[one[2]]])
			laps = maxf(laps, absf(fposmod(one[0].z * SKY_LANES.HOUR / loop + 0.5, 1.0) - 0.5))
		for key: Array in streams:
			var at: Array = streams[key]
			at.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			for i in at.size():
				close = minf(close, fposmod(at[(i + 1) % at.size()][0] - at[i][0], loop) - (at[(i + 1) % at.size()][1] + at[i][1]) * 0.5)
	# Two that close up on each other by all the shader's surge still clear.
	t.check(close > 5.6 + 4.4, "cars in a stream keep their distance (%.1f m)" % close)
	t.check(laps < 0.02, "every road is lapped a whole number of times an hour, so the clock's turn never shows (%.3f)" % laps)
	city.queue_free()
	await t.frames(2)
