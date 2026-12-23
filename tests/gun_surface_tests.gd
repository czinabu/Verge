extends RefCounted
## The worn surface of our own guns (`Look.gun_surface`, baked by
## `tools/blender/gunskin.py`): every gun, power weapon and attachment has
## its atlas and wears it, its parts are joined into a few meshes, what it
## is made of reads the same in Blender and the shader, and the grain
## goes with the "Fine surface detail" setting.

const SHADER := "res://assets/shaders/gun_surface.gdshader"
const TOOL := "res://tools/blender/gunskin.py"


static func run(t: Node) -> void:
	print("Look: the worn surface of our own guns")
	var was := Look.enabled
	Look.enabled = true
	_check_kinds(t)
	for dir: String in [Look.OWN_GUNS, Look.OWN_ATTACHMENTS]:
		for file in ResourceLoader.list_directory(dir):
			if file.ends_with(".glb"):
				_check_file(t, dir + file)
	_check_shared(t)
	_check_far_copy(t)
	Look.enabled = was


## The shader's tables have a row for each kind of part the tool paints.
static func _check_kinds(t: Node) -> void:
	var source := FileAccess.get_file_as_string(TOOL)
	var line := source.substr(source.find("KINDS = ("))
	var kinds := line.substr(0, line.find(")")).count("\"") / 2
	var code := FileAccess.get_file_as_string(SHADER)
	t.check(kinds > 0 and code.contains("const int KINDS = %d;" % kinds),
			"the shader knows every kind of part the guns are painted in (%d)" % kinds)
	t.check(code.contains("global uniform float gear_detail"), "the fine surface detail setting turns the wear off")


static func _check_file(t: Node, path: String) -> void:
	var name := path.get_file().get_basename()
	t.check(ResourceLoader.exists(path.get_basename() + "_Wear.png"), "%s has its baked wear" % name)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	Look._paint_gun(model, path)
	var surface := Look.gun_surface(path)
	var painted := 0
	var whole := true
	var draws := 0
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			draws += 1
			var mat := node.get_active_material(i)
			if mat == null or mat.resource_name != "Paint":
				continue
			painted += 1
			var arrays := MeshArrays.of(node.mesh, i)
			whole = whole and mat == surface and arrays[Mesh.ARRAY_TEX_UV] != null \
					and arrays[Mesh.ARRAY_TEX_UV2] != null and arrays[Mesh.ARRAY_COLOR] != null
	t.check(painted > 0 and whole, "%s wears it on every painted part (%d)" % [name, painted])
	t.check(draws <= 14, "%s is joined into a few draws (%d)" % [name, draws])
	model.free()


## Two of the same gun share one surface, and the scrap rifle is the worst
## for wear.
static func _check_shared(t: Node) -> void:
	var scrap := Look.gun_surface(Look.OWN_GUNS + "Verge_Scrap.glb")
	var carbine := Look.gun_surface(Look.OWN_GUNS + "Verge_Carbine.glb")
	t.check(carbine == Look.gun_surface(Look.OWN_GUNS + "Verge_Carbine.glb"), "every Carbine shares one surface")
	t.check(float(scrap.get_shader_parameter("wear")) > float(carbine.get_shader_parameter("wear")),
			"the scrap rifle is more worn than a bought gun")


## A gun far off is a baked copy (`PoseBaker`): it keeps its paint there.
static func _check_far_copy(t: Node) -> void:
	var path := Look.OWN_GUNS + "Verge_Carbine.glb"
	var model := (load(path) as PackedScene).instantiate() as Node3D
	Look._paint_gun(model, path)
	var body := model.find_child("Body", true, false) as MeshInstance3D
	var baker := PoseBaker.new()
	var seen := {}
	for c in baker._colours(body.get_active_material(0), MeshArrays.of(body.mesh, 0)):
		seen[c.to_html(false)] = true
	t.check(seen.size() >= 4, "a far copy of the Carbine keeps its colours (%d)" % seen.size())
	baker.free()
	model.free()
