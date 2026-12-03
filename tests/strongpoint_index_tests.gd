extends RefCounted
## Strongpoints count who stands in them from the actor index
## (`Raid._tick_strongpoints`, `ActorIndex.near`), not from a scan of every
## body for every site: the same sides, counts and captures either way.


static func run(t: Node) -> void:
	print("Strongpoints: who is inside, from the actor index")
	var raid: Raid = await t._new_raid(91, false)
	t.check(not raid.strongpoints.is_empty() and raid.bots.size() > 4, "a world with sites and bots")
	if raid.strongpoints.is_empty() or raid.bots.size() <= 4:
		await t._end_raid(raid)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# Bodies scattered in, on the edge of and just outside every site.
	var i := 0
	for bot: Actor in raid.bots:
		var point: Variant = raid.strongpoints[i % raid.strongpoints.size()]
		var off := Vector2(point.radius * rng.randf_range(0.0, 1.3), 0.0).rotated(rng.randf() * TAU)
		bot.global_position = point.global_position + Vector3(off.x, 0.0, off.y)
		i += 1
	await t.frames(1)
	ActorIndex.changed()
	var with_index := _counts(raid)
	ActorIndex.enabled = false
	var scanned := _counts(raid)
	ActorIndex.enabled = true
	var busy := with_index.filter(func(row: Array) -> bool: return row[0] != "" or row[2]).size()
	t.check(with_index == scanned and busy > 0,
			"each site counts the same bodies with the index as with a full scan (%d of %d sites taken or fought over)" % [busy, with_index.size()])
	await t._end_raid(raid)


## Every site's progress and taker after one tick, from the same start.
static func _counts(raid: Raid) -> Array:
	var out := []
	for point: Variant in raid.strongpoints:
		point.holder = ""
		point.taker = ""
		point.progress = 0.0
		point.contested = false
	raid._tick_strongpoints(0.5)
	for point: Variant in raid.strongpoints:
		out.append([point.taker, snappedf(point.progress, 0.0001), point.contested])
	return out
