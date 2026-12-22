extends RefCounted
## Frostline's storm sky and lamp light (`docs/systems/frostline.md`, "Storm
## Break"): what could go wrong with it without a picture showing it. Check
## the look with `visual_check.tscn -- <dir> --frost-walk-only`.

const MapScript := preload("res://worlds/frostline/map.gd")


static func run(t: Node) -> void:
	print("Frostline light")
	_sky(t)
	await _lamps(t)


## The glacier's sky is storm cloud with its one break up the valley, and
## no other planet's sky changed.
static func _sky(t: Node) -> void:
	var sky: Dictionary = PlanetTypes.get_type("glacier").sky
	t.check(float(sky.get("cloud_heap", 0.0)) > 0.0 and float(sky.get("cloud_gap", 0.0)) > 0.0,
			"the glacier has storm cloud with a break in it")
	var way: Vector3 = sky["cloud_gap_dir"]
	t.check(way.z < 0.0 and absf(way.x) < 0.2 and way.y > 0.15,
			"the break lies up the valley, over the far cliffs")
	for id in PlanetTypes.ids():
		if id != "glacier":
			t.check(not PlanetTypes.get_type(id).sky.has("cloud_heap"), "%s keeps its own clouds" % id)
	var calm: Dictionary = PlanetTypes.get_type("glacier").calm
	var storm: Dictionary = PlanetTypes.get_type("glacier").storm
	t.check(float(calm["haze_height"]) < 0.3 and float(storm["haze_height"]) > 0.9,
			"the break shows on a calm day and a whiteout closes it")


## Every lamp that lies on the ice is a real one, at its head, and the ice's
## shader has room for them all.
static func _lamps(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	await t.frames(2)
	var lamps: PackedVector4Array = raid.map.call("ice_lamps")
	t.check(lamps.size() == MapScript.BEACONS.size() + 1, "every beacon and the landmark hut light the ice")
	t.check(lamps.size() <= 8, "and the ice's shader has room for them (`LAMPS`)")
	var on_masts := true
	for n in MapScript.BEACONS.size():
		var lamp := Vector3(lamps[n].x, lamps[n].y, lamps[n].z)
		var found := false
		for beacon: Node3D in t.get_tree().get_nodes_in_group("beacon"):
			var up := lamp - beacon.global_position
			found = found or (Vector2(up.x, up.z).length() < 0.1 and up.y > 4.0)
		on_masts = on_masts and found
	t.check(on_masts, "each at the head of its own mast")
	raid.queue_free()
	await t.frames(1)
