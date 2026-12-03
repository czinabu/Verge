extends RefCounted
## Checks for gear finishes (`GearShapes.FINISHES`): the Material Maker
## textures laid over armor, helmets and packs, the flat colours they fall
## back to, and the "Fine surface detail" setting that switches them.

const GameSettings := preload("res://core/settings/game_settings.gd")
const G := preload("res://core/visual/gear_shapes.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")


static func run(t: Node) -> void:
	for finish: String in G.FINISHES:
		for map: String in ["Color", "NormalGL", "ORM"]:
			t.check(ResourceLoader.exists(G.FINISH_DIR + finish + "/" + map + ".png"),
					"the %s finish has its %s map" % [finish, map])
		if G.FINISHES[finish].get("chips", false):
			t.check(ResourceLoader.exists(G.FINISH_DIR + finish + "/Mask.png"), "the %s finish has its chip mask" % finish)

	var col := GameSettings.GRAPHICS_KEYS.find("surface_detail") + 1
	t.check(col > 0 and bool(GameSettings.GRAPHICS[GameSettings.GRAPHICS_HIGH][col])
			and bool(GameSettings.GRAPHICS[GameSettings.GRAPHICS_MEDIUM][col]),
			"High and Medium lay the finishes on")
	t.check(not bool(GameSettings.GRAPHICS[GameSettings.GRAPHICS_LOW][col])
			and not bool(GameSettings.GRAPHICS[GameSettings.GRAPHICS_LOWEST][col]),
			"Low and Lowest keep gear in flat colours, which cost nothing")

	var was_drawn := G.drawn
	var was_detail := G.detail
	G.drawn = true
	# Off and on again: materials built headless by earlier groups get dressed.
	G.set_detail(false)
	G.set_detail(true)
	var paint := Color(0.3, 0.36, 0.24)
	var plate := G.mat(paint, 0.62, 0.15, "plate")
	var flat := G.mat(paint, 0.62, 0.15)
	t.check(flat != plate and flat.albedo_texture == null, "a finish is its own material, apart from the flat one")
	t.check(plate.albedo_texture != null and plate.normal_texture != null and plate.uv1_triplanar,
			"a plate is textured, projected in its own space so it needs no UVs")
	t.check(plate.detail_enabled and plate.detail_mask != null and plate.detail_albedo != null
			and fabric_chips_off(G), "a plate's chips are bare metal laid over its paint; fabric has none")
	t.check(G.chip_strength(Color(0.05, 0.05, 0.06)) <= G.CHIP_COLOR.a * 0.55
			and is_equal_approx(G.chip_strength(Color(0.68, 0.7, 0.72)), G.CHIP_COLOR.a),
			"chips wear less on near-black paint, where any metal reads as speckle, and fully on light paint")
	var def: Dictionary = G.FINISHES["plate"]
	var shown := plate.albedo_color.srgb_to_linear() * float(def["albedo"])
	var want := paint.srgb_to_linear()
	t.check(absf(shown.r - want.r) < 0.01 and absf(shown.g - want.g) < 0.01 and absf(shown.b - want.b) < 0.01,
			"on average a finished plate keeps its paint's colour")
	var kit := ArmorModel.Kit.new({"plate": paint, "plate2": paint.darkened(0.3), "fabric": paint,
			"strap": paint.darkened(0.5), "metal": Color(0.5, 0.5, 0.5), "accent": Color(1.0, 0.5, 0.2)})
	t.check(kit.plate.albedo_texture != null and kit.fabric.albedo_texture != null
			and kit.strap.albedo_texture != null and kit.rubber.albedo_texture != null
			and kit.glow.albedo_texture == null,
			"an armor frame's plates, fabric, straps and rubber wear finishes, its glow does not")

	G.set_detail(false)
	t.check(plate.albedo_texture == null and not plate.uv1_triplanar and plate.albedo_color == paint
			and is_equal_approx(plate.roughness, 0.62),
			"switching surface detail off turns materials already built back to their flat colour")
	G.set_detail(true)
	t.check(plate.albedo_texture != null, "and back on again")

	G.drawn = false
	G.set_detail(false)
	G.set_detail(true)
	t.check(plate.albedo_texture == null, "a headless server loads no finish textures")
	G.drawn = was_drawn
	G.set_detail(was_detail)
	run_guns(t)
	run_gun_scale(t)
	run_props(t)
	run_vehicles(t)


static func fabric_chips_off(g: GDScript) -> bool:
	var fabric: StandardMaterial3D = g.mat(Color(0.4, 0.4, 0.4), 0.9, 0.0, "fabric")
	return not fabric.detail_enabled and fabric.albedo_texture != null


## Pack guns wear the gunmetal and polymer finishes through `gear.gdshader`.
static func run_guns(t: Node) -> void:
	t.check(Look.GUN_FINISHES.size() == 2 and G.FINISHES.has(Look.GUN_FINISHES[0])
			and G.FINISHES.has(Look.GUN_FINISHES[1]), "a pack gun's frame and shell finishes are gear finishes")
	var shader: Shader = load("res://assets/shaders/gear.gdshader")
	var names := []
	for u: Dictionary in shader.get_shader_uniform_list():
		names.append(u["name"])
	t.check(names.has("finish_on") and names.has("finish_albedo") and names.has("finish_scale"),
			"the worn-gear shader takes a finish")


