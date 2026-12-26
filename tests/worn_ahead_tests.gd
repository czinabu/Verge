extends RefCounted
## Worn gear built ahead on workers (`GearShapes.prepare`): the same piece as
## one built in the frame that asks, with nothing left of it to work out, and
## never waited for. And what a body in play does until its armor, its face or
## its suit is there. `-- --groups worn_ahead` runs just these.

const SkinScript := preload("res://core/visual/actor_skin.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const PackModel := preload("res://core/visual/pack_model.gd")
const HeadShape := preload("res://core/visual/head_shape.gd")
const LongJobs := preload("res://core/visual/long_jobs.gd")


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
	t.check(recipes.all(func(recipe: Array) -> bool: return not GearShapes._coming.has(recipe[0])), "none of them is left with the workers")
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
	await _check_put_on(t)
	await _check_face(t)
	await _check_suit(t)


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


## A body in play (`Look.in_play`) puts on armor nobody has worn yet: it keeps
## what it had on until every piece is built, and stands as if it had all been
## done at once. By then it may be lying flat in flight, which changes nothing.
static func _check_put_on(t: Node) -> void:
	var was := [Look.enabled, Look.in_play]
	Look.enabled = true
	var recipes := SkinScript.frame_recipes("frame_bulwark", "", "rm")
	var worn: Array[Dictionary] = []
	for how: String in ["standing", "in play", "flying"]:
		var in_play := how == "in play"
		var actor := Actor.new()
		t.add_child(actor)
		actor.position = Vector3(0.0, 0.0, 70.0 * worn.size())
		actor.set_physics_process(false)
		actor.frame_id = "frame_trooper"
		Look.in_play = false
		Look.set_appearance(actor, {"build": "rm"})
		Look.dress_actor_now(actor)
		var skin: Node = actor.get_node("Skin")
		await t.frames(3)
		await _until(t, func() -> bool: return skin._lay_jobs.is_empty())
		for recipe: Array in recipes:
			GearShapes._built.erase(recipe[0])
		SkinScript.WeaponArm._worn_learned.clear()
		Look.in_play = in_play
		actor.frame_id = "frame_bulwark"
		if how == "flying":
			skin.transform = Transform3D(Basis(Vector3.RIGHT, -1.4) * skin.basis, Vector3(0.1, 0.9, 0.0))
		skin._update_frame()
		if in_play:
			t.check(skin._frame_id.begins_with("frame_trooper") and skin.awaits_gear() and Look.is_building(skin),
					"new armor is ordered, the old one stays on and the lane waits for it")
			t.check(not skin.can_go_far(), "meanwhile no far copy is drawn in its place")
			var bare := 0
			var give_up := Time.get_ticks_msec() + 30000
			while skin.awaits_gear() and Time.get_ticks_msec() < give_up:
				bare += int(skin._frame_parts.is_empty() or not is_instance_valid(skin._frame_parts[0]))
				await t.get_tree().process_frame
			t.check(bare == 0 and skin._frame_id.begins_with("frame_bulwark") and not Look.is_building(skin),
					"and it goes on once every piece is built, with the body never bare")
		else:
			t.check(skin._frame_id.begins_with("frame_bulwark") and not skin.awaits_gear(), "out of play new armor is on at once")
		await _until(t, func() -> bool: return skin._lay_jobs.is_empty() and not Look.is_dressing())
		await t.frames(3)
		worn.append({
			"pieces": skin._frame_parts.map(func(part: BoneAttachment3D) -> Array:
				return [part.bone_name, _meshes(part).size(), (part.get_child(0) as Node3D).transform]),
			"laid": skin._frame_laid.map(func(laid: MeshInstance3D) -> Array: return MeshArrays.of(laid.mesh, 0)),
			"outline": skin.arm._trunk.duplicate(),
		})
		actor.free()
	for what: String in worn[0]:
		t.check(not worn[0][what].is_empty() and worn[0][what] == worn[1][what] and worn[0][what] == worn[2][what],
				"its %s every way (%d)" % [{"pieces": "same pieces hang in the same places", "laid": "plates lie on the body the same",
				"outline": "arm keeps clear of the same outline"}[what], worn[0][what].size()])
	# Taken off again before it is there.
	Look.in_play = true
	for recipe: Array in recipes:
		GearShapes._built.erase(recipe[0])
	var quick := Actor.new()
	t.add_child(quick)
	quick.set_physics_process(false)
	Look.set_appearance(quick, {"build": "rm"})
	Look.dress_actor_now(quick)
	var skin: Node = quick.get_node("Skin")
	quick.frame_id = "frame_bulwark"
	skin._update_frame()
	var ordered: bool = skin.awaits_gear()
	quick.frame_id = ""
	skin._update_frame()
	t.check(ordered and not skin.awaits_gear() and skin._frame_parts.is_empty(), "armor taken off again before it came is waited for no more")
	quick.frame_id = "frame_bulwark"
	skin._update_frame()
	quick.free()
	t.check(not Look.is_dressing(), "nor is it once the body is gone")
	GearShapes.release()
	Look.enabled = was[0]
	Look.in_play = was[1]


## A body in play with a face and hair nobody has worn yet: nothing of it is
## drawn until they are shaped, and then it has the ones shaped at once.
static func _check_face(t: Node) -> void:
	var was := [Look.enabled, Look.in_play]
	Look.enabled = true
	var heads := []
	for in_play: bool in [false, true]:
		await _until(t, func() -> bool: return LongJobs._begun == 0 and LongJobs._waiting.is_empty())
		HeadShape._made.clear()
		Look.in_play = in_play
		var actor := Actor.new()
		actor.set_meta("appearance", {"build": "f", "face": "square", "style": "bob"})
		var gate := Semaphore.new()
		var holding := range(LongJobs.most).map(func(_i: int) -> LongJobs.Job: return LongJobs.start(gate.wait))
		t.add_child(actor)
		actor.set_physics_process(false)
		for i in 3:
			await t.get_tree().process_frame
		if in_play:
			t.check(not actor.has_node("Skin") and actor.body_mesh.mesh == null and Look.is_dressing(),
					"a face nobody has worn is shaped elsewhere, with the plain shape it stands in for not drawn")
		else:
			t.check(actor.has_node("Skin"), "out of play it is shaped at once")
		gate.post(LongJobs.most)
		await _until(t, func() -> bool: return holding.all(LongJobs.is_done) and actor.has_node("Skin") and not Look.is_dressing())
		var skeleton := actor.find_child("Skeleton3D", true, false) as Skeleton3D
		heads.append(skeleton.get_children().filter(func(part: Node) -> bool: return part is MeshInstance3D and part.visible) \
				.map(func(part: MeshInstance3D) -> Array: return [part.name, range(part.mesh.get_surface_count()).map(
						func(surface: int) -> Array: return MeshArrays.of(part.mesh, surface))]))
		actor.free()
	t.check(heads[0].size() >= 4 and heads[0] == heads[1], "and the body has the same head and hair on it (%d parts)" % heads[0].size())
	Look.enabled = was[0]
	Look.in_play = was[1]


## An exo trooper in play gets the suit a step after the body.
static func _check_suit(t: Node) -> void:
	var was := [Look.enabled, Look.in_play]
	Look.enabled = true
	var suits := []
	for in_play: bool in [false, true]:
		Look.in_play = false
		var actor := Actor.new()
		actor.set_meta("look", "exo")
		actor.set_meta("appearance", {"build": "m"})
		t.add_child(actor)
		actor.position = Vector3(40.0 * suits.size(), 0.0, 0.0)
		actor.set_physics_process(false)
		Look.in_play = in_play
		Look.dress_actor_now(actor)
		var skin: Node = actor.get_node("Skin")
		if in_play:
			t.check(skin.hung_shadow() == null and skin.awaits_gear() and not skin.can_go_far(),
					"an exo trooper's body is up first, and is not done without the suit")
		else:
			t.check(skin.hung_shadow() != null, "out of play the suit is on at once")
		await _until(t, func() -> bool: return not skin.awaits_gear() and not Look.is_dressing())
		suits.append(skin._hung_pieces.map(func(piece: MeshInstance3D) -> Array:
			var holder: Node = piece
			while not holder is BoneAttachment3D:
				holder = holder.get_parent()
			return [(holder as BoneAttachment3D).bone_name, (holder.get_child(0) as Node3D).transform, piece.transform, MeshArrays.of(piece.mesh, 0)]))
		suits[-1].append(MeshArrays.of(skin.hung_shadow().mesh, 0))
		actor.free()
	t.check(suits[0].size() > 20 and suits[0] == suits[1], "the suit then sits the same, with the same shadow (%d pieces)" % (suits[0].size() - 1))
	Look.enabled = was[0]
	Look.in_play = was[1]


## In real time: with `--fixed-fps` a frame passes in none.
static func _until(t: Node, done: Callable) -> bool:
	var give_up := Time.get_ticks_msec() + 30000
	while not done.call() and Time.get_ticks_msec() < give_up:
		await t.get_tree().process_frame
	return done.call()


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
