extends RefCounted
## The `launch_items_lore` checks: Ashfront's and Frostline's own items and
## lore from Gemini's launch draft (`items_lore_v1.json`), and the Concourse's
## and the home base's lore (`items_lore_v2.json`). The content checker
## already reads every stat; this makes sure each item is registered as the
## kind it claims, that some loot table in its world can hand it out, and
## that the lore files parse. The test runner finds this file by itself.

const Crafting := preload("res://core/progression/crafting.gd")

const ITEMS := {
	"ashfront": {
		"ashfront_slag_baffle": "muzzle", "ashfront_cinder_drum": "magazine",
		"ashfront_rivet_plate": "armor", "ashfront_slag_guard": "armor",
		"ashfront_trench_ampoule": "heal", "ashfront_forge_slag": "material",
		"ashfront_ignition_core": "material", "ashfront_legion_signet": "relic",
		"ashfront_crucible_token": "relic",
	},
	"frostline": {
		"bp_muzzle_cryo_vent": "expedition", "bp_grip_amber_coil": "expedition",
		"frost_basalt_parka": "armor", "frost_warden_harness": "armor",
		"frost_ember_ration": "heal", "frost_basalt_shard": "material",
		"frost_amber_filament": "material", "frost_brass_astrolabe": "relic",
	},
}
## Each lore file, and a word it must name at least once: its landmark.
const LORE := {
	"res://worlds/ashfront/lore.json": ["Forge"],
	"res://worlds/frostline/lore.json": ["Stilled Engine", "beacon"],
	"res://worlds/plaza/lore.json": ["gate"],
	"res://core/base/lore.json": ["back"],
}


static func run(t: Node) -> void:
	print("Launch items and lore")
	for world_id: String in ITEMS:
		var world := Worlds.get_world(world_id)
		t.check(world != null, "%s is found" % world_id)
		if world == null:
			continue
		var tabled := _tabled_ids(world)
		for id: String in ITEMS[world_id]:
			var tag: String = ITEMS[world_id][id]
			t.check(ItemDB.has_item(id) and ItemDB.has_tag(id, tag), "%s is registered as a %s" % [id, tag])
			t.check(ItemDB.item_description(id) != "", "%s has a description" % id)
			t.check(id in tabled, "%s is in one of %s's loot tables" % [id, world_id])
	for path: String in LORE:
		_check_lore(t, path)
	# Frostline's frames keep out the cold through the one stat the cold reads.
	t.check(float(ItemDB.item_stats("frost_basalt_parka").get("insulation", 0.0)) > 0.0
			and float(ItemDB.item_stats("frost_warden_harness").get("insulation", 0.0))
			> float(ItemDB.item_stats("frost_basalt_parka").get("insulation", 0.0)),
			"the parka and the harness keep out the cold, the harness more")
	# An attachment fits a gun through `Gun.fit`: it must scale the gun.
	var gun := Gun.new()
	for id: String in ["ashfront_slag_baffle", "ashfront_cinder_drum", "muzzle_cryo_vent", "grip_amber_coil"]:
		var before := {}
		var mult: Dictionary = ItemDB.item_stats(id).get("mult", {})
		for key: String in mult:
			before[key] = float(gun.get(key))
		t.check(not mult.is_empty() and before.size() == mult.size(), "%s scales a gun's own stats" % id)
	gun.free()
	# Frostline's attachments are new options (DESIGN.md "Frostline"): made
	# from its blueprints, never found.
	for id: String in ["muzzle_cryo_vent", "grip_amber_coil"]:
		t.check(Crafting.has_recipe(id) and ItemDB.has_tag(Crafting.blueprint_of(id), "expedition"),
				"%s is crafted from an expedition blueprint" % id)


## Every item id any of the world's loot tables lists (its consts ending in
## TABLE or DROPS).
static func _tabled_ids(world: WorldDef) -> Array:
	var out := []
	var consts: Dictionary = (world.get_script() as Script).get_script_constant_map()
	for name: String in consts:
		if not (name.ends_with("TABLE") or name.ends_with("DROPS")) or not consts[name] is Array:
			continue
		for row: Variant in consts[name]:
			if row is Dictionary and (row as Dictionary).has("id"):
				out.append(row["id"])
	return out


static func _check_lore(t: Node, path: String) -> void:
	var world_id := path.get_base_dir().get_file()
	var file := FileAccess.open(path, FileAccess.READ)
	t.check(file != null, "%s has a lore file" % world_id)
	if file == null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	t.check(data is Dictionary and (data as Dictionary).get("fragments") is Array, "%s's lore parses" % world_id)
	if not data is Dictionary:
		return
	var fragments: Array = data.get("fragments", [])
	t.check(fragments.size() >= 4, "%s has its lore fragments" % world_id)
	var ids := {}
	var landmark := false
	for f: Variant in fragments:
		var ok: bool = f is Dictionary
		for key: String in ["id", "object", "title", "text"]:
			ok = ok and str((f as Dictionary).get(key, "")) != ""
		t.check(ok, "a %s lore fragment has an id, object, title and text" % world_id)
		if not ok:
			continue
		t.check(not ids.has(f.id), "lore id %s is used once" % f.id)
		ids[f.id] = true
		var words := str(f.text).split(" ", false).size()
		t.check(words >= 40 and words <= 80, "lore %s is 40 to 80 words (%d)" % [f.id, words])
		for name: String in LORE[path]:
			landmark = landmark or str(f.text).contains(name)
	t.check(landmark, "%s's lore names its landmark" % world_id)
