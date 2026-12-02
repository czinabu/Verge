extends RefCounted
## Cover so a blade can close on a group of shooters (Caleb's pick "Cover
## to close the gap"): smoke that stands for good (`Smoke.add_standing`,
## laid by the `Raid` from "smoke_screen" markers), a blade that plays like
## a person running cover to cover (`BotBrain._find_bound`) and Ashfront's
## approach cover (`map.gd` `_add_approach_cover`, `cover_gaps`).
## `-- --groups approach_cover` runs just these.

const AshfrontMap := preload("res://worlds/ashfront/map.gd")


static func run(t: Node) -> void:
	print("Approach cover: standing smoke")
	_check_standing_smoke(t)
	print("Approach cover: a blade runs cover to cover")
	await _check_bound(t)
	print("Approach cover: Ashfront's open field")
	await _check_ashfront(t)


static func _check_standing_smoke(t: Node) -> void:
	var smoke := Smoke.new()
	smoke.max_clouds = 1
	smoke.add_standing(Vector3(0, 0, 0), 6.0, 7.0)
	var eye := Vector3(-20, 1.6, 0)
	t.check(smoke.blocks(eye, Vector3(20, 1.6, 0)), "a smoke screen hides a body behind it")
	t.check(not smoke.blocks(eye, Vector3(-20, 1.6, 30)), "and not one off to the side of it")
	t.check(not smoke.blocks(Vector3(-2, 1.6, 0), Vector3(2, 1.6, 0)), "two inside it, close by, still make each other out")
	# Shells' clouds come and go; a screen stays.
	smoke.add(Vector3(100, 0, 0), 6.0, 14.0, 1.0)
	smoke.add(Vector3(200, 0, 0), 6.0, 14.0, 1.0)
	smoke.tick(30.0)
	t.check(smoke.clouds.is_empty() and smoke.standing.size() == 1 and smoke.blocks(eye, Vector3(20, 1.6, 0)),
			"a screen is never aged out or pushed out by shells' clouds")
	smoke.clear()
	t.check(smoke.standing.is_empty(), "clearing the smoke clears the screens")


## On the Test Range's open ground: a blade (playing like a person) 20 m
## from a gunner finds the far side of a wall between them, and charges in
## when there is nothing to run to.
static func _check_bound(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	await t.frames(3)
	var pens := {}
	for marker in raid._map_nodes("spawn_bot"):
		pens[str(marker.get_meta("faction", ""))] = marker
	var gunner := raid._add_bot(pens["gunners"])
	var blade := raid._add_bot(pens["blades"])
	for bot: Actor in [gunner, blade]:
		bot.get_node("Brain").set_physics_process(false)
	var brain := blade.get_node("Brain") as BotBrain
	brain.uses_kit = true
	brain.target = gunner
	var floor_y := blade.global_position.y
	gunner.global_position = Vector3(70.0, floor_y, -30.0)
	blade.global_position = Vector3(70.0, floor_y, -10.0)
	await t.frames(3)
	var open := brain._find_bound(20.0)
	t.check(not open.is_finite(), "on open ground there is no cover to run to")
	var wall := StaticBody3D.new()
	wall.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 1.1, 0.7)
	shape.shape = box
	wall.add_child(shape)
	raid.map.add_child(wall)
	wall.global_position = Vector3(71.0, floor_y + 0.55, -19.0)
	await t.frames(3)
	var spot := brain._find_bound(20.0)
	var seen := true
	if spot.is_finite():
		var query := PhysicsRayQueryParameters3D.create(gunner.get_eye_position(), spot + Vector3(0, 0.9, 0), Actor.LAYER_WORLD)
		seen = blade.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	t.check(spot.is_finite() and not seen and spot.distance_to(gunner.global_position) < 17.0,
			"with a wall between, the blade runs for its far side, hidden and nearer (%s)" % [spot])
	var cmd := ActorCommand.new()
	brain._bound_to = Vector3.INF
	brain._bound_look = 0.0
	t.check(brain._bound(cmd, 0.016, 20.0) and cmd.move.length() > 0.5, "and sets off for it")
	brain._bound_to = blade.global_position
	brain._bound_wait = 0.4
	cmd = ActorCommand.new()
	t.check(brain._bound(cmd, 0.016, 20.0) and cmd.crouch and not cmd.sprint, "there it ducks a moment before the next dash")
	# A smoke screen hides as a wall does.
	wall.queue_free()
	raid.smoke.add_standing(Vector3(70.0, floor_y, -20.0), 5.0, 7.0)
	await t.frames(2)
	brain._bound_to = Vector3.INF
	var smoked := brain._find_bound(20.0)
	t.check(smoked.is_finite() and raid.smoke.blocks(gunner.get_eye_position(), smoked + Vector3(0, 0.9, 0)),
			"smoke between counts as cover")
	brain.target = null
	raid.queue_free()
	await t.frames(2)


