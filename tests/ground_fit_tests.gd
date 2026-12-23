extends RefCounted
## People stand on the ground there is (`Locomotion._fit_feet`,
## `Look.stand_model`): boots on a flat floor, not over it, each foot at the
## height and lie of a slope or a stair under it, no foot deep in the ground
## on a run over them, and a step up shown as a rise, not a jump
## (`ShownMotion`). Pictures: `visual_check.tscn -- <dir> --ground-fit-only`.
## `-- --groups ground_fit` runs these.

const Shots := preload("res://tests/visual/ground_fit.gd")


## Reads the feet as drawn, inside the skeleton's update.
class Watch extends RefCounted:
	var actor: Actor
	var sk: Skeleton3D
	## Each foot's [height over the ground under its lowest end, degrees off
	## the ground's lie], and the deepest either has been under it.
	var feet := [[0.0, 0.0], [0.0, 0.0]]
	var deepest := 0.0
	var hips := 0.0
	## The most the body has been shown going up or down from one frame to the next.
	var jolt := 0.0
	## How far the lower foot has been over the ground, frame by frame.
	var lower: Array[float] = []
	var trace := false
	var _shown := NAN
	var _heels: Array[int] = []
	var _balls: Array[int] = []

	func _init(a: Actor) -> void:
		actor = a
		sk = a.get_node("Skin")._skeleton
		_balls = a.get_node("Skin").locomotion._toes
		_heels = [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
		sk.skeleton_updated.connect(note)

	func done() -> void:
		sk.skeleton_updated.disconnect(note)

	func note() -> void:
		if not is_nan(_shown):
			jolt = maxf(jolt, absf(actor.global_position.y - _shown))
		_shown = actor.global_position.y
		hips = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin).y - actor.global_position.y
		for i in 2:
			var over := INF
			var lie := Vector3.UP
			for bone: int in [_heels[i], _balls[i]]:
				var at := sk.global_transform * sk.get_bone_global_pose(bone).origin
				var stands := (sk.global_transform.basis * sk.get_bone_global_rest(bone).origin).y
				var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 2.0, Actor.LAYER_WORLD)
				var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
				if not hit.is_empty():
					var up: Vector3 = hit["normal"]
					# Across the slope, not straight down.
					var off: float = (at - (hit["position"] as Vector3)).dot(up) - stands
					if off < over:
						over = off
						lie = up
			var turn := (sk.global_basis.orthonormalized() * sk.get_bone_global_pose(_heels[i]).basis.orthonormalized()) \
					* (sk.global_basis.orthonormalized() * sk.get_bone_global_rest(_heels[i]).basis.orthonormalized()).inverse()
			feet[i] = [over, rad_to_deg((turn * Vector3.UP).angle_to(lie))]
			deepest = minf(deepest, over)
		lower.append(minf(feet[0][0], feet[1][0]))
		if trace:
			print("y %.3f  over %.3f %.3f  hips %.3f left %.3f" % [_shown, feet[0][0], feet[1][0], hips, ShownMotion.of(actor)._step_left])


static func run(t: Node) -> void:
	print("Ground fit: feet stand on slopes and steps")
	var was := Look.enabled
	Look.enabled = true
	for held: String in ["", "rifle_carbine"]:
		await _body(t, held)
	Look.enabled = was


static func _body(t: Node, held: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if held == "" else [held])
	await t.frames(3)
	var p := raid.player
	p.weapons_locked = false
	p._draw_weapon(-1 if held == "" else 0)
	var ground := Shots.Ground.new()
	raid.add_child(ground)
	ground.global_position = p.global_position + Vector3(0, 60, 0)
	var what := "bare-handed" if held == "" else "with a rifle"
	var watch := Watch.new(p)
	var stood := 0.0
	for spot: Array in Shots.SPOTS:
		ground.stand(p, spot[1], spot[2])
		await t.frames(60)
		if int(spot[4]) == 0:
			var gaps: Array = [watch.feet[0][0], watch.feet[1][0]]
			t.check(maxf(absf(gaps[0]), absf(gaps[1])) < 0.025, "%s, %s: both feet are on the ground (%.1f and %.1f cm off it)" \
					% [what, spot[0], gaps[0] * 100.0, gaps[1] * 100.0])
			t.check(maxf(watch.feet[0][1], watch.feet[1][1]) < 9.0, "%s, %s: and lie along it (%.0f and %.0f degrees off)" \
					% [what, spot[0], watch.feet[0][1], watch.feet[1][1]])
			if spot[0] == "flat":
				stood = watch.hips
				var floor_bone: float = (p.get_node("Skin")._skeleton as Skeleton3D).global_position.y - p.global_position.y
				t.check(absf(floor_bone) < 0.015, "%s: the body itself stands on the floor (%.1f cm over it)" % [what, floor_bone * 100.0])
			else:
				t.check(watch.hips > stood - 0.3 and watch.hips < stood + 0.02, "%s, %s: the hips come down no more than they must (%.0f cm)" \
						% [what, spot[0], (stood - watch.hips) * 100.0])
			continue
		watch.deepest = 0.0
		p.cmd.move = spot[3]
		watch.jolt = 0.0
		watch.lower.clear()
		watch.trace = OS.get_environment("TRACE") == spot[0]
		await t.frames(spot[4])
		watch.trace = false
		p.cmd.move = Vector2.ZERO
		print("    %s, %s: deepest %.1f cm, most in a frame %.1f cm, lower foot mostly %.1f cm up" \
				% [what, spot[0], watch.deepest * 100.0, watch.jolt * 100.0, _middle(watch.lower) * 100.0])
		t.check(watch.deepest > -0.12, "%s, %s: no foot goes deep into the ground (%.0f cm at most)" % [what, spot[0], -watch.deepest * 100.0])
		t.check(watch.jolt < 0.1, "%s, %s: the body rises over it, never jumps (%.0f cm in a frame at most)" % [what, spot[0], watch.jolt * 100.0])
		if spot[0] == "stairs_down":
			t.check(_middle(watch.lower) < 0.15, "%s, %s: the feet come down onto the steps (the lower one mostly %.0f cm up)" \
					% [what, spot[0], _middle(watch.lower) * 100.0])
	watch.done()
	raid.queue_free()
	await t.frames(2)


static func _middle(of: Array[float]) -> float:
	var sorted := of.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