## A pack gun's finish is scaled to the mesh's own units, not the model's:
## the pack's meshes sit under nodes scaled 100, so a tile must still span
## its metres on the gun as held.
static func run_gun_scale(t: Node) -> void:
	var was_drawn := G.drawn
	G.drawn = true
	var was := Look.enabled
	Look.enabled = true
	# A bare gun (no item) still wears a pack model: every item's gun is
	# now one of our own (`own_guns_tests.gd`).
	var gun := Gun.new()
	var holder: Node3D = Look.weapon_model(gun)
	Look.enabled = was
	G.drawn = was_drawn
	var checked := false
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(i) as ShaderMaterial
			if mat == null or mat.get_shader_parameter("finish_on") == null or float(mat.get_shader_parameter("finish_on")) < 0.5:
				continue
			var span := absf(Look._relative(holder, m).basis.get_scale().x)
			var tile: float = 1.0 / float(mat.get_shader_parameter("finish_scale")) * span
			var want: float = G.FINISHES["gunmetal"]["tile"] if float(mat.get_shader_parameter("finish_metal_mean")) > 0.01 \
					else G.FINISHES["polymer"]["tile"]
			t.check(absf(tile - want) < want * 0.05, "a pack gun's finish tile spans %.2f m as held (%.3f)" % [want, tile])
			checked = true
	t.check(checked, "a pack gun wears a finish")
	holder.free()
	gun.free()


## Props from the pack wear painted metal gone to rust (cloth, plastic or
## rubber where the table says), scaled to metres as placed.
static func run_props(t: Node) -> void:
	var lists: Array = Look.PROP_FINISHES.values()
	lists.append(Look.DEFAULT_PROP_FINISHES)
	for finishes: Array in lists:
		for finish: String in finishes:
			t.check(G.FINISHES.has(finish), "the prop finish %s is a gear finish" % finish)
	t.check(Look.prop_finishes("Bonfire.glb").is_empty(), "a bonfire is left plain")
	t.check(Look.prop_finishes("Pipe_1.glb") == ["rustpaint", "rustpaint"], "a pipe is rusted paint")
	var was_drawn := G.drawn
	G.drawn = true
	var was := Look.enabled
	Look.enabled = true
	var holder: Node3D = Look.prop("Pipe_1.glb", 2.4)
	Look.enabled = was
	G.drawn = was_drawn
	var checked := false
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.get_surface_override_material(i) as ShaderMaterial
			if mat == null or mat.get_shader_parameter("finish_on") == null or float(mat.get_shader_parameter("finish_on")) < 0.5:
				continue
			var span := absf(Look._relative(holder, m).basis.get_scale().x)
			var tile: float = 1.0 / float(mat.get_shader_parameter("finish_scale")) * span
			var want: float = G.FINISHES["rustpaint"]["tile"]
			t.check(absf(tile - want) < want * 0.05, "a prop's finish tile spans %.2f m as placed (%.3f)" % [want, tile])
			checked = true
	t.check(checked, "a pack prop wears a finish")
	holder.free()
	Look.enabled = true
	G.drawn = true
	var wreck: Node3D = Look.prop("Wreck_Tank.glb", 8.8)
	Look.enabled = was
	G.drawn = was_drawn
	var grown := false
	for node in wreck.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		var mat := m.get_surface_override_material(0) as ShaderMaterial
		if mat == null or mat.get_shader_parameter("finish_on") == null or float(mat.get_shader_parameter("finish_on")) < 0.5:
			continue
		var tile: float = absf(Look._relative(wreck, m).basis.get_scale().x) / float(mat.get_shader_parameter("finish_scale"))
		grown = absf(tile - G.FINISHES["rustpaint"]["tile"] * 8.8 / Look.PROP_TILE_SIZE) < 0.05
		break
	t.check(grown, "a big prop wears its finish larger")
	wreck.free()


## A vehicle's paint wears car paint, its bare steel brushed metal, its rough
## trim plastic and its glass nothing (`Look.vehicle_finish`), matching the
## materials `VehicleModel` builds.
static func run_vehicles(t: Node) -> void:
	var made := func(rough: float, metal: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.roughness = rough
		m.metallic = metal
		return m
	t.check(Look.vehicle_finish(made.call(0.55, 0.45)) == "carpaint", "a vehicle's paint is car paint")
	t.check(Look.vehicle_finish(made.call(0.4, 0.8)) == "gunmetal", "a vehicle's steel is brushed metal")
	t.check(Look.vehicle_finish(made.call(0.7, 0.3)) == "polymer", "a vehicle's trim is plastic")
	var glass: StandardMaterial3D = made.call(0.1, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.check(Look.vehicle_finish(glass) == "", "a vehicle's glass wears no finish")
	for finish: String in ["carpaint", "gunmetal", "polymer"]:
		t.check(G.FINISHES.has(finish), "the vehicle finish %s is a gear finish" % finish)
