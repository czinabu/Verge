extends RefCounted
## `--traffic-only`: the Concourse's flying cars in their lanes, judged where
## they are looked at from: over the deck's rail, close beside one, behind
## it in the stream, overhead and across the plaza. The clock is held for
## each picture, so a later capture shoots the same moment. Drawn on "High".
## `--views a,b` shoots only those; `--film <seconds>` saves frames (30 a
## second) of the views named instead, to be put together with ffmpeg.

const GameSettings := preload("res://core/settings/game_settings.gd")
const MEGACITY := preload("res://worlds/plaza/megacity.gd")
const SKY_LANES := preload("res://worlds/plaza/sky_lanes.gd")
const VIEWS := ["01_over_rail", "02_rail_zoom", "03_beside", "04_behind", "05_stream", "06_overhead", "07_plaza"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	if is_instance_valid(raid.player):
		raid.player.visible = false
	var camera := Camera3D.new()
	camera.far = MEGACITY.VIEW_FAR
	raid.add_child(camera)
	camera.make_current()
	var trains: Node = null
	while trains == null:
		await v._settle(1)
		trains = raid.map.find_child("Trains", true, false)
	var city: Node3D = trains.get_parent()
	# The shaders' clock is put in hand.
	var clocks: Array[ShaderMaterial] = []
	for title: String in ["Cars", "CarsFar", "CarsGlow", "Trains"]:
		var mat: ShaderMaterial = city.get_node(title).material_override
		var held := Shader.new()
		held.code = mat.shader.code.replace("TIME", "clock").replace("\nvoid vertex()", "\nuniform float clock = 0.0;\nvoid vertex()")
		mat.shader = held
		clocks.append(mat)
	var film := 0.0
	var at_film := args.find("--film")
	if at_film >= 0 and at_film + 1 < args.size():
		film = float(args[at_film + 1])
	var only := PackedStringArray(VIEWS)
	var at_views := args.find("--views")
	if at_views >= 0 and at_views + 1 < args.size():
		only = args[at_views + 1].split(",")
	await v._settle(20)
	for view in only:
		var row := 1 if view == "06_overhead" else 0
		# Whoever is next past the place looked at, going right to left.
		var found := _next_past(city, row, 14.0)
		var frames := maxi(1, int(film * 30.0))
		for frame in frames:
			var clock: float = found[1] + (frame - frames / 2) / 30.0
			for mat in clocks:
				mat.set_shader_parameter("clock", clock)
			_aim(camera, view, SKY_LANES.place(city.roads[row], found[0], found[1] if view in ["01_over_rail", "05_stream", "07_plaza"] else clock))
			await v._settle(5 if frame == 0 else 1)
			await v._shot(out_dir.path_join("traffic_%s%s.png" % [view, "_%04d" % frame if film > 0.0 else ""]))
		print("  %s: %d draw calls, %d primitives" % [view,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	raid.queue_free()
	await v._settle(2)


## The first car on road `row` to come past `bearing` after a minute, and when.
static func _next_past(city: Node3D, row: int, bearing: float) -> Array:
	var road: PackedVector3Array = city.roads[row]
	var loop := SKY_LANES.length(road)
	var there := 0
	var aim := MEGACITY._at(1.0, bearing)
	for i in road.size():
		if (road[i] * Vector3(1, 0, 1)).normalized().dot(aim) > (road[there] * Vector3(1, 0, 1)).normalized().dot(aim):
			there = i
	var best: Array = [null, INF]
	for car: Array in city.cars[row]:
		var gap: float = (there * loop / road.size() - car[1].g) * car[1].a
		var when: float = 60.0 + fposmod(gap - 60.0 * car[0].z, loop) / car[0].z
		if when < best[1] and (row > 0 or car[1].a < 0.0):
			best = [car, when]
	return best


## `car`: its place, -Z ahead of it.
static func _aim(camera: Camera3D, view: String, car: Transform3D) -> void:
	var eye := MEGACITY._at(240.6, 12.0) + Vector3(0, 2.0, 0)
	camera.fov = 75.0
	match view:
		"01_over_rail":
			camera.look_at_from_position(eye, car.origin)
		"02_rail_zoom":
			camera.fov = 24.0
			camera.look_at_from_position(eye, car.origin)
		"03_beside":
			camera.fov = 50.0
			camera.look_at_from_position(car * Vector3(4.5, 1.6, -5.5), car.origin)
		"04_behind":
			camera.fov = 60.0
			camera.look_at_from_position(car * Vector3(2.2, 2.2, 8.5), car * Vector3(0, 0.3, -8))
		"05_stream":
			camera.fov = 60.0
			camera.look_at_from_position(MEGACITY._at(243.5, 12.0) + Vector3(0, 1.6, 0), MEGACITY._at(276.0, 34.0) + Vector3(0, -20, 0))
		"06_overhead":
			camera.fov = 25.0
			camera.look_at_from_position(eye, car.origin)
		_:
			camera.look_at_from_position(Vector3(4.5, 1.7, -58), MEGACITY._at(345.0, 12.0) + Vector3(0, 120, 0))
