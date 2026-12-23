extends RefCounted
## The Frostline pilot stretch's shattered basalt (`docs/systems/frostline.md`,
## "Shattered basalt"): columns in place of the layered band, a solid crest
## over the rims, heaps you can step up, and the landmark hut's lamp held out
## over the shelf's edge. The layout under it is unchanged.
## The test runner finds this file by itself.

const MapScript := preload("res://worlds/frostline/map.gd")


static func run(t: Node) -> void:
	print("Frostline basalt")
	_models(t)
	await _map(t)


static func _models(t: Node) -> void:
	var map: Node3D = MapScript.new()
	var names: Array[String] = []
	for v in MapScript.BAND_LOW:
		names.append("basalt_low_%d" % v)
	for v in MapScript.BAND_HIGH:
		names.append("basalt_high_%d" % v)
	for v in MapScript.CREST_TOPS.size():
		names.append("basalt_crest_%d" % v)
	for v in MapScript.TALUS:
		names.append("talus_%d" % v)
	for v in MapScript.STONES:
		names.append("stones_%d" % v)
	var missing := names.filter(func(n: String) -> bool: return map.call("_band_mesh", n) == null)
	t.check(missing.is_empty(), "every basalt piece loads (%s missing)" % [missing])
	# The crest's solid follows the model: basalt.py holds the same numbers.
	# Its columns' face is measured in each quarter of a piece (a fallen
	# column leaning in the lowest one stands a little over it).
	var in_step := true
	var quarter := MapScript.BAND_STEP / 4.0
	for v in MapScript.CREST_TOPS.size():
		var tall := [0.0, 0.0, 0.0, 0.0]
		for p: Vector3 in (map.call("_band_mesh", "basalt_crest_%d" % v) as Mesh).get_faces():
			var k := int(floorf(p.x / quarter + 2.0))
			if k >= 0 and k < 4 and p.z < MapScript.BAND_LEAN * p.y + 4.0:
				tall[k] = maxf(tall[k], p.y)
		for k in 4:
			var over: float = tall[k] - float(MapScript.CREST_TOPS[v][k])
			in_step = in_step and over > -3.0 and over < 7.5
	t.check(in_step, "the crest's solid is as tall as its columns, quarter by quarter")
	# Stones have no collision, so none may be higher than a step.
	var low := true
	for v in MapScript.STONES:
		low = low and (map.call("_band_mesh", "stones_%d" % v) as Mesh).get_aabb().end.y < 0.5
	t.check(low, "the loose stones are no higher than a step")
	_hut_models(t)
	map.free()


## Every hut's model fits its solid boxes (`_add_hut`): no more than a hand's
## breadth past the walls, as tall as they are, and the way in clear.
static func _hut_models(t: Node) -> void:
	for made: Array in [[MapScript.HUT_MODEL, 3.4], [MapScript.HUT_PLAIN_MODEL, 3.4], [MapScript.HUT_POST_MODEL, 4.2]]:
		var file := String(made[0]).get_file()
		var height: float = made[1]
		var scene := load(made[0]) as PackedScene
		t.check(scene != null, "%s is there" % file)
		if scene == null:
			continue
		var model := scene.instantiate() as Node3D
		var fits := true
		var clear := true
		var roof := 0.0
		for found in model.find_children("*", "MeshInstance3D", true, false):
			var shape := found as MeshInstance3D
			var faces := shape.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				var mid := shape.transform * ((faces[i] + faces[i + 1] + faces[i + 2]) / 3.0)
				if mid.y < height:
					fits = fits and (absf(mid.x) < 3.6 and mid.z > -3.1 and mid.z < 3.1 or mid.z > 3.1 and mid.y > 3.4)
				if absf(mid.x) < 1.5 and mid.z < 3.0 and mid.z > -2.0 and mid.y < height + 0.3 and mid.y > height - 0.05:
					roof = maxf(roof, mid.y)
				if absf(mid.x) < 2.4 and mid.z > -1.3 and mid.y > 0.15 and mid.y < height - 0.45:
					clear = false
		t.check(fits and roof > height - 0.05, "%s sits over its walls, %.1f m tall" % [file, height])
		t.check(clear, "%s leaves the way in and the floor clear" % file)
		model.free()


static func _map(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	await t.frames(3)
	var map: Node3D = raid.map
	var space := map.get_world_3d().direct_space_state
	var crest: Array = map.get("_crest")
	var stops := true
	for piece: Dictionary in crest:
		var frame: Transform3D = piece["frame"]
		var from := frame * Vector3(0.0, 6.0, -8.0)
		var ray := PhysicsRayQueryParameters3D.create(from, frame * Vector3(0.0, 6.0, 4.0), Actor.LAYER_WORLD)
		stops = stops and not space.intersect_ray(ray).is_empty()
	t.check(crest.size() > 20 and stops, "the crest over both rims is solid (%d pieces)" % crest.size())
	var heaps: Array = map.get("_talus")
	var clear := true
	var steps := true
	for heap: Transform3D in heaps:
		var side := signf(heap.origin.x - MapScript.centre(heap.origin.z))
		clear = clear and not map.call("_on_ramp", heap.origin.z, side) and MapScript.in_basalt(heap.origin.z)
		var over := heap * Vector3(0.0, 6.0, -1.2)
		var ray := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 8.0, Actor.LAYER_WORLD)
		var hit := space.intersect_ray(ray)
		steps = steps and not hit.is_empty() and (hit["normal"] as Vector3).y > 0.8
	t.check(heaps.size() > 6 and clear, "fallen rock heaps lie clear of the ramps (%d)" % heaps.size())
	t.check(steps, "and are slopes you can walk up")
	var huts: Array = map.get("_huts")
	var open := huts.size() == MapScript.HUTS.size() + MapScript.POSTS.size()
	for built: Dictionary in huts:
		for rock: Dictionary in map.get("_rocks"):
			var off: Vector3 = (rock["body"] as Node3D).global_position - (built["at"] as Vector3)
			open = open and Vector2(off.x, off.z).length() >= MapScript.HUT_CLEAR
	t.check(open, "no cover rock stands in a heater hut or its way in (%d huts)" % huts.size())
	# The landmark: its lamp hangs past the shelf's edge, in sight of the floor.
	var hut: Dictionary = MapScript.HUTS[0]
	var at := MapScript.shelf_point(hut["z"], hut["side"])
	var node: Node3D
	for built: Dictionary in map.get("_huts"):
		if built["landmark"]:
			node = built["node"]
	t.check(node != null and Vector2(node.position.x, node.position.z).distance_to(at) < 0.1, "the landmark is the first heater hut, where it was")
	var lamp: Vector3 = node.global_transform * (MapScript.HUT_ARM[2][1] as Vector3)
	var z: float = hut["z"]
	var seen := true
	for off: float in [20.0, -22.0, -60.0]:
		var eye := Vector3(MapScript.centre(z) + off, 0.0, z + 25.0)
		eye.y = float(map.call("ground_height", eye.x, eye.z)) + 1.7
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, lamp, Actor.LAYER_WORLD))
		seen = seen and not hit.is_empty() and (hit["position"] as Vector3).distance_to(lamp) < 1.5
	t.check(seen, "its lamp is in sight from the valley floor")
	raid.queue_free()
	await t.frames(2)
