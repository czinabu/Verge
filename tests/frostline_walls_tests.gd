extends RefCounted
## Frostline's walls (`docs/systems/frostline.md`, "Frostline's look"): a
## continuous band of cliff pieces modelled in Blender along both walls,
## each with a box of collision leaning with its face, some lower pieces
## hung with icefalls. Without `Look` the boxes are the walls.
## The test runner finds this file by itself.

const MapScript := preload("res://worlds/frostline/map.gd")


static func run(t: Node) -> void:
	print("Frostline walls")
	_models(t)
	await _map(t)


## Every piece and every icefall curtain loads.
static func _models(t: Node) -> void:
	var map: Node3D = MapScript.new()
	var loaded := true
	for v in MapScript.BAND_LOW:
		loaded = loaded and map.call("_band_mesh", "cliff_low_%d" % v) != null
	for v in MapScript.BAND_HIGH:
		loaded = loaded and map.call("_band_mesh", "cliff_high_%d" % v) != null
	for v in MapScript.ICE_VARIANTS:
		loaded = loaded and map.call("_band_mesh", "icefall_%d" % v) != null
	t.check(loaded, "every cliff piece and icefall curtain loads")
	t.check(Look.SURFACES.has("ice"), "the glacial ice is a surface")
	map.free()


## The band lines both walls, leaves the ramps open, stands where the wall
## is, and is solid; its boxes still draw where `Look` is off.
static func _map(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	await t.frames(2)
	var band: Array = raid.map.get("_band")
	var solid := true
	var shown := true
	var on_ramp := false
	var at_wall := true
	var falls := 0
	var ramps := 0
	for piece: Dictionary in band:
		if piece["ramp"]:
			# By a ramp the ramp's ground is (most of) the solid.
			ramps += 1
			continue
		var body: Node3D = piece["body"]
		solid = solid and body is StaticBody3D and body.get_children().any(func(n: Node) -> bool: return n is CollisionShape3D)
		for child in body.get_children():
			if child is MeshInstance3D:
				shown = shown and (child as MeshInstance3D).visible
		var at: Vector3 = (piece["frame"] as Transform3D).origin
		var side: float = piece["side"]
		on_ramp = on_ramp or (not piece["upper"] and raid.map.call("_on_ramp", at.z, side))
		var past: float = (at.x - MapScript.centre(at.z)) * side - MapScript.half_width(at.z)
		var want := MapScript.BAND_HIGH_AT if piece["upper"] else MapScript.BAND_LOW_AT
		at_wall = at_wall and absf(past - want) < 1.5
		if piece["icefall"]:
			falls += 1
	t.check(band.size() > 120, "both walls are lined with cliff pieces (%d)" % band.size())
	t.check(solid, "every piece is solid")
	t.check(not on_ramp, "the low band leaves the ramps open")
	t.check(ramps > 4, "and runs on, lower, under the ramps' open edges (%d)" % ramps)
	t.check(at_wall, "every piece stands on its wall's line")
	t.check(falls == MapScript.ICEFALLS, "%d pieces are icefalls" % falls)
	t.check(shown, "and without the dressing its box is what you see")
	# Its face faces the valley.
	var piece: Dictionary = band[0]
	var face := -(piece["frame"] as Transform3D).basis.z
	t.check(signf(face.x) == -float(piece["side"]), "a piece's face looks into the valley")
	raid.queue_free()
	await t.frames(2)
