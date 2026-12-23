extends RefCounted
## The Concourse's light (`worlds/plaza/plaza_lights.gd`): that it stays as
## cheap as it was made to be and reaches the floor. Check the look with
## `visual_check.tscn -- <dir> --concourse-walk-only`.

const LIGHTS := preload("res://worlds/plaza/plaza_lights.gd")


static func run(t: Node) -> void:
	print("Concourse lights")
	_test_bridge(t)
	await _test_map(t)


## A skybridge's downlights: one light for the pair, straight down, reaching
## the floor, and beams that end there, all in one draw.
static func _test_bridge(t: Node) -> void:
	var lights := LIGHTS.new()
	t.check(lights.beams_mesh() == null, "no lamps make no beams")
	var art := Node3D.new()
	t.add_child(art)
	lights.bridge(art, Vector3(0, 11, -100), Basis(Vector3.UP, 0.7))
	lights.bridge(art, Vector3(80, 11, 0), Basis.IDENTITY)
	var spots := art.find_children("*", "SpotLight3D", true, false)
	t.check(spots.size() == 2, "a skybridge's pair of lamps shares one light")
	for spot: SpotLight3D in spots:
		t.check((-spot.global_basis.z).y < -0.99 and spot.spot_range > 11.0, "which shines straight down as far as the floor")
	var mesh := lights.beams_mesh()
	t.check(mesh != null and mesh.get_surface_count() == 1, "every beam is one draw")
	var foot := mesh.get_aabb().position.y
	t.check(foot > 0.0 and foot < 0.6, "and stops just over the floor (%.2f m)" % foot)
	art.queue_free()


## On the map itself: no shadows, everything fading out far off, and the
## glows and beams one draw each.
static func _test_map(t: Node) -> void:
	var was_on: bool = Look.enabled
	Look.enabled = true
	var map: Node3D = Worlds.social_world().create_map()
	t.add_child(map)
	await t.frames(3)
	var shadowed := 0
	for light: Light3D in map.find_children("*", "OmniLight3D", true, false) + map.find_children("*", "SpotLight3D", true, false):
		if light.shadow_enabled:
			shadowed += 1
	t.check(shadowed == 0, "no lamp in the Concourse casts a shadow (%d do)" % shadowed)
	t.check(map.find_children("LampGlow", "MultiMeshInstance3D", true, false).size() == 1, "its lamps' glows are one draw")
	t.check(map.find_children("LampBeams", "MeshInstance3D", true, false).size() == 1, "and its beams another")
	map.queue_free()
	Look.enabled = was_on
	await t.frames(2)
