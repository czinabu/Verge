extends RefCounted
## The portals' sounds (`PortalSound`, `docs/systems/audio.md`): which one a
## ring makes when, from its age alone. Headless `Sfx` stays silent, so these
## run the rules and check the files. The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Portal sounds")
	_files(t)
	_cues(t)
	_hum(t)
	await _headless(t)


static func _files(t: Node) -> void:
	var missing: Array[String] = []
	for sound: String in Sfx.PORTAL_PIECES + ["portal_hum"]:
		if not ResourceLoader.exists(Sfx.WORLD_DIR + sound + ".ogg"):
			missing.append(sound)
	t.check(missing.is_empty() and "portal_hum" in Sfx.WORLD_LOOPS, "every portal sound is there, the hum a loop %s" % [missing])
	var opening := load(Sfx.WORLD_DIR + "portal_open.ogg") as AudioStream
	t.check(opening != null and opening.get_length() > PortalSound.OPEN_LEAD, "a ring's opening outlasts its bloom")


## Runs `portal` through its life a tick at a time and returns each sound it
## makes as [sound, age].
static func _life(portal: Portal, hold_at := -1.0, ticks := 2400) -> Array:
	var sound := PortalSound.new()
	var out := []
	for i in ticks:
		portal.tick(1.0 / 60.0)
		if hold_at >= 0.0:
			portal.age = minf(portal.age, hold_at)
		var cue := sound.cue(portal.age, portal.unfold_time, portal.time_left(), portal.fold_time)
		if cue != "":
			out.append([cue, portal.age])
		if not portal.is_open():
			break
	sound.free()
	return out


static func _cues(t: Node) -> void:
	var quick := Portal.new()
	var heard := _life(quick)
	t.check(heard.size() == 2 and heard[0][0] == "portal_open" and heard[1][0] == "portal_close",
			"a ring is heard opening once and folding once")
	t.check(heard.size() == 2 and float(heard[0][1]) < 0.2 and absf(float(heard[1][1]) - (quick.open_time - quick.fold_time)) < 0.05,
			"at once as it opens, and as it starts to fold")
	quick.free()
	var slow := Portal.new()
	slow.set_unfold(15.0)
	heard = _life(slow)
	t.check(not heard.is_empty() and heard[0][0] == "portal_open"
			and absf(float(heard[0][1]) + PortalSound.OPEN_LEAD - slow.unfold_time) < 0.05,
			"a ring out of a world blooms as the sign-out's countdown ends")
	slow.free()
	var held := Portal.new()
	held.set_unfold(3.0)
	heard = _life(held, held.open_time - held.fold_time)
	t.check(heard.size() == 1 and heard[0][0] == "portal_open", "a ring held open for someone never sounds like it is folding")
	held.free()
	var late := Portal.new()
	late.age = 5.0
	heard = _life(late)
	t.check(heard.size() == 1 and heard[0][0] == "portal_close", "one already open when you arrive is not heard opening")
	late.free()


static func _hum(t: Node) -> void:
	var sound := PortalSound.new()
	var shut := sound.hum_voice(0.0)
	var half := sound.hum_voice(0.5)
	var open := sound.hum_voice(1.0)
	t.check(shut.y < -60.0 and half.y > shut.y and open.y > half.y and is_equal_approx(open.y, sound.hum_db),
			"the hum rises with the ring, from nothing")
	t.check(shut.x < half.x and half.x < open.x, "winding up as it opens")
	sound.free()


static func _headless(t: Node) -> void:
	var portal := Portal.new()
	t.add_child(portal)
	await t.frames(3)
	var gate := Node3D.new()
	t.add_child(gate)
	if DisplayServer.get_name() == "headless":
		t.check(not portal.has_node("PortalSound") and PortalSound.standing(gate, Vector3.ZERO, 10.0, -20.0) == null,
				"a headless server gives no portal a sound")
	portal.queue_free()
	gate.queue_free()
	await t.frames(2)
