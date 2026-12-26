extends RefCounted
## Art worked out on other cores while a place goes up under the lane
## (`Look.off_thread`) is the art worked out in the frame that asks: noise
## pictures, merged scenery, a vehicle's pieces, ground kept for the next
## visit, a gun's mounts, a worn kit's fit, a sign's letters. And nothing is
## left waiting for a place that went meanwhile, or running when the game quits.
## `-- --groups off_frame_art` runs just these.

const SkinScript := preload("res://core/visual/actor_skin.gd")
const WornFit := preload("res://core/visual/worn_fit.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const LongJobs := preload("res://core/visual/long_jobs.gd")


static func run(t: Node) -> void:
	print("Art worked out off the frame")
	var was := Look.enabled
	Look.enabled = true
	await _check_noise(t)
	await _check_scenery(t)
	await _check_vehicle(t)
	await _check_showroom(t)
	await _check_ground(t)
	await _check_gun(t)
	await _check_kit(t)
	await _check_letters(t)
	await _check_gone(t)
	await _check_quit(t)
	Look.spread_dressing = false
	Look.enabled = was


## In real time: with `--fixed-fps` a frame passes in none.
static func _until(t: Node, done: Callable, give_up_ms := 20000) -> bool:
	var give_up := Time.get_ticks_msec() + give_up_ms
	while not done.call() and Time.get_ticks_msec() < give_up:
		await t.get_tree().process_frame
	return done.call()


## Runs `ask` with every other thread held up (the engine's workers and the
## art's own), so nothing it asks of them can be there when it returns,
## however busy the computer is. Not for what waits for one of them itself.
static func _held(ask: Callable) -> void:
	var gate := Semaphore.new()
	var cores := OS.get_processor_count()
	var workers := WorkerThreadPool.add_group_task(func(_worker: int) -> void: gate.wait(), cores, cores, true)
	var ours: Array[LongJobs.Job] = []
	for i in LongJobs.most:
		ours.append(LongJobs.start(gate.wait, true))
	ask.call()
	gate.post(cores + LongJobs.most)
	WorkerThreadPool.wait_for_group_task_completion(workers)
	# All past the gate before it goes: one still at it would never come back.
	for job in ours:
		LongJobs.finish(job)


static func _check_noise(t: Node) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var engine := NoiseTexture2D.new()
	engine.width = 64
	engine.height = 64
	engine.seamless = true
	engine.noise = noise
	await _until(t, func() -> bool: return engine.get_image() != null)
	for spread: bool in [false, true]:
		Look.spread_dressing = spread
		var there := []
		_held(func() -> void: there.append(Look.noise_picture("test", 64, noise).get_width() == 64))
		var picture := Look.noise_picture("test", 64, noise)
		await _until(t, func() -> bool: return picture.get_width() == 64)
		t.check(there == [not spread] and picture.get_image().get_data() == engine.get_image().get_data(),
				"a noise picture %s is the one a NoiseTexture2D draws" % ("drawn on another core" if spread else "drawn at once"))
		t.check(Look.noise_picture("test", 64, noise) == picture, "and is kept by its title")
		Look._noise_kept.erase("test")


static func _check_scenery(t: Node) -> void:
	var materials := {"t1": StandardMaterial3D.new(), "dark": StandardMaterial3D.new(), "glow": StandardMaterial3D.new()}
	var art := Node3D.new()
	t.add_child(art)
	var made: Array[MeshInstance3D] = []
	for spread: bool in [false, true]:
		Look.spread_dressing = spread
		var kit := KitMesh.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 12
		for i in 60:
			var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf(), rng.randf(), rng.randf()) * 40.0)
			# One in seven mirrored, whose faces are wound the other way.
			kit.add_box(["t1", "dark", "glow"][i % 3], Vector3(1.0, rng.randf_range(0.5, 4.0), -2.0 if i % 7 == 0 else 2.0), at)
		if spread:
			made.append(await kit.raised(art, "Kit", materials, ["glow"], true))
		else:
			made.append(kit.node("Kit", materials, ["glow"], true))
	Look.spread_dressing = false
	var a := made[0].mesh as ArrayMesh
	var b := made[1].mesh as ArrayMesh
	var same := a.get_surface_count() == 3 and b.get_surface_count() == 3 and made[0].cast_shadow == made[1].cast_shadow
	for s in 3:
		same = same and a.surface_get_arrays(s) == b.surface_get_arrays(s) and a.surface_get_material(s) == b.surface_get_material(s)
	t.check(same and a.surface_get_material(0) == materials["glow"],
			"scenery merged on another core and handed over a surface at a time is the same, corner for corner")
	for node in made:
		node.free()
	art.free()


