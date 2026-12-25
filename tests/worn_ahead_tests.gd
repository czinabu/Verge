extends RefCounted
## Worn gear built ahead on workers (`GearShapes.prepare`): the same piece as
## one built in the frame that asks, with nothing left of it to work out, and
## never waited for. `-- --groups worn_ahead` runs just these.

const SkinScript := preload("res://core/visual/actor_skin.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const PackModel := preload("res://core/visual/pack_model.gd")


static func run(t: Node) -> void:
	print("Worn gear built ahead on workers")
	var recipes := SkinScript.frame_recipes("frame_ronin", "", "f") + SkinScript.frame_recipes("frame_bulwark", "", "m") \
			+ SkinScript.frame_recipes("frame_trooper", "", "rm", false)
	for recipe: Array in PackModel.recipes(3, "medium", SkinScript.frame_style("frame_trooper"), "m").values():
		recipes.append(recipe)
	for mode: String in ["", "scan", "ronin", "apex"]:
		recipes.append(SkinScript.helmet_recipe(mode, Color.CYAN, Vector3(0.215, 0.258, 0.258), Color.GRAY, 2))
	# Built at once, in the frame, for what they should be.
	var at_once := {}
	for recipe: Array in recipes:
		GearShapes._built.erase(recipe[0])
		var piece := GearShapes.cached(recipe[0], recipe[1])
		for mesh: Mesh in _meshes(piece):
			GearShapes.settle(mesh)
		at_once[recipe[0]] = piece
		GearShapes._built.erase(recipe[0])
	# The workers take their own time, whatever the clock of the test does.
	var most := 0
	var done := false
	var give_up := Time.get_ticks_msec() + 60000
	while not done and Time.get_ticks_msec() < give_up:
		done = true
		for recipe: Array in recipes:
			done = GearShapes.prepare(recipe[0], recipe[1]) and done
		most = maxi(most, GearShapes.LongJobs._begun)
		await t.frames(1)
	t.check(done and most <= GearShapes.LongJobs.most, "%d pieces are built on the workers, at most %d at once" % [recipes.size(), most])
	var same := 0
	var whole := 0
	for recipe: Array in recipes:
		var ahead := GearShapes.cached(recipe[0], recipe[1])
		var there: Node3D = at_once[recipe[0]]
		same += int(_alike(ahead, there))
		whole += int(GearShapes.ready(ahead))
		ahead.free()
		there.free()
	t.check(same == recipes.size(), "each is the piece built at once, corner for corner (%d of %d)" % [same, recipes.size()])
	t.check(whole == recipes.size(), "and its worn surface is worked out already")
	t.check(GearShapes._coming.is_empty(), "nothing is left with the workers")
	# One asked for while a worker still has it is not waited for.
	var slow := func() -> Node3D:
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			OS.delay_msec(150)
		var root := Node3D.new()
		root.name = "Slow"
		GearShapes.box(root, "Plate", Vector3.ONE * 0.1, GearShapes.mat(Color.GRAY), Vector3.ZERO)
		return GearShapes.merge(root)
	var there := GearShapes.prepare("test:slow", slow)
	var began := Time.get_ticks_msec()
	var own := GearShapes.cached("test:slow", slow)
	t.check(not there and Time.get_ticks_msec() - began < 100 and GearShapes.has_part(own, "Plate"),
			"a piece asked for before its worker is done is built there and then (%d ms)" % (Time.get_ticks_msec() - began))
	own.free()
	GearShapes.release()
	t.check(GearShapes._coming.is_empty(), "and what the worker made of it is let go")
	GearShapes._built.erase("test:slow")
	await _check_finishes(t)


## With a display the finishes wear pictures (`GearShapes.drawn`), which no
## worker may load: it would hold the materials meanwhile.
static func _check_finishes(t: Node) -> void:
	var was := [GearShapes.drawn, GearShapes._finishes_in, GearShapes._finish_tex, GearShapes._mats]
	GearShapes.drawn = true
	GearShapes._finishes_in = false
	GearShapes._finish_tex = {}
	GearShapes._mats = {}
	var maps := []
	var make := func() -> Node3D:
		maps.append(GearShapes._finish_tex.size())
		var root := Node3D.new()
		for finish in GearShapes.WORN_FINISHES:
			GearShapes.box(root, finish, Vector3.ONE * 0.1, GearShapes.mat(Color.GRAY, 0.8, 0.0, finish), Vector3.ZERO)
		return GearShapes.merge(root)
	GearShapes.prepare("test:finished", make)
	var there: int = GearShapes._finish_tex.size()
	var give_up := Time.get_ticks_msec() + 20000
	while not GearShapes.prepare("test:finished", make) and Time.get_ticks_msec() < give_up:
		await t.frames(1)
	var fabric := GearShapes.mat(Color.GRAY, 0.8, 0.0, "fabric")
	t.check(there >= 12 and maps == [there] and fabric.albedo_texture != null,
			"the pictures its finishes wear are in before a worker builds with them (%d)" % there)
	GearShapes.release()
	GearShapes.drawn = was[0]
	GearShapes._finishes_in = was[1]
	GearShapes._finish_tex = was[2]
	GearShapes._mats = was[3]


static func _meshes(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).map(func(node: Node) -> Mesh: return (node as MeshInstance3D).mesh)


## Whether two pieces are the same: names, parts, places, and every number of
## every surface.
static func _alike(a: Node3D, b: Node3D) -> bool:
	if a.name != b.name or a.scale != b.scale or a.get_meta("parts") != b.get_meta("parts") or a.get_child_count() != b.get_child_count():
		return false
	for i in a.get_child_count():
		var one := a.get_child(i) as MeshInstance3D
		var other := b.get_child(i) as MeshInstance3D
		if one.name != other.name or one.cast_shadow != other.cast_shadow or one.mesh.get_surface_count() != other.mesh.get_surface_count():
			return false
		for s in one.mesh.get_surface_count():
			if one.mesh.surface_get_material(s) != other.mesh.surface_get_material(s) or MeshArrays.of(one.mesh, s) != MeshArrays.of(other.mesh, s):
				return false
		if one.mesh.get_meta("groups", []) != other.mesh.get_meta("groups", []):
			return false
	return true
