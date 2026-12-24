extends RefCounted
## The one worn surface all merged gear shares (`GearShapes.surface`): what
## its vertices say, that it is finished off the main thread, and that every
## frame and helmet wears it.

const ArmorModel := preload("res://core/visual/armor_model.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Armor surface")
	_says(t)
	_finishes(t)
	_shared(t)
	_hit(t)
	_baked(t)


## A box of plate and a glowing one, merged.
static func _pair(wear := 0.6, soil := 0.0) -> Mesh:
	var root := Node3D.new()
	GearShapes.box(root, "Plate", Vector3(0.2, 0.2, 0.04), GearShapes.mat(Color(0.3, 0.4, 0.2), 0.6, 0.1, "plate"), Vector3.ZERO)
	GearShapes.box(root, "Lamp", Vector3.ONE * 0.02, GearShapes.glow(Color.RED, 2.0), Vector3(0.0, 0.0, 0.3))
	GearShapes.merge(root, false, wear, soil)
	var mesh := (root.get_child(0) as MeshInstance3D).mesh
	root.free()
	return mesh


static func _says(t: Node) -> void:
	var mesh := _pair()
	GearShapes.settle(mesh)
	t.check(mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == GearShapes.worn_surface(),
			"plate and light are one draw in the shared surface")
	var arrays := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var kinds := {}
	var worn := true
	for c in colors:
		var both := roundi(c.a * 255.0)
		var kind := GearShapes.KINDS[both / 32]
		kinds[kind] = c
		if kind == "plate":
			worn = worn and absf((both % 32) / 31.0 - 0.6) < 0.04
	t.check(kinds.size() == 2 and kinds.has("plate") and kinds.has("glow"), "each corner says what it is made of")
	t.check(worn, "and how worn it is")
	var paint: Color = kinds.get("plate", Color.BLACK)
	t.check(absf(paint.r - 0.3) < 0.01 and absf(paint.g - 0.4) < 0.01 and absf(paint.b - 0.2) < 0.01, "and its paint")
	# The nearest crease of a box is never further than half its side.
	var creases: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM2]
	var on := 0
	for i in creases.size() / 4:
		if minf(creases[i * 4], minf(creases[i * 4 + 1], creases[i * 4 + 2])) < 0.001:
			on += 1
	t.check(on > 0, "corners on a plate's edge know it, so paint wears off there")


static func _finishes(t: Node) -> void:
	var mesh := _pair()
	t.check(mesh.get_surface_count() == 1 and mesh.get_faces().size() > 0, "a piece can be drawn before its wear is worked out")
	GearShapes.settle(mesh)
	t.check(not mesh.has_meta("unfinished"), "and is finished in place, in the same mesh")
	var before := mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	GearShapes.settle(mesh)
	t.check(before == mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "finished once")


## Every frame and helmet: one draw a piece, in the one material.
static func _shared(t: Node) -> void:
	var odd := PackedStringArray()
	for id: String in SkinScript.FRAME_LOOKS:
		var style: Dictionary = SkinScript.frame_style(id)
		var weight: String = SkinScript.frame_weight(id)
		for piece: Node3D in [ArmorModel.torso(weight, style), ArmorModel.pauldron(weight, style, 1.0)]:
			if not _one_draw(piece):
				odd.append(id)
			piece.free()
	t.check(odd.is_empty(), "every frame's pieces are one draw each in the shared surface (not: %s)" % odd)


static func _one_draw(piece: Node3D) -> bool:
	var gear := piece.get_node_or_null("Gear") as MeshInstance3D
	return gear != null and gear.mesh.get_surface_count() == 1 and gear.mesh.surface_get_material(0) == GearShapes.worn_surface()


## Marks need room each body pays for (instance uniforms), so only armor
## that has been hit is drawn with them.
static func _hit(t: Node) -> void:
	var per_body := func(m: ShaderMaterial) -> bool: return m.shader.code.contains("instance uniform")
	t.check(not per_body.call(GearShapes.worn_surface()) and per_body.call(GearShapes.hit_surface()),
			"only the surface of hit armor carries marks of its own")


## On a shop's shelf pieces are joined (`Look.bake_still`) and keep their wear.
static func _baked(t: Node) -> void:
	var root := Node3D.new()
	var corners := 0
	for i in 2:
		var piece := MeshInstance3D.new()
		piece.mesh = _pair()
		GearShapes.settle(piece.mesh)
		piece.position.x = i
		corners += (piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM1] as PackedByteArray).size()
		root.add_child(piece)
	Look.bake_still(root, 10.0)
	var made := root.find_children("*", "MeshInstance3D", true, false)
	var mesh := (made[0] as MeshInstance3D).mesh
	var about: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM1]
	t.check(made.size() == 1 and mesh.surface_get_material(0) == GearShapes.worn_surface()
			and about is PackedByteArray and about.size() == corners,
			"two pieces on a shelf are joined into one draw and keep their wear")
	root.free()