## A vehicle's hundred pieces, merged, and the levels of detail of what is made
## of them.
static func _check_vehicle(t: Node) -> void:
	var made := []
	var frames := []
	for spread: bool in [false, true]:
		Look._lod_meshes.clear()
		Look.spread_dressing = spread
		var rover: Node3D = VehicleScript.new()
		rover.setup("rover_warden")
		t.add_child(rover)
		var model := rover.get_node("Model")
		await _until(t, func() -> bool: return model.has_meta("dressed"))
		var began := Engine.get_process_frames()
		await _until(t, func() -> bool: return not Look.is_dressing())
		frames.append(Engine.get_process_frames() - began)
		made.append(_drawn(model))
		rover.free()
	Look.spread_dressing = false
	var levels: int = made[0].filter(func(piece: Array) -> bool: return piece[3] > 0).size()
	t.check(frames[0] == 0 and frames[1] > 0 and made[0] == made[1] and levels > 0,
			"a rover's pieces merged over %d frames are the ones merged at once (%d meshes, %d with levels of detail)" % [
			frames[1], made[0].size(), levels])


## One on show for good, as in a showroom, is baked whole: its pieces go into
## that and nothing else, under the lane too.
static func _check_showroom(t: Node) -> void:
	var made := []
	for spread: bool in [false, true]:
		Look.spread_dressing = spread
		var rover: Node3D = VehicleScript.new()
		rover.setup("rover_warden")
		var model := Node3D.new()
		model.name = "Model"
		model.add_child(rover.build_visual())
		rover.free()
		var display := Node3D.new()
		display.set_meta("display_item", "rover_warden")
		display.set_meta("still", 40.0)
		display.add_child(model)
		t.add_child(display)
		await _until(t, func() -> bool: return model.has_meta("dressed"))
		await _until(t, func() -> bool: return not Look.is_dressing())
		made.append(_drawn(model))
		display.free()
	Look.spread_dressing = false
	var baked: int = made[0].filter(func(piece: Array) -> bool: return piece[0].begins_with("Still")).size()
	t.check(made[0] == made[1] and baked > 2 and made[0].all(func(piece: Array) -> bool: return not "Merged" in piece[0]),
			"a rover on show is baked the same over frames as at once (%d of its %d meshes)" % [baked, made[0].size()])


## What is drawn under `model`: each mesh by where it hangs, its corners, what
## it is made of and how many levels of detail it has.
static func _drawn(model: Node) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false).map(func(piece: MeshInstance3D) -> Array:
		var worn := Look._piece_material(piece) as ShaderMaterial
		var levels: Array = RenderingServer.mesh_get_surface(piece.mesh.get_rid(), 0).get("lods", [])
		return [str(model.get_path_to(piece)).get_slice("@", 0), hash(piece.mesh.surface_get_arrays(0)),
				Look._material_key(Look._piece_material(piece)) if worn == null else str(worn.get_shader_parameter("base_color")), levels.size()])


static func _check_ground(t: Node) -> void:
	var heights := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 33 * 33:
		heights.append(rng.randf_range(-4.0, 6.0))
	var first := _ground(heights)
	t.add_child(first)
	var field := first.build_solid()
	var reader := first.height_reader()
	var tiles := first.tile_arrays()
	var off := 0.0
	for i in 200:
		var at := Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0))
		off = maxf(off, absf(reader.call(at.x, at.y) - first.height_at(at.x, at.y)))
	t.check(off == 0.0, "the ground's heights read the same without its node")
	# The next visit to the same place.
	var second := _ground(heights)
	t.add_child(second)
	t.check(second.build_solid(PackedFloat32Array(), field) == field and (second.get_child(0) as CollisionShape3D).shape == field,
			"ground built again takes the shape kept from the last visit")
	var drawn: Variant = await _on_a_worker(t, second.tile_arrays)
	t.check(drawn == tiles, "and its tiles are the same worked out on another core")
	await t.frames(2)
	var hit := first.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(5.0, 50.0, 7.0), Vector3(5.0, -50.0, 7.0), Actor.LAYER_WORLD))
	t.check(not hit.is_empty() and absf(hit.position.y - second.height_at(5.0, 7.0)) < 0.35,
			"you stand on it where it is drawn (%.2f m, %.2f drawn)" % [hit.get("position", Vector3.INF).y, second.height_at(5.0, 7.0)])
	var wider := Terrain.new()
	wider.side = 17
	wider.cell = 2.0
	wider.heights = heights.slice(0, 17 * 17)
	t.check(wider.build_solid(PackedFloat32Array(), field) != field, "ground of another size makes its own")
	for ground: Terrain in [first, second, wider]:
		ground.free()


static func _ground(heights: PackedFloat32Array) -> Terrain:
	var ground := Terrain.new()
	ground.side = 33
	ground.cell = 2.0
	ground.heights = heights
	return ground


static func _on_a_worker(t: Node, job: Callable) -> Variant:
	var out := []
	var task := WorkerThreadPool.add_task(func() -> void: out.append(job.call()))
	await _until(t, func() -> bool: return WorkerThreadPool.is_task_completed(task))
	WorkerThreadPool.wait_for_task_completion(task)
	return out[0]


