class_name Lore
extends RefCounted
## The notes left to find in the worlds: a world's own words are data, in a
## `lore.json` beside its `world.gd`, and its map stands a `LoreObject` for
## each one. Rules: docs/systems/lore.md.
##
## A note is { id, kind, object, title, text }, handed out with the "place"
## it is from (the world's name). One with no "kind" has nothing standing
## for it yet, and one with a "flag" says something about the game's world
## that is not settled: neither is ever offered.

## What a note can look like in the world (`LoreView`).
const KINDS := ["plate", "tags", "radio", "page", "dispatch"]

## World id -> its notes, read once a run.
static var _read := {}


## The notes to find in `world`, in its file's order.
static func of(world: WorldDef) -> Array[Dictionary]:
	if world == null:
		return []
	if not _read.has(world.id):
		_read[world.id] = _load(world)
	return _read[world.id]


## The worlds this build offers that have something to find.
static func worlds() -> Array[WorldDef]:
	return Worlds.all().filter(func(world: WorldDef) -> bool: return not of(world).is_empty())


## The note called `id` in any world of this build, or {}.
static func find(id: String) -> Dictionary:
	for world in worlds():
		for note in of(world):
			if note.id == id:
				return note
	return {}


static func _load(world: WorldDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := (world.get_script() as Script).resource_path.get_base_dir().path_join("lore.json")
	if not ResourceLoader.exists(path):
		return out
	var file := load(path) as JSON
	if file == null or not file.data is Dictionary:
		return out
	for row: Variant in (file.data as Dictionary).get("fragments", []):
		if row is Dictionary and offered(row):
			var note: Dictionary = row.duplicate()
			note["place"] = world.display_name
			out.append(note)
	return out


## Whether a row of a `lore.json` is one players can find.
static func offered(row: Dictionary) -> bool:
	return str(row.get("kind", "")) in KINDS and not row.has("flag")
