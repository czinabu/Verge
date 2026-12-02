extends Node
## The new-item starter: one command adds a weapon or a vehicle that is in
## the game, on the Test Range and under test at once, from an existing item
## it starts as a copy of.
##
##   godot --headless --path . res://tools/new_item/new_item.tscn -- --weapon --id rifle_ember --name "Ember Rifle" [--like rifle_carbine]
##   godot --headless --path . res://tools/new_item/new_item.tscn -- --vehicle --id bike_ember --name "Ember Bike" [--like bike_scrapper]
##
## It writes
##   core/items/item_db.gd    the item's `register` call, at the line that
##                            marks where new weapons (or vehicles) go: the
##                            `--like` item's tags, rarity, value and every
##                            stat, as plain literals to change
##   worlds/range/world.gd    a weapon's id on the range's "new" rack (a
##                            vehicle gets a bay of its own by itself)
##   tests/<id>_tests.gd      its checks: the content checker's rules, and
##                            in the range it equips and hurts a dummy (a
##                            weapon) or is parked in its bay and drives (a
##                            vehicle). The runner finds the file by itself.
## It never overwrites: an id that exists, or a test file that does, stops
## it, and so does a `--like` that is not the same kind of thing. A copy is
## never "starter" (free kit) or "vendor" (on sale): those are added by
## hand, on purpose. Then it prints what is left to do by hand. `--root
## <dir>` writes somewhere else (the tests use it); `--dry` only lists what
## it would write.

