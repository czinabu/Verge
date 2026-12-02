extends RefCounted
## The new-item starter (`tools/new_item`): it refuses bad input and never
## overwrites, and what it writes is real: `ItemDB` with the new item still
## compiles and holds a faithful copy of the item it was made from, a new
## weapon is on the Test Range's "new" rack, and the item's test compiles.
## It writes into copies under `user://`, never into the project.

const NewItem := preload("res://tools/new_item/new_item.gd")
const ROOT := "user://test_new_item"
const COPIED := ["core/items/item_db.gd", "worlds/range/world.gd", "worlds/range/map.gd"]


static func run(t: Node) -> void:
	print("New-item starter: a weapon or a vehicle from one command")
	_clear(ROOT)
	for path: String in COPIED:
		DirAccess.make_dir_recursive_absolute(ROOT.path_join(path).get_base_dir())
		var file := FileAccess.open(ROOT.path_join(path), FileAccess.WRITE)
		file.store_string(FileAccess.get_file_as_string("res://" + path))
		file.close()
	t.check(NewItem.check("", "probe_gun", "X", "rifle_carbine", ROOT) != ""
			and NewItem.check("weapon", "Bad Id", "X", "rifle_carbine", ROOT) != ""
			and NewItem.check("weapon", "probe_gun", "", "rifle_carbine", ROOT) != ""
			and NewItem.check("weapon", "rifle_carbine", "X", "rifle_carbine", ROOT) != ""
			and NewItem.check("weapon", "probe_gun", "X", "no_such_item", ROOT) != ""
			and NewItem.check("weapon", "probe_gun", "X", "bike_scrapper", ROOT) != ""
			and NewItem.check("vehicle", "probe_ride", "X", "rifle_carbine", ROOT) != ""
			and NewItem.check("weapon", "probe_gun", "X", "mount_roof_gun", ROOT) != "",
			"it refuses no kind, a bad id, an empty name, an id that exists and a --like of the wrong kind")
	t.check(NewItem.check("weapon", "probe_gun", "Probe Gun", "rifle_carbine", ROOT) == ""
			and NewItem.check("vehicle", "probe_ride", "Probe Ride", "rover_warden", ROOT) == "",
			"it takes a weapon and a vehicle made like ones that exist")
	var dry: Dictionary = NewItem.make("weapon", "probe_gun", "Probe Gun", "rifle_carbine", ROOT, true)
	t.check(dry.ok and dry.files.is_empty() and not FileAccess.file_exists(ROOT.path_join("tests/probe_gun_tests.gd"))
			and not FileAccess.get_file_as_string(ROOT.path_join(COPIED[0])).contains("probe_gun"),
			"--dry only lists what it would write")
	var gun: Dictionary = NewItem.make("weapon", "probe_gun", "Probe Gun", "pistol_service", ROOT)
	var ride: Dictionary = NewItem.make("vehicle", "probe_ride", "Probe Ride", "rover_warden", ROOT)
	t.check(gun.ok and gun.files.size() == 3 and ride.ok and ride.files.size() == 2,
			"it writes the item, the range's rack for a weapon, and the test (%s; %s)" % [", ".join(gun.files), ", ".join(ride.files)])
	t.check(not NewItem.make("weapon", "probe_gun", "Again", "rifle_carbine", ROOT).ok,
			"it never writes an item twice")
	# The new ItemDB compiles and holds faithful copies.
	var items_script: GDScript = load(ROOT.path_join(COPIED[0]))
	var items: Node = items_script.new() if items_script != null and items_script.can_instantiate() else null
	t.check(items != null, "ItemDB with the new items still compiles")
	if items != null:
		items.call("_ready")
		t.check(_copied(items, "probe_gun", "pistol_service") and _copied(items, "probe_ride", "rover_warden"),
				"each new item is a faithful copy of the one it was made from, typed arrays and seats too")
		var tags: Array = items.call("get_item", "probe_gun").tags
		t.check(not "starter" in tags and not "vendor" in tags and "sidearm" in tags,
				"a copy keeps the tags that say what it is, never \"starter\" or \"vendor\"")
		t.check(str(items.call("item_description", "probe_ride")).contains("Warden Rover"),
				"its description asks to be written")
		items.free()
	var range_script: GDScript = load(ROOT.path_join(COPIED[1]))
	var world := range_script.new() as WorldDef if range_script != null and range_script.can_instantiate() else null
	t.check(world != null and "probe_gun" in world.get("RACKS")["new"] and not "probe_ride" in world.get("RACKS")["new"],
			"a new weapon is on the range's \"new\" rack; a vehicle gets its own bay instead")
	var gun_tests: GDScript = load(ROOT.path_join("tests/probe_gun_tests.gd"))
	var ride_tests: GDScript = load(ROOT.path_join("tests/probe_ride_tests.gd"))
	t.check(gun_tests != null and gun_tests.can_instantiate() and ride_tests != null and ride_tests.can_instantiate()
			and not FileAccess.get_file_as_string(ROOT.path_join("tests/probe_gun_tests.gd")).contains("__"),
			"their tests compile, every placeholder filled")
	t.check(NewItem.add_to_rack("\"new\": [],", "a") == "\"new\": [\"a\"]," and NewItem.add_to_rack("\"new\": [\"a\"],", "b")
			== "\"new\": [\"b\", \"a\"],", "the rack takes a first item and another")
	_clear(ROOT)


## True if item `id` in `items` (an ItemDB) has `like`'s stats, rarity and
## value in the real one.
static func _copied(items: Node, id: String, like: String) -> bool:
	if not items.call("has_item", id):
		return false
	var made: Dictionary = items.call("item_stats", id)
	var stats := ItemDB.item_stats(like)
	if made.size() != stats.size():
		return false
	for key: String in stats:
		if typeof(made[key]) != typeof(stats[key]) or var_to_str(made[key]) != var_to_str(stats[key]):
			return false
	return items.call("item_rarity", id) == ItemDB.item_rarity(like) and items.call("item_value", id) == ItemDB.item_value(like)


static func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	for name in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(name))
	DirAccess.remove_absolute(dir)
