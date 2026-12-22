extends RefCounted
## Checks for the first person flight pass (Caleb's call): the limbs never
## sink into a flight rig, the rig is heard as worn in first person, the view
## bobs and leans with the flight, the watch throws up a hologram of the
## body, and the weather streaks across the visor at speed.
## Run from the main test runner. Nothing here starts a server.

const GameSettings := preload("res://core/settings/game_settings.gd")
const WeaponArmScript := preload("res://core/visual/weapon_arm.gd")
const RigModel := preload("res://core/visual/rig_model.gd")


static func run(t: Node) -> void:
	print("Flight immersion")
	await _test_takeoffs(t)
	await _test_limbs_clear(t)
	await _test_straps(t)
	await _test_rig_draws(t)
	await _test_worn_sound(t)
	await _test_view(t)
	_test_streaks(t)


static func _arena(t: Node) -> Node3D:
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = Vector3(3200, 0, -3200)
	var ground := StaticBody3D.new()
	ground.collision_layer = Actor.LAYER_WORLD
	var shape := BoxShape3D.new()
	shape.size = Vector3(60, 1, 60)
	var col := CollisionShape3D.new()
	col.shape = shape
	ground.add_child(col)
	ground.position = Vector3(0, -0.5, 0)
	arena.add_child(ground)
	return arena


## A dressed body in the air, its own physics off so the test sets what it
## does, built `build` ("m" or "f").
static func _flyer(t: Node, arena: Node3D, build: String, rig: String, frame := "frame_trooper") -> Actor:
	var p := Actor.new()
	p.set_meta("appearance", {"build": build})
	arena.add_child(p)
	Loadout.equip(p, [frame, rig] if frame != "" else [rig])
	p.ground_map = arena
	await t.frames(3)
	p.set_physics_process(false)
	p.global_position = arena.global_position + Vector3(0, 12, 0)
	# One step up off the floor, so the body knows it is in the air.
	p.velocity = Vector3.UP
	p.move_and_slide()
	p.airborne_time = 1.0
	return p


## The deepest any limb of `skin` sinks into its rig over `count` frames,
## read after every pose.
static func _worst(t: Node, skin: Node, step: Callable, count: int) -> float:
	var skeleton: Skeleton3D = skin.get("_skeleton")
	var worst := [0.0]
	var probe: SkeletonModifier3D = WeaponArmScript.Hook.new()
	probe.set("run", func() -> void:
		worst[0] = maxf(worst[0], float(skin.call("rig_intrusion"))))
	skeleton.add_child(probe)
	for i in count:
		step.call(i)
		await t.get_tree().process_frame
	probe.free()
	return worst[0]