static func _check_ashfront(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	await t.frames(3)
	var map: Node3D = raid.map
	var grid: Dictionary = map.call("cover_gaps")
	var gaps: PackedFloat32Array = grid["gaps"]
	var open := 0
	var far := 0
	var worst := 0.0
	for gap in gaps:
		if gap < 0.0:
			continue
		open += 1
		worst = maxf(worst, gap)
		if gap > AshfrontMap.APPROACH_GAP:
			far += 1
	var share := far / maxf(open, 1.0)
	t.check(open > 5000 and share < 0.05 and worst < AshfrontMap.APPROACH_GAP * 2.0,
			"almost no open spot of the field is further than %.0f m from cover (%.1f%%, worst %.0f m)" % [
			AshfrontMap.APPROACH_GAP, share * 100.0, worst])
	var saps: Array = map.get("_saps")
	t.check(saps.size() >= AshfrontMap.SAPS / 2, "saps are dug in from the outer field (%d)" % saps.size())
	var markers := raid._map_nodes("smoke_screen")
	t.check(markers.size() == AshfrontMap.SMOKE_SCREENS and raid.smoke.standing.size() == markers.size(),
			"%d smoke screens stand on the field, and the raid hides people behind each" % markers.size())
	var apart := true
	for a in markers:
		for b in markers:
			apart = apart and (a == b or a.global_position.distance_to(b.global_position) >= AshfrontMap.SCREEN_APART)
	t.check(apart, "the smoke screens stand well apart")
	var on_road := false
	var placed := 0
	for wreck: Dictionary in map.get("_wrecks"):
		if wreck.get("approach", false):
			placed += 1
			var at: Vector3 = wreck["at"]
			on_road = on_road or map.call("_road_distance", Vector2(at.x, at.z)) < AshfrontMap.ROAD_CLEAR
	t.check(placed > 0 and not on_road, "approach wrecks stand on the field, none on a road (%d)" % placed)
	# Not a melee map: most long sightlines over open ground stay clear.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var space := map.get_world_3d().direct_space_state
	var tries := 0
	var clear := 0
	while tries < 600:
		var a := Vector2(rng.randf_range(-230, 230), rng.randf_range(-230, 230))
		var b := a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(25.0, 60.0)
		if not map.call("_open_field", a) or not map.call("_open_field", b) or maxf(absf(b.x), absf(b.y)) > 230.0:
			continue
		tries += 1
		var ea: Vector3 = map.call("_ground", a) + Vector3(0, 1.6, 0)
		var eb: Vector3 = map.call("_ground", b) + Vector3(0, 1.6, 0)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(ea, eb, Actor.LAYER_WORLD)).is_empty() \
				and not raid.smoke.blocks(ea, eb):
			clear += 1
	t.check(clear / float(tries) > 0.5, "half or more of the 25-60 m sightlines over open ground stay clear (%.0f%%)" % [
			clear * 100.0 / tries])
	raid.queue_free()
	await t.frames(2)
