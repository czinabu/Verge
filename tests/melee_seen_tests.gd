extends RefCounted
## A blow has to be seen from behind the one who throws it: the player's own
## third-person camera looks over their back, and a short blade swung in front
## of the chest is hidden by it. Each blow of a weapon listed here is thrown on
## the Test Range and measured from that camera: whether the weapon or the fist
## holding it is clear of the trunk and the head as it lands, and for how much
## of the blow (docs/systems/melee.md, "A blow is staged for the camera").

## item -> the least share of a blow (its swing, from drawn to followed
## through) the weapon has to show.
const SHOWN := {"knife_gutter": 0.65}
## How far (m) the trunk reaches out from the line up its middle and the head
## from its own, and how far past them counts as clear.
const TRUNK := 0.17
const HEAD := 0.12
const CLEAR := 0.03


static func run(t: Node) -> void:
	print("Blows seen from the third-person camera")
	Look.enabled = true
	for item: String in SHOWN:
		await _weapon(t, item)
	Look.enabled = false


static func _weapon(t: Node, item: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [item])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(10)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	p._draw_weapon(0)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process_input(false)
	controller.view_mode = PlayerController.ViewMode.THIRD
	await t.frames(90)
	var blade := p.get_active_weapon() as MeleeWeapon
	var clips: Node = p.get_node("Skin").clips
	var skeleton: Skeleton3D = clips.skeleton
	var model := blade.visual.get_node("Model") as Node3D
	var line: Array = model.get_meta("edge_line")
	# (Read as shown: between two poses the skeleton has the gait's own.)
	var bones := {}
	var note := func() -> void:
		for bone: String in ["Hips", "Neck", "Head", "Wrist.R"]:
			bones[bone] = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))).origin
	skeleton.skeleton_updated.connect(note)
	# Three taps, a held heavy, a tap and a hold, and two taps and a hold.
	for move: Array in [[[0, 14, 28], -1], [[], 0], [[0], 14], [[0, 14], 28]]:
		await t.frames(70)
		var blows := {}
		var held_from: int = move[1]
		for tick in 120:
			p.cmd.primary_pressed = tick in (move[0] as Array) or tick == held_from
			p.cmd.primary = held_from >= 0 and tick >= held_from and tick < held_from + 36
			if tick == held_from:
				# (A finish is earned by blows that land, and nobody is here.)
				blade.string_hits = blade.combo_step
			await t.frames(1)
			var marks: Dictionary = clips._marks.get(clips.clip, {})
			if not marks.has("hit") or clips.frame <= float(marks["lead"]) or clips.frame > float(marks["follow_end"]) + 1.0:
				continue
			var blow: Dictionary = blows.get_or_add(clips.clip, {"of": 0, "shown": 0, "off": INF, "at_hit": false})
			var eye: Vector3 = controller.camera.global_position
			var clear := -INF
			for point: Vector3 in [model.global_transform * (line[0] as Vector3), model.global_transform * (line[1] as Vector3), bones["Wrist.R"]]:
				clear = maxf(clear, minf(_apart(eye, point, bones["Hips"], bones["Neck"]) - TRUNK,
						_apart(eye, point, bones["Head"], bones["Head"] + Vector3.UP * 0.15) - HEAD))
			blow.of += 1
			blow.shown += int(clear > CLEAR)
			var off := absf(clips.frame - float(marks["hit"]))
			if off < blow.off:
				blow.off = off
				blow.at_hit = clear > CLEAR
		p.cmd.primary = false
		for clip: String in blows:
			var blow: Dictionary = blows[clip]
			var share: float = float(blow.shown) / blow.of
			t.check(blow.at_hit and share >= float(SHOWN[item]), "%s: %s shows past the body from behind (%d%% of it, %s as it lands)"
					% [item, clip, roundi(share * 100.0), "seen" if blow.at_hit else "hidden"])
	skeleton.skeleton_updated.disconnect(note)
	raid.queue_free()
	await t.frames(2)


## How near the line of sight from `eye` to `point` comes to the line `a` to `b`.
static func _apart(eye: Vector3, point: Vector3, a: Vector3, b: Vector3) -> float:
	var near := Geometry3D.get_closest_points_between_segments(eye, point, a, b)
	return near[0].distance_to(near[1])
