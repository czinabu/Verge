extends RefCounted
## Frostline's frozen river and lake (`docs/systems/frostline.md`,
## "Frostline's look"): one ribbon of ice down the river's cut and one sheet
## over the lake, Material Maker's RiverIce and ThinIce laid by
## `Look.ice_sheet`, the lake's black ice exactly where the thin-ice rule
## is, and pressure ridges modelled in Blender. The sheets are worked out
## as plain data (`river_ice_arrays`, `lake_ice_arrays`), so they are
## checked here headless against the real ground.
## The test runner finds this file by itself.

const MapScript := preload("res://worlds/frostline/map.gd")
const IceView := preload("res://core/visual/ice_view.gd")


static func run(t: Node) -> void:
	print("Frostline ice")
	_assets(t)
	await _sheets(t)


## The two ice sets, the sheet's material and every ridge model load; a
## ridge fills the unit box, flat underneath.
static func _assets(t: Node) -> void:
	var sets := true
	for set_name: String in ["RiverIce", "ThinIce"]:
		for map: String in ["Color.jpg", "NormalGL.jpg", "Roughness.jpg"]:
			sets = sets and ResourceLoader.exists("res://assets/textures/%s/%s" % [set_name, map])
	t.check(sets, "the RiverIce and ThinIce sets are there")
	t.check(Look.ice_sheet() != null, "the ice sheet has a material")
	var map: Node3D = MapScript.new()
	var fits := true
	for v in MapScript.RIDGE_VARIANTS:
		var mesh: Mesh = map.call("_band_mesh", "ridge_%d" % v)
		if mesh == null:
			fits = false
			continue
		var box := mesh.get_aabb()
		fits = fits and absf(box.position.y) < 0.02 and absf(box.end.y - 1.0) < 0.02 and absf(box.size.x - 1.0) < 0.02
	t.check(fits, "every pressure ridge loads and fills the unit box, flat underneath")
	map.free()


static func _sheets(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	await t.frames(2)
	var ground := func(x: float, z: float) -> float: return raid.map.call("ground_height", x, z)
	# The river: within its cut, from the mouth to past the Narrows, and
	# where the ice shows it lies on the frozen bed, under IceView's cracks.
	var river: Array = MapScript.river_ice_arrays(ground)
	var verts: PackedVector3Array = river[Mesh.ARRAY_VERTEX]
	var in_cut := true
	var on_bed := true
	var under_cracks := true
	var colors: PackedColorArray = river[Mesh.ARRAY_COLOR]
	var bare := true
	var far := -INF
	var near := INF
	var tangents := river[Mesh.ARRAY_TANGENT] != null and (river[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size() == verts.size() * 4
	for n in verts.size():
		var v := verts[n]
		if absf(v.x - MapScript.centre(v.z)) < 5.0 and v.z < MapScript.RIVER_FROM_Z - 10.0 and v.z > MapScript.RIVER_TO_Z + 12.0:
			bare = bare and colors[n].r < 0.05
		in_cut = in_cut and absf(v.x - MapScript.centre(v.z)) <= MapScript.RIVER_HALF + 0.01
		far = maxf(far, v.z)
		near = minf(near, v.z)
		var g: float = ground.call(v.x, v.z)
		if v.y > g:
			on_bed = on_bed and v.y - g <= MapScript.ICE_UP + 0.25
			under_cracks = under_cracks and v.y - g < IceView.LIFT
	t.check(verts.size() > 3000, "the river is one ribbon (%d vertices)" % verts.size())
	t.check(in_cut, "it stays in the river's cut")
	t.check(far >= 290.0 and near <= -36.0, "from the mouth to the Narrows' end (z %.0f to %.0f)" % [far, near])
	t.check(bare, "its middle is bare ice, the banks' snow kept to the banks")
	t.check(on_bed, "it lies on the frozen bed, never floating")
	t.check(under_cracks, "under where cracks and holes are drawn")
	t.check(tangents, "it carries tangents for its normal maps")
	# The lake: black ice exactly where a vehicle breaks through.
	var lake: Array = MapScript.lake_ice_arrays(ground)
	var lv: PackedVector3Array = lake[Mesh.ARRAY_VERTEX]
	var thin: PackedVector2Array = lake[Mesh.ARRAY_TEX_UV2]
	var rule := true
	var agrees := true
	var shore := true
	var world: WorldDef = raid.world
	for n in lv.size():
		var v := lv[n]
		var reach := MapScript.lake_reach(v.x, v.z)
		if absf(reach - MapScript.THIN_ICE) < 0.005:
			continue
		rule = rule and (thin[n].x > 0.0) == (reach < MapScript.THIN_ICE)
		agrees = agrees and (thin[n].x > 0.0) == world.call("thin_ice_at", v)
		shore = shore and reach < 1.15
	t.check(rule, "the lake's black ice is where THIN_ICE puts it")
	t.check(agrees, "and where the world's thin_ice_at says it is")
	t.check(shore, "the lake's sheet ends under its shore")
	raid.queue_free()
	await t.frames(2)
