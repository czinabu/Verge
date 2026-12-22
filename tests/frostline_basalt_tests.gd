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
	t.check(ResourceLoader.exists(MapScript.HUT_MODEL), "the landmark hut's model is there")
	map.free()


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