## The back rigs' fitted straps are skinned to the body (Caleb saw them
## stretched and floating off it in flight): over the top of the shoulder
## they ride the shoulder bone, so in a glide and a takeoff, where the
## shoulders move off the chest, they keep the gap to it they had at rest,
## and they go when the rig does. Over armor the rig docks to the back
## plate instead: the straps clip on under its collar and never rise
## beside the neck (Caleb saw them stand up there off the collar's rim).
static func _test_straps(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	var worst := 0.0
	var moved := 0.0
	var where := ""
	for body: Array in [["m", ""], ["f", ""], ["m", "frame_trooper"], ["f", "frame_trooper"]]:
		var build: String = body[0]
		var frame: String = body[1]
		for rig: String in ["jetpack_mk1", "jetpack_mk3", "wings_glide"]:
			var p: Actor = await _flyer(t, arena, build, rig, frame)
			await t.frames(3)
			var skin := p.get_node_or_null("Skin")
			var skeleton: Skeleton3D = skin.get("_skeleton") if skin != null else null
			var straps: MeshInstance3D = skin.get("_fit_straps") if skin != null else null
			t.check(straps != null and is_instance_valid(straps) and straps.get_parent() == skeleton and straps.skin != null,
					"the %s's straps are skinned to the body (%s body)" % [rig, build])
			if straps == null or not is_instance_valid(straps) or skeleton == null:
				p.queue_free()
				continue
			var own := skin.get("_rig_back").get_node_or_null("Straps") as Node3D
			t.check(own != null and not own.visible, "the %s's stiff straps are hidden for the fitted ones" % rig)
			# The vertices riding a shoulder most, and their gap to it at rest.
			var arrays := straps.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var shoulders := [skeleton.find_bone("Shoulder.L"), skeleton.find_bone("Shoulder.R")]
			var riding := []
			for i in verts.size():
				if shoulders.has(bones[i * 4 + 1]) and weights[i * 4 + 1] > 0.45:
					riding.append(i)
			if frame != "":
				var neck := skeleton.get_bone_global_rest(skeleton.find_bone("Neck")).origin.y
				var high := -INF
				for q in verts:
					high = maxf(high, q.y)
				t.check(riding.is_empty() and high < neck - 0.04,
						"over armor the %s's straps clip on under the collar, below the neck (%s body, %.3f m under it)" % [rig, build, neck - high])
				Loadout.wear_rig(p, "")
				await t.frames(3)
				p.queue_free()
				await t.frames(2)
				continue
			t.check(riding.size() > 0, "the %s's straps ride the shoulders over their tops (%s body)" % [rig, build])
			var chest := skeleton.find_bone(skin.get("_def").get("back_bone", ""))
			var skin_res := straps.skin
			var binds := {}
			for b in skin_res.get_bind_count():
				binds[skin_res.get_bind_bone(b)] = skin_res.get_bind_pose(b)
			var f := p.flight
			f.is_gliding = rig == "wings_glide"
			f.is_hovering = rig != "wings_glide"
			f.is_thrusting = f.is_hovering
			var gaps := [0.0, 0.0]
			var back: Node3D = skin.get("_rig_back")
			var pack_rest: Vector3 = skeleton.get_bone_global_pose(chest).affine_inverse() * (skeleton.global_transform.affine_inverse() * back.global_position)
			var probe: SkeletonModifier3D = WeaponArmScript.Hook.new()
			probe.set("run", func() -> void:
				var chest_at := skeleton.get_bone_global_pose(chest)
				for i: int in riding:
					var bone := bones[i * 4 + 1]
					var w := weights[i * 4 + 1]
					var posed: Vector3 = (skeleton.get_bone_global_pose(chest) * binds[chest] * verts[i]) * (1.0 - w) \
							+ (skeleton.get_bone_global_pose(bone) * binds[bone] * verts[i]) * w
					var rest_gap := skeleton.get_bone_global_rest(bone).origin.distance_to(verts[i])
					gaps[0] = maxf(gaps[0], absf(posed.distance_to(skeleton.get_bone_global_pose(bone).origin) - rest_gap))
				# How far the pack swung off the chest: where straps hung on it went.
				var pack_now := chest_at.affine_inverse() * (skeleton.global_transform.affine_inverse() * back.global_position)
				gaps[1] = maxf(gaps[1], pack_now.distance_to(pack_rest)))
			skeleton.add_child(probe)
			for i in 40:
				p.velocity = -p.global_basis.z * (20.0 if f.is_gliding else 0.0)
				if i >= 20:
					skin.set("_takeoff", 0.7)
					skin.set("_takeoff_kind", RigModel.kind_for(rig))
				await t.get_tree().process_frame
			probe.free()
			if gaps[0] > worst:
				worst = gaps[0]
				where = "%s body, %s" % [build, rig]
			moved = maxf(moved, gaps[1])
			# Off with the rig, off with its straps.
			Loadout.wear_rig(p, "")
			await t.frames(3)
			t.check(not is_instance_valid(straps) and skin.get("_fit_straps") == null,
					"the %s's straps go with it (%s body)" % [rig, build])
			p.queue_free()
			await t.frames(2)
	print("  straps over the shoulder: %.3f m off their rest gap at worst (%s), the pack swung %.3f m off the chest" % [worst, where, moved])
	t.check(worst < 0.03, "the straps keep to the shoulders in flight and takeoff (%.3f m off at worst, %s)" % [worst, where])
	arena.queue_free()
	await t.frames(2)


## The rigs' detail (panel lines, bolts, vents, fins) is merged as the rig
## is hung, one mesh per material at each level that moves on its own, so a
## worn rig stays a few draws however much is drawn on it.
static func _test_rig_draws(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	var counts := []
	for rig: String in ["jetpack_mk1", "jetpack_mk3", "wings_glide", "boots_thruster", "wings_glide_mk3", "boots_thruster_mk3"]:
		var p: Actor = await _flyer(t, arena, "m", rig)
		var skin := p.get_node_or_null("Skin")
		var draws := 0
		for holder: Variant in skin.get("_rig_holders"):
			if is_instance_valid(holder):
				for m in (holder as Node).find_children("*", "MeshInstance3D", true, false):
					if (m as Node3D).is_visible_in_tree():
						draws += 1
		counts.append("%s %d" % [rig, draws])
		t.check(draws <= 28, "a worn %s is drawn in a few meshes (%d)" % [rig, draws])
		p.queue_free()
		await t.frames(2)
	print("  rig draws: ", ", ".join(counts))
	arena.queue_free()
	await t.frames(2)


## Every flight pose of every rig model, on both bodies: no part of an arm
## or a leg sinks into the pack, a spread wing or the other boot.
static func _test_limbs_clear(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	var worst_on := 0.0
	var worst_off := 0.0
	var where := ""
	var states := 0
	for build: String in ["m", "f"]:
		for rig: String in ["jetpack_mk1", "jetpack_mk3", "wings_glide", "boots_thruster"]:
			var p: Actor = await _flyer(t, arena, build, rig)
			var skin := p.get_node_or_null("Skin")
			if skin == null or skin.get("_skeleton") == null:
				t.check(false, "a dressed flyer has a skin (%s, %s)" % [build, rig])
				p.queue_free()
				continue
			var forward := -p.global_basis.z
			var f := p.flight
			var poses := _poses(rig)
			for pose: Dictionary in poses:
				for clear_on: bool in [false, true]:
					skin.set("rig_clear_on", clear_on)
					f.is_hovering = pose.get("hover", false)
					f.is_thrusting = pose.get("hover", false) or pose.get("thrust", false)
					f.is_gliding = pose.get("glide", false)
					f.is_boosting = pose.get("boost", false)
					f.is_skating = pose.get("skate", false)
					f.is_skimming = pose.get("skim", false)
					p.cmd = ActorCommand.new()
					p.cmd.move = pose.get("move", Vector2.ZERO)
					p.cmd.jump = pose.get("jump", false)
					p.cmd.descend = pose.get("descend", false)
					var speed: float = pose.get("speed", 0.0)
					var drop: float = pose.get("drop", 0.0)
					var turn: float = pose.get("turn", 0.0)
					var look_off: float = pose.get("look", 0.0)
					var yaw := p.rotation.y
					var takeoff: bool = pose.get("takeoff", false)
					var kind := RigModel.kind_for(rig)
					var step := func(i: int) -> void:
						p.rotation.y = yaw + turn * i + (look_off if i > 4 else 0.0)
						p.velocity = forward * speed + Vector3(0, -drop, 0)
						if takeoff:
							# Every moment of the rig's own takeoff.
							skin.set("_takeoff", 1.0 - i / 40.0)
							skin.set("_takeoff_kind", kind)
					var deep: float = await _worst(t, skin, step, 40)
					p.rotation.y = yaw
					if clear_on:
						states += 1
						if deep > worst_on:
							worst_on = deep
							where = "%s body, %s, %s: %s" % [build, rig, pose.name, skin.get("rig_worst")]
					else:
						worst_off = maxf(worst_off, deep)
			p.queue_free()
			await t.frames(2)
	print("  limbs into the rig: %.3f m at worst without the keep-clear pass, %.3f m with it (%s)" % [worst_off, worst_on, where])
	t.check(states >= 60, "every rig's flight poses on both bodies are tried (%d)" % states)
	t.check(worst_on < 0.01, "no limb sinks into a flight rig in any flight pose (deepest %.3f m: %s)" % [worst_on, where])
	arena.queue_free()
	await t.frames(2)
	Look.enabled = false


## Each rig takes off in a pose of its own as its flight lights up off
## the ground: the jets, the boots or the wings' launch.
static func _test_takeoffs(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	for rig: String in ["jetpack_mk1", "boots_thruster", "wings_glide"]:
		var p: Actor = await _flyer(t, arena, "m", rig)
		var skin := p.get_node("Skin")
		var f := p.flight
		p.airborne_time = 0.1
		await t.frames(2)
		if rig.begins_with("wings"):
			f.is_gliding = true
		else:
			f.is_thrusting = true
		var kind := RigModel.kind_for(rig)
		var peak := 0.0
		for i in 30:
			p.velocity = Vector3(0, 6, 0)
			await t.get_tree().process_frame
			peak = maxf(peak, float(skin.call("takeoff_weight")))
		t.check(String(skin.get("_takeoff_kind")) == kind and peak > 0.9,
				"the %s takes off in its own pose (%.2f in)" % [kind, peak])
		for i in 60:
			await t.get_tree().process_frame
		t.check(float(skin.call("takeoff_weight")) == 0.0, "and the %s's flight pose takes over after" % kind)
		# The watch says how this rig flies, the first few takeoffs only.
		var hud := Hud.new()
		var said: Array[String] = []
		for k in 5:
			p.airborne_time = 0.1
			f.is_gliding = rig.begins_with("wings")
			f.is_thrusting = not rig.begins_with("wings")
			hud._rig_takeoff_tip(p)
			f.is_gliding = false
			f.is_thrusting = false
			hud._rig_takeoff_tip(p)
		for m: Dictionary in hud._messages:
			said.append(m.text)
		var keys := "W dives, S climbs" if kind == "wings" else ("right mouse hovers" if kind == "jetpack" else "kicks")
		t.check(said.size() == hud.takeoff_tips and said[0].contains(keys),
				"taking off, the watch shows the %s's controls, the first %d times only (%s)" % [kind, said.size(), said[0] if said.size() > 0 else ""])
		hud.free()
		p.queue_free()
		await t.frames(2)
	arena.queue_free()
	await t.frames(2)
	Look.enabled = false


## The flight poses each kind of rig flies in.
static func _poses(rig: String) -> Array:
	var out := []
	out.append({"name": "taking off", "takeoff": true, "hover": rig.begins_with("jetpack"), "glide": rig.begins_with("wings"),
			"thrust": not rig.begins_with("wings"), "speed": 4.0, "drop": -6.0})
	if rig.begins_with("jetpack"):
		out.append({"name": "hovering", "hover": true})
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				if x != 0 or y != 0:
					out.append({"name": "hover stick %d,%d" % [x, y], "hover": true, "move": Vector2(x, y), "speed": 6.0 * y})
		out.append({"name": "climbing", "hover": true, "jump": true})
		out.append({"name": "dropping", "hover": true, "descend": true})
		out.append({"name": "turning left", "hover": true, "turn": 0.06, "speed": 8.0})
		out.append({"name": "turning right", "hover": true, "turn": -0.06, "speed": 8.0})
		out.append({"name": "boosting", "thrust": true, "boost": true, "speed": 20.0})
	elif rig.begins_with("wings"):
		out.append({"name": "gliding", "glide": true, "speed": 20.0, "drop": 3.0})
		out.append({"name": "leading left", "glide": true, "speed": 20.0, "drop": 3.0, "look": 0.6})
		out.append({"name": "leading right", "glide": true, "speed": 20.0, "drop": 3.0, "look": -0.6})
		out.append({"name": "diving", "glide": true, "speed": 28.0, "drop": 8.0, "move": Vector2(0, 1)})
		out.append({"name": "diving into a turn", "glide": true, "speed": 28.0, "drop": 8.0, "move": Vector2(0, 1), "look": 0.6})
		out.append({"name": "pulling up", "glide": true, "speed": 24.0, "drop": -4.0, "move": Vector2(0, -1)})
		out.append({"name": "pulling up into a turn", "glide": true, "speed": 24.0, "drop": -4.0, "move": Vector2(0, -1), "look": -0.6})
		out.append({"name": "stalling", "glide": true, "speed": 6.0, "drop": 6.0, "move": Vector2(0, -1)})
		out.append({"name": "boosting", "glide": true, "boost": true, "speed": 30.0})
		out.append({"name": "banking hard", "glide": true, "speed": 24.0, "turn": 0.05, "look": 0.6})
	else:
		out.append({"name": "skating", "skate": true, "speed": 14.0})
		out.append({"name": "carving left", "skate": true, "speed": 14.0, "move": Vector2(-1, 1), "turn": 0.05})
		out.append({"name": "carving right", "skate": true, "speed": 14.0, "move": Vector2(1, 1), "turn": -0.05})
		out.append({"name": "skimming", "skim": true, "thrust": true, "speed": 10.0})
		out.append({"name": "thrusting up", "thrust": true, "jump": true})
		for x in [-1, 1]:
			out.append({"name": "thrust stick %d" % x, "thrust": true, "move": Vector2(x, 0)})
		out.append({"name": "turning", "thrust": true, "turn": 0.06, "speed": 6.0})
	return out


## In first person the worn rig is heard whole, not swinging round the ears.
static func _test_worn_sound(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	var p: Actor = await _flyer(t, arena, "m", "jetpack_mk1")
	var skin := p.get_node("Skin")
	var voice := skin.get_node_or_null("RigVoice") as AudioStreamPlayer3D
	if voice == null:
		# With no sound files loaded (headless), a stand-in voice.
		voice = AudioStreamPlayer3D.new()
		skin.add_child(voice)
		skin.set("_rig_voice", voice)
	if voice != null:
		skin.set("worn_view", true)
		skin.call("_update_rig_voice", true)
		var worn_pan := voice.panning_strength
		var worn_fall := voice.attenuation_model
		skin.set("worn_view", false)
		skin.call("_update_rig_voice", true)
		t.check(worn_pan < 0.5 and worn_fall == AudioStreamPlayer3D.ATTENUATION_DISABLED,
				"worn in first person, the rig's roar barely pans and does not fall off with the ear's distance")
		t.check(voice.panning_strength == 1.0 and voice.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
				"seen from outside, it is heard from where it is")
	p.queue_free()
	arena.queue_free()
	await t.frames(2)
	Look.enabled = false


## The view: it leans into a turn, bobs with the push, and the watch's
## hologram is up in first person flight only, and only with its setting on.
static func _test_view(t: Node) -> void:
	Look.enabled = true
	var arena := _arena(t)
	var p: Actor = await _flyer(t, arena, "m", "jetpack_mk1")
	var skin := p.get_node("Skin")
	p.flight.is_hovering = true
	p.flight.is_thrusting = true
	var controller := PlayerController.new()
	controller.setup(p)
	arena.add_child(controller)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	await t.frames(2)
	# Turning hard: the body leads into it, and so does the view.
	skin.set("_lead_turn", 1.0)
	skin.set("_lead_w", 1.0)
	var lean := float(skin.call("flight_lean"))
	t.check(lean > 0.05, "turning, a hovering body leans into the turn (%.2f rad)" % lean)
	# A hard push up sinks the eyes, and they spring back.
	var bobbed := 0.0
	for i in 20:
		p.velocity = Vector3(0, i * 1.0, 0)
		controller._update_flight_bob(skin, 1.0, 1.0 / 60.0)
		bobbed = minf(bobbed, controller._flight_bob)
	t.check(bobbed < -0.005 and bobbed > -float(controller.flight_bob_max) - 0.001,
			"a push up sinks the eyes a little (%.3f m), never more than the most" % bobbed)
	for i in 120:
		p.velocity = Vector3(0, 19, 0)
		controller._update_flight_bob(skin, 0.0, 1.0 / 60.0)
	t.check(absf(controller._flight_bob) < 0.004, "with no flight, the eyes settle back (%.3f m)" % controller._flight_bob)
	# The hologram.
	t.check(FlightHolo.flying(p), "a hovering body is flying for the hologram")
	var was := GameSettings.flight_hologram
	GameSettings.flight_hologram = true
	t.check(FlightHolo.wanted(p, controller, false), "the hologram is up flying in first person")
	t.check(not FlightHolo.wanted(p, controller, true), "but not with a card in front of the eyes")
	controller.view_mode = PlayerController.ViewMode.THIRD
	controller._cam_dist = 3.0
	t.check(not FlightHolo.wanted(p, controller, false), "nor in third person, where the body itself is seen")
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller._cam_dist = 0.0
	GameSettings.flight_hologram = false
	t.check(not FlightHolo.wanted(p, controller, false), "and the phone's setting turns it off")
	GameSettings.flight_hologram = was
	var holo := FlightHolo.new()
	arena.add_child(holo)
	var camera := Camera3D.new()
	arena.add_child(camera)
	camera.global_position = p.get_eye_position()
	camera.current = true
	for i in 6:
		holo.update(p, camera, true, camera.global_position + camera.global_basis * Vector3(-0.2, -0.25, -0.45), 1.0 / 30.0)
		await t.get_tree().process_frame
	var drawn := holo.get_node("Figure") as MeshInstance3D
	var mesh := drawn.mesh as ImmediateMesh
	t.check(holo.visible and mesh.get_surface_count() > 0, "the hologram draws the body from its posed bones")
	var body := holo.get_node("Body") as MeshInstance3D
	var worn: MeshInstance3D = skin.call("shadow_copy")
	t.check(worn != null and body.mesh == worn.mesh and body.get_node_or_null(body.skeleton) == skin.call("bones"),
			"its figure is your own body's mesh on your own skeleton")
	t.check((holo.get_node("Rig") as MeshInstance3D).mesh != null and (holo.get_node("Rig") as MeshInstance3D).mesh.get_surface_count() == 1,
			"and the rig is one mesh, one draw")
	# Seen from behind: what is ahead of you is further from the eyes, and
	# what is on your right is on the right.
	var to_holo: Transform3D = (body.material_override as ShaderMaterial).get_shader_parameter("to_holo")
	var level := Basis(Vector3.UP, camera.global_rotation.y)
	var ahead_of := camera.global_basis.inverse() * (to_holo.basis * (level * Vector3.FORWARD))
	var right_of := camera.global_basis.inverse() * (to_holo.basis * (level * Vector3.RIGHT))
	t.check(ahead_of.z < 0.0 and right_of.x > 0.0, "it is seen from behind, so a turn right leans right (%s, %s)" % [ahead_of, right_of])
	t.check(holo.plate_depth(0.0) == 0.0 and holo.plate_depth(4.0) > 0.0 and holo.plate_depth(30.0) > holo.plate_depth(4.0),
			"the ground plate rises to the feet as you come down")
	var wrist := camera.global_position + camera.global_basis * Vector3(-0.2, -0.25, -0.45)
	var ahead_left := camera.global_basis.inverse() * (holo.global_position - camera.global_position)
	t.check(ahead_left.x < -0.1 and ahead_left.z < -0.4,
			"it is beamed from the watch to a spot ahead and to the left of the eyes (%s)" % ahead_left)
	var on_screen := camera.unproject_position(holo.global_position) / camera.get_viewport().get_visible_rect().size
	t.check(on_screen.x < 0.3 and on_screen.y > 0.45 and on_screen.y < 0.7,
			"left of the middle, under the visor's minimap and over the vitals (%s)" % on_screen)
	holo.update(p, camera, true, Vector3.INF, 1.0 / 30.0)
	t.check(not holo.visible, "with no watch on the wrist there is nothing to throw it up")
	for i in 20:
		holo.update(p, camera, false, wrist, 1.0 / 30.0)
	t.check(not holo.visible, "and fades away once it is not wanted")
	controller.queue_free()
	p.queue_free()
	arena.queue_free()
	await t.frames(2)
	Look.enabled = false


## The weather streaks across the visor only flying fast through weather.
static func _test_streaks(t: Node) -> void:
	var visor := VisorHud.new()
	t.check(visor.streaks_wanted(30.0, true, 1.0, 0.0) > 0.5, "flying fast through a storm streaks the visor")
	t.check(visor.streaks_wanted(30.0, false, 1.0, 0.0) == 0.0, "but not on the ground")
	t.check(visor.streaks_wanted(8.0, true, 1.0, 0.0) == 0.0, "nor flying slowly")
	t.check(visor.streaks_wanted(30.0, true, 0.0, 0.0) == 0.0, "nor in clear, warm air")
	var cold := visor.streaks_wanted(38.0, true, 0.0, 0.5)
	t.check(cold > 0.2 and cold < 0.6, "the cold alone frosts it faintly (%.2f)" % cold)
	visor.free()
