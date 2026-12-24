extends RefCounted
## The flight club's boards (DESIGN.md "Ring races and time trials"): every
## player's best lap of each ring course on each rig or bike they have raced,
## and what the boards make of them: the fastest players, the fastest on each
## Mk of the rig (or each bike), and where a player stands. Plain data with
## no nodes. The authority's `RingRaces` enters laps, and `NetSession` loads
## and saves them, one file a world beside the accounts.
##
## Load with `const RingBoards := preload("res://core/race/ring_boards.gd")`.

const SafeFile := preload("res://core/account/safe_file.gd")

const SAVE_VERSION := 1
## The most laps kept for one course (the slowest go first), so the file and
## the sums stay small however many people have raced.
const MOST := 2000
## How many of the fastest players a board shows.
const SHOWN := 4
## A lap shorter than this (s) or longer is no lap.
const SHORTEST := 5.0
const LONGEST := 3600.0

## Course id -> laps, fastest first: {"owner", "name", "item", "secs"}, one
## for each player and item.
var laps := {}
## Something changed since the last save.
var dirty := false
## Goes up with every change, so whoever shows the boards knows.
var serial := 0
## Course id -> {owner: [place, best]}, worked out when next asked for.
var _places := {}


## Enters a lap of `secs` flown by `owner` (an account's id, or their name
## where there is none) on `item`. Returns {"secs", "best" (their own best on
## any item), "was" (their best before, or -1), "place" (among players)}.
func enter(course: String, owner: String, name: String, item: String, secs: float) -> Dictionary:
	var rows: Array = laps.get_or_add(course, [])
	var was := best_of(course, owner)
	for row: Dictionary in rows:
		# The boards know them by the name they go by now.
		if row.owner == owner and row.name != name:
			row.name = name
			_changed(course)
	var mine := rows.find_custom(func(row: Dictionary) -> bool: return row.owner == owner and row.item == item)
	if mine < 0 or secs < float(rows[mine].secs):
		if mine >= 0:
			rows.remove_at(mine)
		# After whoever flew the same time first.
		var at := rows.find_custom(func(row: Dictionary) -> bool: return float(row.secs) > secs)
		rows.insert(at if at >= 0 else rows.size(), {"owner": owner, "name": name, "item": item, "secs": secs})
		if rows.size() > MOST:
			rows.resize(MOST)
		_changed(course)
	return {"secs": secs, "best": was < 0.0 or secs < was, "was": was, "place": place_of(course, owner)}


func _changed(course: String) -> void:
	dirty = true
	serial += 1
	_places.erase(course)


## Where everyone stands on `course`: owner -> [place (1 for the fastest),
## their best lap on anything].
func standings(course: String) -> Dictionary:
	if not _places.has(course):
		var places := {}
		for row: Dictionary in laps.get(course, []):
			if not places.has(row.owner):
				places[row.owner] = [places.size() + 1, float(row.secs)]
		_places[course] = places
	return _places[course]


## `owner`'s best lap of `course` on anything, or -1.
func best_of(course: String, owner: String) -> float:
	return standings(course).get(owner, [0, -1.0])[1]


## Where `owner` stands among everyone who has raced `course`, or 0 if they
## have not.
func place_of(course: String, owner: String) -> int:
	return standings(course).get(owner, [0, -1.0])[0]


## The fastest `most` players' best laps.
func top(course: String, most := SHOWN) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for row: Dictionary in laps.get(course, []):
		if out.size() >= most:
			break
		if not seen.has(row.owner):
			seen[row.owner] = true
			out.append(row)
	return out


## The fastest lap on each Mk of the course's rig, or on each bike, as
## [class_of, lap], in the order of the classes.
func classes(course: String) -> Array[Array]:
	var fastest := {}
	for row: Dictionary in laps.get(course, []):
		var of := class_of(str(row.item))
		if not fastest.has(of):
			fastest[of] = row
	var names := fastest.keys()
	names.sort()
	var out: Array[Array] = []
	for of: String in names:
		out.append([of, fastest[of]])
	return out


