extends RefCounted
## Armor heard as it is worn (`Footsteps.FRAME_VOICES`) and as it goes on
## (`FrameDrawIn`): every frame has a voice, a heavier one is louder and
## lower, and only a frame changed on a body already in view draws in.

const ActorSkin := preload("res://core/visual/actor_skin.gd")
const FrameDrawIn := preload("res://core/visual/frame_draw_in.gd")


static func run(t: Node) -> void:
	print("Armor heard: a step in each frame, one put on")
	_check_voices(t)
	await _check_body(t)


static func _check_voices(t: Node) -> void:
	var silent: Array[String] = []
	for look: String in ActorSkin.FRAME_STYLES:
		var voice := "wear_" + str(Footsteps.FRAME_VOICES.get(look, ""))
		if voice not in Sfx.WORLD_VOICES or not ResourceLoader.exists(Sfx.WORLD_DIR + voice + "_1.ogg"):
			silent.append(look)
	t.check(silent.is_empty(), "every frame look has a voice in the step %s" % [silent])
	var light: Array = Footsteps.FRAME_STEP["light"]
	var medium: Array = Footsteps.FRAME_STEP["medium"]
	var heavy: Array = Footsteps.FRAME_STEP["heavy"]
	t.check(light[0] < medium[0] and medium[0] < heavy[0] and light[1] < heavy[1] and heavy[2] < light[2],
			"heavier armor steps louder and lower")
	for id: String in ["", "plate_light", "frame_trooper", "frame_bulwark"]:
		var sound := FrameDrawIn.sound_for(id)
		t.check(sound in Sfx.WORLD_VOICES and ResourceLoader.exists(Sfx.WORLD_DIR + sound + "_1.ogg"),
				"changing to '%s' has its sound (%s)" % [id, sound])
	t.check(FrameDrawIn.sound_for("frame_bulwark") == "armor_on_heavy" and FrameDrawIn.sound_for("") == "armor_off",
			"by the frame's weight, or coming off")


static func _check_body(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	await t.frames(3)
	var p := raid.player
	var skin: Node = p.get_node_or_null("Skin")
	t.check(skin != null, "the body is dressed")
	if skin == null:
		raid.queue_free()
		Look.enabled = was
		return
	# Posed only by hand here, so the seconds are the test's own.
	skin.set_process(false)
	var on: FrameDrawIn = skin.frame_draw_in
	on._age = 0.0
	Loadout.wear_frame(p, "frame_trooper")
	skin._process(0.02)
	t.check(not on.running(), "a body just come into the game is simply dressed")
	t.check(Footsteps.frame_worn(p) == ["plates", "medium"], "it steps in plates")
	on._age = 5.0
	Loadout.wear_frame(p, "frame_ronin")
	skin._process(0.02)
	t.check(on.running() and on.done(FrameDrawIn.CHEST) == 0.0, "one put on later draws in")
	t.check(Footsteps.frame_worn(p)[0] == "lacquer", "and is heard in the step at once")
	skin._process(0.2)
	var part := func(bone: String) -> GeometryInstance3D:
		for held: Node in skin._frame_parts:
			if held is BoneAttachment3D and (held as BoneAttachment3D).bone_name.begins_with(bone):
				return held.find_children("*", "GeometryInstance3D", true, false)[0]
		return null
	var chest: GeometryInstance3D = part.call("Chest")
	var shin: GeometryInstance3D = part.call("LowerLeg")
	t.check(chest != null and shin != null and chest.transparency < 0.5 and shin.transparency == 1.0,
			"the chest comes before the legs")
	t.check(p.health.armor > 0.0, "the armor counts while it does")
	for k in 40:
		skin._process(0.02)
	var left := 0
	for held: Variant in skin._frame_parts + skin._frame_laid:
		if is_instance_valid(held):
			for node: Node in [held] + (held as Node).find_children("*", "GeometryInstance3D", true, false):
				if node is GeometryInstance3D and ((node as GeometryInstance3D).transparency != 0.0
						or (node as GeometryInstance3D).material_overlay != null):
					left += 1
	t.check(not on.running() and left == 0, "then every piece is whole, its light gone")
	Loadout.wear_frame(p, "")
	skin._process(0.02)
	t.check(not on.running() and Footsteps.frame_worn(p) == ["", ""], "taken off, nothing draws in and the step is bare")
	raid.queue_free()
	await t.frames(2)
	Look.enabled = was