## A gun's mounts learned as its file comes in, against those measured on the
## gun a body carries.
static func _check_gun(t: Node) -> void:
	for id: String in ["rifle_carbine", "smg_stinger", "pistol_scrap"]:
		var gun := Gun.new()
		gun.item_id = id
		var model := Look.weapon_model(gun)
		gun.free()
		var file := str(model.get_meta("gun_file"))
		var key := Look._mounts_key(model)
		var measured: Dictionary = Look._measure_mounts(model, Look.GUN_MOUNTS.get(file, Look.GUN_MOUNTS[Look.DEFAULT_GUN]))
		var before: Variant = Look._gun_mounts.get(key)
		Look._gun_mounts.erase(key)
		_held(Look._learn_gun.bind(file))
		var waited := not Look._gun_mounts.has(key)
		await _until(t, func() -> bool: return Look._gun_mounts.has(key))
		t.check(waited and not measured.is_empty() and Look._gun_mounts.get(key) == measured,
				"where hands and attachments go on the %s is learned on another core, as measured in the hand" % id)
		if before != null:
			Look._gun_mounts[key] = before
		model.free()


## A whole kit's fit: every piece where it hangs, moved snug.
static func _check_kit(t: Node) -> void:
	var kit: Array[String] = ["frame_trooper", "rifle_carbine", "pistol_scrap", "jetpack_mk1", "pack_rucksack"]
	var hung := []
	for spread: bool in [false, true]:
		SkinScript._fits.clear()
		WornFit._bases.clear()
		WornFit._bodies.clear()
		Look.spread_dressing = spread
		var actor := Actor.new()
		t.add_child(actor)
		actor.set_physics_process(false)
		Loadout.equip(actor, kit)
		Loadout.arrive_unarmed(actor)
		# The same body both times: left to it, each has its own.
		Look.set_appearance(actor, {"build": "rf"})
		Look.dress_actor_now(actor)
		var skin: Node = actor.get_node("Skin")
		await t.get_tree().process_frame
		await _until(t, func() -> bool: return SkinScript._fits_due.is_empty() and not SkinScript._fits.is_empty() and skin._fit_key != "")
		Look.spread_dressing = false
		hung.append(SkinScript._fits.duplicate(true))
		actor.free()
	t.check(SkinScript._fits_due.is_empty() and not (hung[0] as Dictionary).is_empty() and hung[0] == hung[1],
			"a worn kit is fitted to the body on another core, each piece moved as far as at once (%d pieces of kit)" % kit.size())


static func _check_letters(t: Node) -> void:
	var words := "KEEP OUT"
	var size := 87
	var art := Node3D.new()
	t.add_child(art)
	Look.spread_dressing = true
	var there: bool = await Look.letters(art, words, size)
	Look.spread_dressing = false
	var face: RID = HoloText.font().get_rids()[0]
	var server := TextServerManager.get_primary_interface()
	var missing := 0
	for outline: int in [0, HoloText.outline_of(size)]:
		var drawn := server.font_get_glyph_list(face, Vector2i(size, outline))
		for letter in words.replace(" ", ""):
			var glyph := server.font_get_glyph_index(face, size, letter.unicode_at(0), 0)
			missing += int(not Array(drawn).any(func(id: int) -> bool: return id & 0xffffff == glyph))
	t.check(there and missing == 0, "a sign's letters are drawn ahead of it, and their outlines (%d missing)" % missing)
	var sign := Label3D.new()
	sign.text = words
	sign.font_size = size
	sign.outline_size = 4
	art.add_child(sign)
	Look.dress_label_now(sign)
	t.check(sign.outline_size == HoloText.outline_of(size) and sign.font == HoloText.font(),
			"and it is dressed in the step that makes it, at the size they were drawn")
	art.free()


## A place left while its numbers are being worked out.
static func _check_gone(t: Node) -> void:
	Look.spread_dressing = true
	var art := Node3D.new()
	t.add_child(art)
	var answers := []
	var ask := func() -> void: answers.append(await Look.off_thread(art, func() -> int: return 5))
	var letters := func() -> void: answers.append(await Look.letters(art, "GONE", 91))
	var asked := []
	_held(func() -> void:
		ask.call()
		asked.append(Look.is_dressing())
		letters.call()
		art.free())
	await _until(t, func() -> bool: return answers.size() == 2)
	Look.spread_dressing = false
	t.check(asked == [true] and answers.has(null) and answers.has(false), "whoever asked for a place that is gone hears so")
	t.check(not Look.is_dressing(), "and nothing is left waiting for it")


## A worker still at it when the game's scripts are let go hung the game as
## it quit.
static func _check_quit(t: Node) -> void:
	var mapped := []
	var worked := []
	var answers := []
	Look.spread_dressing = true
	var map := func() -> void:
		OS.delay_msec(80)
		mapped.append(true)
	var job := func() -> int:
		OS.delay_msec(80)
		worked.append(true)
		return 5
	Look.prepare_ahead("nowhere", map)
	var ask := func() -> void: answers.append(await Look.off_thread(t, job))
	ask.call()
	Look.finish_jobs()
	t.check(mapped.size() == 1 and worked.size() == 1, "quitting waits for what other cores are still at")
	await _until(t, func() -> bool: return not answers.is_empty())
	t.check(answers == [5], "and whoever asked is still answered")