## What an item races as: "Mk1" to "Mk3" for a rig, a bike's own name.
static func class_of(item: String) -> String:
	if ItemDB.has_tag(item, "flight_rig"):
		return "Mk%d" % maxi(int(ItemDB.item_stats(item).get("tier", 1)), 1)
	return ItemDB.item_name(item)


## What everyone may see of the boards, for a message: course id -> {"top":
## [[name, class, secs], ...], "classes": [[class, name, secs], ...]}.
func shown() -> Dictionary:
	var out := {}
	for course: String in laps:
		out[course] = {
			"top": top(course).map(func(row: Dictionary) -> Array: return [row.name, class_of(str(row.item)), row.secs]),
			"classes": classes(course).map(func(entry: Array) -> Array: return [entry[0], entry[1].name, entry[1].secs]),
		}
	return out


## Where `owner` stands on each board: course id -> [place, secs].
func mine(owner: String) -> Dictionary:
	var out := {}
	for course: String in laps:
		if standings(course).has(owner):
			out[course] = standings(course)[owner]
	return out


## `shown` as it came over the wire, with anything that is not a board left
## out.
static func clean_shown(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for course: Variant in raw:
		var board: Variant = raw[course]
		if typeof(course) != TYPE_STRING or typeof(board) != TYPE_DICTIONARY or out.size() >= 16:
			continue
		out[course] = {"top": _rows(board.get("top"), SHOWN), "classes": _rows(board.get("classes"), 8)}
	return out


## `mine` as it came over the wire, checked the same way.
static func clean_mine(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for course: Variant in raw:
		var row: Variant = raw[course]
		if typeof(course) == TYPE_STRING and typeof(row) == TYPE_ARRAY and row.size() == 2 and is_lap(row[1]) \
				and typeof(row[0]) == TYPE_INT and row[0] > 0 and out.size() < 16:
			out[course] = [row[0], float(row[1])]
	return out


static func _rows(raw: Variant, most: int) -> Array:
	var out := []
	if typeof(raw) == TYPE_ARRAY:
		for row: Variant in (raw as Array).slice(0, most):
			if typeof(row) == TYPE_ARRAY and row.size() == 3 and is_lap(row[2]):
				out.append([str(row[0]).left(32), str(row[1]).left(32), float(row[2])])
	return out


## Whether `secs` could be a lap's time.
static func is_lap(secs: Variant) -> bool:
	return typeof(secs) in [TYPE_INT, TYPE_FLOAT] and is_finite(secs) and secs >= SHORTEST and secs <= LONGEST


# --- Its file ------------------------------------------------------------------

static func path_in(dir: String, world_id: String) -> String:
	return dir.path_join("rings_%s.json" % world_id.validate_filename())


func open(path: String) -> void:
	if SafeFile.exists(path):
		load_dict(SafeFile.read_json(path))


## Writes the file if anything changed since the last time.
func save(path: String) -> void:
	if dirty and SafeFile.write(path, JSON.stringify(to_dict())):
		dirty = false


func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "laps": laps}


## Takes back what `to_dict` gave, whatever the file really holds.
func load_dict(raw: Variant) -> void:
	laps = {}
	_places = {}
	dirty = false
	serial += 1
	var kept: Variant = raw.get("laps") if typeof(raw) == TYPE_DICTIONARY else null
	if typeof(kept) != TYPE_DICTIONARY:
		return
	for course: Variant in kept:
		if typeof(kept[course]) != TYPE_ARRAY:
			continue
		var rows: Array = (kept[course] as Array).filter(func(row: Variant) -> bool:
			return typeof(row) == TYPE_DICTIONARY and is_lap(row.get("secs")) and str(row.get("owner", "")) != "" \
					and ItemDB.has_item(str(row.get("item", ""))))
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.secs) < float(b.secs))
		laps[str(course)] = rows.slice(0, MOST).map(func(row: Dictionary) -> Dictionary:
			return {"owner": str(row.owner), "name": str(row.get("name", "")).left(32), "item": str(row.item),
					"secs": float(row.secs)})
