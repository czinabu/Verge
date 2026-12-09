extends RefCounted
## The breathing stand keyed in Blender (`tools/blender/clips/stance.py`):
## every body build has it, a dressed person stands in it in place of the
## still "Idle_Stand" (`Look.use_gait`, `Look.STANCE_CLIPS`), and it keeps
## the stand's pose: the hips never move, the chest does, and the loop ends
## where it began.


const Human := preload("res://core/visual/human.gd")


static func _rotation_at(anim: Animation, bone: String, time: float) -> Quaternion:
	for track in anim.get_track_count():
		if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D \
				and String(anim.track_get_path(track)).get_slice(":", 1) == bone:
			return anim.rotation_track_interpolate(track, time)
	return Quaternion.IDENTITY


static func _hips_at(anim: Animation, time: float) -> Vector3:
	for track in anim.get_track_count():
		if anim.track_get_type(track) == Animation.TYPE_POSITION_3D \
				and String(anim.track_get_path(track)).get_slice(":", 1) == "Hips":
			return anim.position_track_interpolate(track, time)
	return Vector3.ZERO


static func run(t: Node) -> void:
	print("Breathing stand keyed in Blender")
	for build: String in Human.BUILDS:
		var found: Dictionary = Look.melee_clips("stance", build)
		var all := not found.is_empty()
		for clip: String in Look.STANCE_CLIPS:
			all = all and found["anims"].has(Look.STANCE_CLIPS[clip])
		t.check(all, "body build '%s' has the breathing stand" % build)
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
		var anim: Animation = player.get_animation("Idle_Stand") if player and player.has_animation("Idle_Stand") else null
		var keyed: Animation = Look.melee_clips("stance", build).get("anims", {}).get("Verge_Idle")
		t.check(anim != null and anim == keyed, "a '%s' body's stand is the breathing one" % build)
		if anim == null:
			rig.free()
			continue
		t.check(absf(anim.length - 8.0) < 0.05, "the stand's loop is 8 s (%.2f)" % anim.length)
		var half := anim.length * 0.25
		# A breath turns the chest; the hips (and so the feet) stay put.
		var chest := _rotation_at(anim, "Chest", 0.0).angle_to(_rotation_at(anim, "Chest", half))
		t.check(chest > 0.004 and chest < 0.05, "the chest moves with a breath, a little (%.4f rad)" % chest)
		# Every bone the run keys, the stand keys too, the still ones as
		# well (the import keeps tracks that never change): a bone it left
		# out kept the run's pose and snapped on the way in and out.
		var run: Animation = player.get_animation("Run") if player.has_animation("Run") else null
		var missing: Array[String] = []
		if run != null:
			var have := {}
			for track in anim.get_track_count():
				have[String(anim.track_get_path(track)) + str(anim.track_get_type(track))] = true
			for track in run.get_track_count():
				var key := String(run.track_get_path(track)) + str(run.track_get_type(track))
				if not have.has(key):
					missing.append(String(run.track_get_path(track)).get_slice(":", 1))
		t.check(run != null and missing.is_empty(), "the stand keys every bone the run does (missing %s)" % [missing])
		var hips := _hips_at(anim, 0.0).distance_to(_hips_at(anim, half))
		t.check(hips < 0.001, "the hips stand still through a breath (%.4f)" % hips)
		var ends := 0.0
		for bone: String in ["Chest", "Neck", "Head", "UpperArm.L", "UpperArm.R", "Shoulder.L", "Shoulder.R"]:
			ends = maxf(ends, _rotation_at(anim, bone, 0.0).angle_to(_rotation_at(anim, bone, anim.length)))
		t.check(ends < 0.002, "the loop ends where it began (%.4f rad)" % ends)
		var trimmed := true
		for track in anim.get_track_count():
			var bone := String(anim.track_get_path(track)).get_slice(":", 1)
			var type := anim.track_get_type(track)
			trimmed = trimmed and bone != "Root" and type != Animation.TYPE_SCALE_3D \
					and (type != Animation.TYPE_POSITION_3D or bone == "Hips")
		t.check(trimmed, "the stand keeps only turns and the hips' place")
		rig.free()
	Look.enabled = was
