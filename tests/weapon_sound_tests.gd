extends RefCounted
## Weapon sounds (`Sfx.shot`, `assets/sounds/weapons/`): every gun has a voice
## of its own that fits what it is, with takes for the open, a passage, a room,
## a hall and far off; the place is told from what is built round the shot, and
## far off gives way to the far take. Spent cases ring by the ground they land on. The sounds are a view, so only their rules and files
## are checked here.


static func run(t: Node) -> void:
	print("Weapon sounds")
	_check_voices(t)
	_check_files(t)
	_check_far(t)
	await _check_places(t)
	await _check_cases(t)
	_check_quiet_headless(t)


## Every firearm names a voice that exists, and no two guns share one (a
## gun's crafted Mks keep its own): a fight can be read by ear.
static func _check_voices(t: Node) -> void:
	var owner := {}
	var all_named := true
	var unique := true
	for id: String in ItemDB.all_ids():
		# Other checks register made-up guns ("test_..."); only real ones count.
		if not ItemDB.has_tag(id, "firearm") or id.begins_with("test_"):
			continue
		# A crafted Mk2 or Mk3 is the same gun as its Mk1 and keeps its voice.
		if int(ItemDB.item_stats(id).get("tier", 1)) > 1:
			continue
		var voice := Sfx.gun_voice(str(ItemDB.item_stats(id).get("shot_sound", "shot")))
		if not Sfx.GUN_VOICES.has(voice):
			all_named = false
			print("  %s has no gun voice (%s)" % [id, voice])
		if owner.has(voice):
			unique = false
			print("  %s and %s share %s" % [id, owner[voice], voice])
		owner[voice] = id
	t.check(all_named, "every firearm's shot sound is a gun voice")
	t.check(unique, "no two firearms share a voice")
	t.check(Sfx.gun_voice("shot") in Sfx.GUN_VOICES, "the plain old 'shot' still reaches a voice")


static func _check_files(t: Node) -> void:
	var missing: Array[String] = []
	for voice: String in Sfx.GUN_VOICES:
		for place: String in Sfx.PLACES + ["far"]:
			for i in (2 if place == "far" else 3):
				var path := Sfx.WEAPON_DIR + "%s_%s_%d.ogg" % [voice, place, i + 1]
				if not ResourceLoader.exists(path):
					missing.append(path)
	for sound: String in Sfx.WEAPON_ONE_SHOTS:
		if not ResourceLoader.exists(Sfx.WEAPON_DIR + sound + ".ogg"):
			missing.append(sound)
	t.check(missing.is_empty(), "every gun voice has its takes for every place and far off (%s)" % [missing])
	var takes := Sfx._takes("shot_carbine_out", 3) as AudioStreamRandomizer
	t.check(takes != null and takes.streams_count == 3
			and takes.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS,
			"a voice's takes play in turn at random, never the same one twice running")


static func _check_far(t: Node) -> void:
	t.check(Sfx.far_share(5.0) == 0.0 and Sfx.far_share(Sfx.FAR_FROM) == 0.0,
			"close by, only the full shot is heard")
	t.check(Sfx.far_share(Sfx.FAR_ONLY + 50.0) == 1.0, "far off, only the far take")
	var mid := Sfx.far_share((Sfx.FAR_FROM + Sfx.FAR_ONLY) * 0.5)
	t.check(mid > 0.3 and mid < 0.7, "and in between the two blend (%.2f)" % mid)


