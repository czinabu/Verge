extends RefCounted
## Ashfront's light along the way in (`worlds/ashfront/lights.gd`): what
## could go wrong with it without a picture showing it. Check the look with
## `visual_check.tscn -- <dir> --ash-walk-only`.

const LIGHTS := preload("res://worlds/ashfront/lights.gd")


static func run(t: Node) -> void:
	_test_gate(t)
	_test_beams(t)
	_test_smoulders(t)
	_test_blown_ash(t)


## The gate's floodlights cost no shadow, fade out far off and shine down
## the way through it, one a face.
static func _test_gate(t: Node) -> void:
	var lights := LIGHTS.new()
	var art := Node3D.new()
	t.add_child(art)
	var turn := Basis(Vector3.UP, 0.7)
	lights.gate(art, Vector3(0, 6, 0), turn)
	var spots := art.find_children("*", "SpotLight3D", true, false)
	t.check(spots.size() == 2, "a gate has one floodlight for the field and one for the yard")
	var ways := 0.0
	for spot: SpotLight3D in spots:
		t.check(not spot.shadow_enabled and spot.distance_fade_enabled, "a floodlight casts no shadow and fades out far off")
		var aim := -spot.global_basis.z
		t.check(aim.y < -0.5, "and lights the ground")
		ways += aim.dot(turn.z)
	t.check(absf(ways) < 0.01, "one each way through the gate")
	t.check(lights.beams.size() == 4 and lights.glows.size() == 4, "with a beam and a glow a lamp")
	art.queue_free()


## However many lamps, their beams are one mesh in one surface, each cone
## starting at its lamp and reaching its foot.
static func _test_beams(t: Node) -> void:
	var lights := LIGHTS.new()
	t.check(lights.beams_mesh() == null, "no lamps make no beams")
	lights.street_lamp(Vector3(0, 5, 0), 5.0)
	lights.street_lamp(Vector3(20, 5, 0), 5.0)
	var mesh := lights.beams_mesh()
	t.check(mesh != null and mesh.get_surface_count() == 1, "every beam is one draw")
	var box := mesh.get_aabb()
	t.check(absf(box.position.y) < 0.05 and absf(box.end.y - 5.0) < 0.05,
			"a street lamp's beam runs from the lamp to the ground (%s)" % box)


static func _test_smoulders(t: Node) -> void:
	var wrecks := [
		{"at": Vector3(5, 0, 0), "burning": false},
		{"at": Vector3(40, 0, 0), "burning": true},
		{"at": Vector3(60, 0, 0), "burning": false},
		{"at": Vector3(70, 0, 0), "burning": false},
	]
	var gates := PackedVector2Array([Vector2.ZERO, Vector2(0, 1), Vector2(900, 0)])
	var found := LIGHTS.smoulders(gates, wrecks)
	t.check(found.size() == 1 and found[0] == 2,
			"a gate's nearest wreck that is neither on it nor already burning smoulders, once")


## The blown ash is the ground's own ash: warm grey, never pale as snow.
static func _test_blown_ash(t: Node) -> void:
	var look: Dictionary = PlanetTypes.get_type("ashland").ground
	var ash: Color = look["blown_color"]
	t.check(float(look["blown"]) > 0.0 and ash.v < 0.45 and ash.r > ash.g and ash.g > ash.b,
			"blown ash is a warm mid-grey, never snow (%s)" % ash)
