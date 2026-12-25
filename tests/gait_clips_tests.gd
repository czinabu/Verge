extends RefCounted
## The run and sprint keyed in Blender (`tools/blender/clips/gait.py`):
## every body build has them, and a dressed person runs on them in place of
## the library's (`Look.use_gait`), trimmed to the tracks a body clip keeps
## and marked grounded so `Locomotion`'s settle leaves them whole. How they
## move is measured by `tests/run_feel_tests.gd`.


const Human := preload("res://core/visual/human.gd")


static func run(t: Node) -> void:
	print("Run and sprint keyed in Blender")
	for build: String in Human.BUILDS:
		var found: Dictionary = Look.melee_clips("gait", build)
		var all := not found.is_empty()
		for clip: String in Look.GAIT_CLIPS:
			all = all and found["anims"].has(Look.GAIT_CLIPS[clip])
		t.check(all, "body build '%s' has the keyed run and sprint" % build)
		var low: Dictionary = Look.melee_clips("crouch", build)
		var every := not low.is_empty()
		for clip: String in Look.CROUCH_CLIPS:
			every = every and low["anims"].has(Look.CROUCH_CLIPS[clip])
		t.check(every, "body build '%s' has the keyed crouch and slide" % build)
		var jump: Dictionary = Look.melee_clips("jump", build)
		t.check(not jump.is_empty() and Look.JUMP_CLIPS.values().all(func(clip: String) -> bool: return jump["anims"].has(clip)),
				"body build '%s' has the keyed jump, fall and landings" % build)
	var was := Look.enabled
	Look.enabled = true
	for build: String in ["m", "f"]:
		var appearance: Dictionary = Human.for_name("Runner")
		appearance["build"] = build
		var rig: Node3D = Human.build(Look, appearance)
		if rig == null:
			t.check(false, "a '%s' body is built" % build)
			continue
		var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for clip: String in Look.GAIT_CLIPS.keys() + Look.CROUCH_CLIPS.keys() + Look.JUMP_CLIPS.keys():
			var anim: Animation = player.get_animation(clip) if player and player.has_animation(clip) else null
			t.check(anim != null and anim.has_meta("grounded"), "a '%s' body's %s is the keyed one" % [build, clip])
			var trimmed := anim != null
			if anim != null:
				for track in anim.get_track_count():
					var bone := String(anim.track_get_path(track)).get_slice(":", 1)
					var type := anim.track_get_type(track)
					trimmed = trimmed and bone != "Root" and type != Animation.TYPE_SCALE_3D \
							and (type != Animation.TYPE_POSITION_3D or bone == "Hips")
			t.check(trimmed, "a '%s' body's %s keeps only turns and the hips' place" % [build, clip])
		rig.free()
	Look.enabled = was
