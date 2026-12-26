extends RefCounted
## The files each world has loaded ahead of a trip to it (`art_files.json`,
## `WorldDef.art_files`): the list is written by the trip bench from one
## visit, so what only turns up now and then, and what has since been renamed,
## is checked here. `-- --groups art_lists` runs just these.

const HelmetModel := preload("res://core/visual/helmet_model.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Files loaded ahead")
	var listed := 0
	for world: WorldDef in Worlds.all():
		var files := world.art_files()
		if files.is_empty():
			continue
		listed += 1
		var gone := files.keys().filter(func(path: String) -> bool: return not ResourceLoader.exists(path))
		t.check(gone.is_empty() and files.values().all(func(read: Variant) -> bool: return read is bool),
				"%s lists only files the game has (%d, gone: %s)" % [world.id, files.size(), gone])
		if world.raider_count > 0:
			_check_raiders(t, world, files)
	t.check(listed >= 3 and Worlds.get_world("range").art_files().is_empty(), "the worlds of the first release each keep a list")
	await t.frames(1)


## Which gun, blade and helmet a raider brings is a roll, so one visit never
## shows them all, and the world names them (`WorldDef.raider_gear`): the first
## with a gun nobody has read yet would have it read while you fight.
static func _check_raiders(t: Node, world: WorldDef, files: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var brought := {}
	for i in 400:
		for id: String in world.raider_kit(rng):
			brought[id] = true
	var missing := []
	for id: String in brought:
		var needed := Look.weapon_files(id)
		if ItemDB.has_tag(id, "helmet"):
			needed.append(HelmetModel.MODELS[SkinScript.helmet_design(id, str(ItemDB.item_stats(id).get("mode", "")))])
		for path in needed:
			if files.get(path) != path.ends_with(".glb"):
				missing.append(path)
	t.check(brought.size() > 10 and missing.is_empty(),
			"%s has all its raiders may bring (%d pieces of gear, missing: %s)" % [world.id, brought.size(), missing])
