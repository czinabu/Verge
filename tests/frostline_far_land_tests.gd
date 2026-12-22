extends RefCounted
## Frostline's far land joins its map (`far_land`, `PlanetTerrain.meet`): the
## mountains past the edge start on the map's own ground all round, so none
## hang in the sky over the low river mouth.
## The test runner finds this file by itself.

const MapScript := preload("res://worlds/frostline/map.gd")
## How far over the map's edge the land may stand within `NEAR` metres of it.
const NEAR := 20.0
const STEP_UP := 8.0


static func run(t: Node) -> void:
	print("Frostline far land")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	var map := raid.map as MapScript
	var terrain: Terrain = map.terrain
	var half := terrain.extent() * 0.5
	var land: PlanetTerrain = map.far_land()

	var worst := 0.0
	for i in 161:
		var along := lerpf(-half, half, i / 160.0)
		for at: Vector2 in [Vector2(along, half), Vector2(along, -half), Vector2(half, along), Vector2(-half, along)]:
			worst = maxf(worst, absf(land.height_at(at.x, at.y) - terrain.height_at(at.x, at.y)))
	t.check(worst < 0.01, "the far land starts at the map's own edge all round (%.2f m off)" % worst)

	# The ring as drawn: samples metres apart, so the joint is checked on it too.
	var ring: MeshInstance3D = await Planet.horizon(map.planet, land, half)
	var verts: PackedVector3Array = ring.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var over := -INF
	var inside := 0
	for p in verts:
		var past := maxf(absf(p.x), absf(p.z)) - half
		var up := p.y - terrain.height_at(p.x, p.z)
		if past < 0.0:
			inside += int(up > 0.0)
		elif past < NEAR:
			over = maxf(over, up)
	t.check(over < STEP_UP, "no mountain hangs over the map's edge (%.1f m up at most)" % over)
	t.check(inside == 0, "and none of it stands over the map's own ground (%d points)" % inside)
	ring.free()

	# Further out it is the planet's own mountains again.
	var recipe: Dictionary = map.planet.terrain.duplicate()
	recipe["rim"] = MapScript.FAR_RIM
	var plain := PlanetTerrain.new(recipe, MapScript.LAYOUT_SEED)
	var out := half + MapScript.FAR_BLEND + 1.0
	t.check(is_equal_approx(land.height_at(0.0, out), plain.height_at(0.0, out)), "past the blend the land is the planet's own")
	raid.free()
	await t.frames(2)