const TEMPLATES := "res://tools/new_item/templates"
const ITEMS_FILE := "core/items/item_db.gd"
const RANGE_FILE := "worlds/range/world.gd"
const TESTS_FILE := "tests/{id}_tests.gd"
## Where each kind's `register` call goes: above this line of `ItemDB`.
const ANCHORS := {
	"weapon": "\t# New weapons made by `tools/new_item` go in above this line.",
	"vehicle": "\t# New vehicles made by `tools/new_item` go in above this line.",
}
## The Test Range's rack of new weapons, in its `RACKS`.
const RACK := "\"new\": ["
## What a copy starts as when `--like` is left out.
const DEFAULT_LIKE := {"weapon": "rifle_carbine", "vehicle": "bike_scrapper"}
## Tags a copy never takes: free kit and the shop are a choice made by hand.
const DROPPED_TAGS := ["starter", "vendor"]
## The item_db.gd source's longest line, for wrapping the stats.
const WIDTH := 110
const RARITY_NAMES := ["COMMON", "UNCOMMON", "RARE", "EPIC", "RELIC"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := "weapon" if "--weapon" in args else ("vehicle" if "--vehicle" in args else "")
	var result := make(kind, _arg(args, "--id"), _arg(args, "--name"), _arg(args, "--like", DEFAULT_LIKE.get(kind, "")),
			_arg(args, "--root", "res://"), "--dry" in args)
	for line: String in result.lines:
		print(line)
	get_tree().quit(0 if result.ok else 1)


## Makes the item. Returns {ok, lines (what to print), files (written)}.
static func make(kind: String, id: String, display_name: String, like: String, root: String, dry := false) -> Dictionary:
	var problem := check(kind, id, display_name, like, root)
	if problem != "":
		return {"ok": false, "lines": ["new_item: " + problem, _usage()], "files": []}
	var items_path := root.path_join(ITEMS_FILE)
	var items := add_register(FileAccess.get_file_as_string(items_path), kind, register_call(id, display_name, like))
	var changes := [[items_path, items]]
	if kind == "weapon":
		var range_path := root.path_join(RANGE_FILE)
		changes.append([range_path, add_to_rack(FileAccess.get_file_as_string(range_path), id)])
	var values := {"__ID__": id, "__NAME__": display_name, "__LIKE__": like}
	var template := FileAccess.get_file_as_string(TEMPLATES.path_join(kind + "_tests.gd.tmpl"))
	changes.append([root.path_join(TESTS_FILE.replace("{id}", id)), fill(template, values)])
	var written: Array[String] = []
	var lines: Array[String] = []
	for change: Array in changes:
		var target: String = change[0]
		if dry:
			lines.append("would write " + target)
			continue
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			return {"ok": false, "lines": lines + ["new_item: could not write " + target], "files": written}
		file.store_string(change[1])
		file.close()
		written.append(target)
		lines.append("wrote " + target)
	lines.append_array([
		"",
		"%s is in, as a copy of %s. Next:" % [display_name, like],
		"  godot --headless --path . --import",
		"  godot --headless --path . res://tests/test_runner.tscn -- --only %s" % id,
		"  godot --headless --path . res://tests/test_runner.tscn -- --only content_lint",
		"  godot --path . res://tests/visual_check.tscn -- <dir> --range-only --kit %s" % id
				if kind == "weapon" else "  (it is parked in the Test Range's vehicle row)",
		"By hand: its stats and description in %s (the content checker names any key" % ITEMS_FILE,
		"nothing reads), \"vendor\" or \"starter\" if it is sold or free, a model through Look's kits",
		"if it needs its own, its DESIGN.md line, and a check in tests/%s_tests.gd for what it does" % id,
		"that %s does not." % like,
	])
	if kind == "weapon" and ItemDB.has_tag(like, "firearm"):
		lines.append("A gun needs a voice of its own: a \"shot_sound\" in Sfx.GUN_VOICES no other gun uses (the")
		lines.append("weapon_sound group fails while it shares %s's)." % like)
	if kind == "weapon":
		lines.append("Take it off the range's \"new\" rack (%s) once it has a place in the game." % RANGE_FILE)
	return {"ok": true, "lines": lines, "files": written}


## Why the item cannot be made, or "".
static func check(kind: String, id: String, display_name: String, like: String, root: String) -> String:
	if not kind in ANCHORS:
		return "say what it is: --weapon or --vehicle"
	var shape := RegEx.create_from_string("^[a-z][a-z0-9_]{1,31}$")
	if id == "" or shape.search(id) == null:
		return "--id must be lower case letters, digits and _, starting with a letter (got '%s')" % id
	if display_name.strip_edges() == "" or display_name.contains("\"") or display_name.contains("\\"):
		return "--name is the item's name as players see it, with no quotes"
	if ItemDB.has_item(id):
		return "an item with id '%s' already exists" % id
	if not ItemDB.has_item(like):
		return "--like must be an item id (got '%s')" % like
	if kind == "weapon" and not (ItemDB.has_tag(like, "firearm") or ItemDB.has_tag(like, "melee")):
		return "--like for a weapon must be a gun or a melee weapon (got '%s')" % like
	if kind == "weapon" and (ItemDB.has_tag(like, "power") or ItemDB.has_tag(like, "mounted")):
		return "--like must be a weapon you carry, not a heavy or a mounted gun (got '%s')" % like
	if kind == "vehicle" and not ItemDB.has_tag(like, "vehicle"):
		return "--like for a vehicle must be a vehicle (got '%s')" % like
	var items := FileAccess.get_file_as_string(root.path_join(ITEMS_FILE))
	if items.contains("register(\"%s\"" % id):
		return "%s already registers '%s'" % [ITEMS_FILE, id]
	if not items.contains(ANCHORS[kind]):
		return "%s has lost the line that marks where new %ss go:%s" % [ITEMS_FILE, kind, ANCHORS[kind].strip_edges()]
	if kind == "weapon" and not FileAccess.get_file_as_string(root.path_join(RANGE_FILE)).contains(RACK):
		return "%s has no %s] rack for new weapons" % [RANGE_FILE, RACK]
	var tests := root.path_join(TESTS_FILE.replace("{id}", id))
	if FileAccess.file_exists(tests):
		return "%s already exists; nothing was written" % tests
	return ""


## The `register` call for a copy of `like`, wrapped like the rest of
## item_db.gd.
static func register_call(id: String, display_name: String, like: String) -> String:
	var tags := []
	for tag: String in ItemDB.get_item(like).tags:
		if not tag in DROPPED_TAGS:
			tags.append(tag)
	var head := "\tregister(%s, %s, Rarity.%s, %d, %s," % [_quote(id), _quote(display_name),
			RARITY_NAMES[ItemDB.item_rarity(like)], ItemDB.item_value(like), literal(tags)]
	var parts: Array[String] = []
	var stats := ItemDB.item_stats(like)
	for key: String in stats:
		var lead := "%s: " % _quote(key)
		parts.append(lead + pretty(stats[key], 12 + lead.length(), 4))
	var body := _wrap("\t\t\t{", parts, "},", 3, 0)
	var note := "\t\t\t%s)" % _quote("A copy of %s: say here what it is for." % ItemDB.item_name(like))
	return "\t# %s (`tools/new_item`, from %s).\n%s\n%s\n%s\n" % [display_name, like, head, body, note]


## `value` written as GDScript that makes it again: a typed array keeps its
## type (`as Array[Vector3]`). All on one line: `pretty` breaks it up.
static func literal(value: Variant) -> String:
	match typeof(value):
		TYPE_STRING, TYPE_STRING_NAME:
			return _quote(str(value))
		TYPE_DICTIONARY:
			var parts: Array[String] = []
			for key: Variant in value:
				parts.append("%s: %s" % [literal(key), literal(value[key])])
			return "{%s}" % ", ".join(parts)
		TYPE_ARRAY:
			var parts: Array[String] = []
			for item: Variant in value:
				parts.append(literal(item))
			var text := "[%s]" % ", ".join(parts)
			var array: Array = value
			if array.is_typed() and array.get_typed_builtin() != TYPE_OBJECT:
				text += " as Array[%s]" % type_string(array.get_typed_builtin())
			return text
		TYPE_FLOAT:
			var f: float = value
			return str(f) if str(f).contains(".") or str(f).contains("e") or str(f).contains("inf") else str(f) + ".0"
	return var_to_str(value)


## `value` as `literal` writes it, but a dictionary or an array that would
## run past `WIDTH` is broken over lines, its entries starting `indent` tabs
## in. `col` is how far along its line it starts (a tab counted as four).
static func pretty(value: Variant, col: int, indent: int) -> String:
	var flat := literal(value)
	if col + flat.length() <= WIDTH or not (value is Array or value is Dictionary) or (value as Variant).is_empty():
		return flat
	var parts: Array[String] = []
	if value is Dictionary:
		for key: Variant in value:
			var lead := literal(key) + ": "
			parts.append(lead + pretty(value[key], indent * 4 + lead.length(), indent + 1))
		return _wrap("{", parts, "}", indent, col)
	for item: Variant in value:
		parts.append(pretty(item, indent * 4, indent + 1))
	var array: Array = value
	var typed := " as Array[%s]" % type_string(array.get_typed_builtin()) \
			if array.is_typed() and array.get_typed_builtin() != TYPE_OBJECT else ""
	return _wrap("[", parts, "]" + typed, indent, col)


## The source with `text` above the kind's anchor line.
static func add_register(source: String, kind: String, text: String) -> String:
	var at := source.find(ANCHORS[kind])
	return source if at < 0 else source.insert(at, text)


## The range's source with `id` first on its rack of new weapons.
static func add_to_rack(source: String, id: String) -> String:
	var at := source.find(RACK)
	if at < 0:
		return source
	at += RACK.length()
	var empty := source.substr(at, 1) == "]"
	return source.insert(at, _quote(id) + ("" if empty else ", "))


## The template with every placeholder replaced.
static func fill(text: String, values: Dictionary) -> String:
	for key: String in values:
		text = text.replace(key, values[key])
	return text


## `open`, `parts` joined with ", " and `close`, broken into lines no wider
## than `WIDTH` (a tab counted as four, the first line starting `col` along),
## each new line `indent` tabs in. A part that is itself broken over lines
## has lines of its own.
static func _wrap(open: String, parts: Array[String], close: String, indent: int, col: int) -> String:
	var tabs := "\t".repeat(indent)
	var lines: Array[String] = []
	var line := open
	var lead := col
	for i in parts.size():
		var piece := parts[i] + (", " if i < parts.size() - 1 else close)
		var rows := piece.split("\n")
		var started := line != open and line != tabs
		if started and (rows.size() > 1 or lead + (line + rows[0]).replace("\t", "    ").length() > WIDTH):
			lines.append(line.rstrip(" "))
			line = tabs
			lead = 0
		if rows.size() == 1:
			line += piece
			continue
		lines.append(line + rows[0])
		for row in rows.slice(1, rows.size() - 1):
			lines.append(row)
		lines.append(rows[rows.size() - 1].rstrip(" "))
		line = tabs
		lead = 0
	if parts.is_empty():
		line += close
	if line != tabs:
		lines.append(line.rstrip(" "))
	return "\n".join(lines)


static func _quote(text: String) -> String:
	return "\"%s\"" % text.c_escape()


static func _usage() -> String:
	return "usage: godot --headless --path . res://tools/new_item/new_item.tscn -- --weapon|--vehicle --id <id> --name \"<Name>\" [--like <item id>] [--dry]"


static func _arg(args: PackedStringArray, key: String, fallback := "") -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