## Where a shot goes off, told from what is built round it: a passage, a room
## and a hall each have takes of their own.
static func _check_places(t: Node) -> void:
	var holder := Node3D.new()
	t.add_child(holder)
	# A slab with no walls, a tunnel, a room, a hangar, and a bridge far
	# overhead: each its own spot, tried at eye height.
	_box(holder, Vector3(0, 1004, 0), Vector3(10, 0.5, 10))
	_room(holder, Vector3(100, 1000, 0), Vector3(3, 3, 60))
	_room(holder, Vector3(200, 1000, 0), Vector3(8, 3.5, 7))
	_room(holder, Vector3(300, 1000, 0), Vector3(30, 14, 40))
	_box(holder, Vector3(400, 1020, 0), Vector3(12, 1, 12))
	await t.frames(3)
	var world := holder.get_world_3d()
	var eyes := Vector3.UP * 1.6
	t.check(Sfx.place_at(world, Vector3(0, 1000, 0)) == "in", "a shot under a roof is an indoor shot")
	t.check(Sfx.place_at(world, Vector3(30, 1000, 0)) == "out", "the same shot in the open is not")
	t.check(Sfx.place_at(world, Vector3(0, 1006, 0)) == "out", "nor one fired standing on the roof")
	t.check(Sfx.place_at(world, Vector3(100, 1000, 0) + eyes) == "tight", "a tunnel is a passage")
	t.check(Sfx.place_at(world, Vector3(200, 1000, 0) + eyes) == "in", "a room is a room")
	t.check(Sfx.place_at(world, Vector3(300, 1000, 0) + eyes) == "hall", "a hangar is a hall, its roof however high")
	t.check(Sfx.place_at(world, Vector3(305, 1000, 12) + eyes) == "hall", "and stays one off its middle")
	t.check(Sfx.place_at(world, Vector3(400, 1000, 0) + eyes) == "out", "a bridge far overhead is still the open")
	holder.queue_free()
	await t.frames(1)


## A case lands with the voice of the ground under it, softer the slower it
## falls, and one thrown in flight lands on nothing.
static func _check_cases(t: Node) -> void:
	var missing: Array[String] = []
	for case: String in Sfx.CASES:
		for ground: String in Sfx.CASE_GROUNDS:
			for i in 3:
				var path := Sfx.WEAPON_DIR + "case_%s_%s_%d.ogg" % [case, ground, i + 1]
				if not ResourceLoader.exists(path):
					missing.append(path)
	t.check(missing.is_empty(), "every spent case has its takes for each ground (%s)" % [missing])
	var thrown := true
	for fx: String in ShotFx.FAMILIES:
		for key: String in ["casing", "spill"]:
			var case := str(ShotFx.FAMILIES[fx].get(key, ""))
			thrown = thrown and (case == "" or case in Sfx.CASES)
	t.check(thrown, "every case a gun throws has a voice")
	var grounds := true
	for kind: String in StruckGround.KINDS:
		grounds = grounds and Sfx.CASE_BY_GROUND.get(kind, "") in Sfx.CASE_GROUNDS
	t.check(grounds, "and every kind of ground answers it")
	var holder := Node3D.new()
	t.add_child(holder)
	var plate := _box(holder, Vector3(0, 1000, 0), Vector3(6, 0.5, 6))
	plate.set_meta(StruckGround.META, "metal")
	await t.frames(3)
	var world := holder.get_world_3d()
	t.check(Sfx.case_voice("rifle", world, Vector3(0, 1000.27, 0)) == "case_rifle_metal", "on a steel deck it rings off steel")
	plate.set_meta(StruckGround.META, "snow")
	t.check(Sfx.case_voice("shell", world, Vector3(0, 1000.27, 0)) == "case_shell_soft", "in snow it only pats")
	t.check(Sfx.case_voice("rifle", world, Vector3(0, 1010, 0)) == "", "thrown in flight, it lands on nothing")
	t.check(Sfx.case_db(5.0) > Sfx.case_db(1.6) + 6.0, "its second bounce is well under its first")
	holder.queue_free()
	await t.frames(1)


static func _box(holder: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	holder.add_child(body)
	body.global_position = at
	return body


## Four walls and a roof round `size` of clear space standing on `at`.
static func _room(holder: Node3D, at: Vector3, size: Vector3) -> void:
	var mid := at + Vector3.UP * size.y * 0.5
	for side: float in [-1.0, 1.0]:
		_box(holder, mid + Vector3(side * (size.x * 0.5 + 0.25), 0, 0), Vector3(0.5, size.y, size.z))
		_box(holder, mid + Vector3(0, 0, side * (size.z * 0.5 + 0.25)), Vector3(size.x, size.y, 0.5))
	_box(holder, at + Vector3.UP * (size.y + 0.25), Vector3(size.x, 0.5, size.z))


## Headless (a server, the tests) every sound call is a quiet no-op.
static func _check_quiet_headless(t: Node) -> void:
	Sfx.shot("shot_carbine", Vector3.ZERO, null, false)
	Sfx.shot("no_such_voice", Vector3.ZERO, null, true)
	t.check(Sfx.place_of(null, Vector3.ZERO) == "out", "nothing is looked up for a sound on a server")
