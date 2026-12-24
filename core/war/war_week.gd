extends RefCounted
## A war that remembers (DESIGN.md "The week's war"): who holds each landmark
## of a world, the week's score for each army and who won the last week, kept
## between server restarts. Plain data and arithmetic with no nodes: the
## authority's `Raid` ticks it (`Raid._tick_week`) and `NetSession` loads and
## saves it, one file a world beside the accounts.
##
## An army scores a point for each minute it holds a landmark, only while a
## player is in the world, so the week is decided by what happens while
## people play. A landmark a player holds scores for the army they work for
## (`Strongpoint.army`), and for nobody if they work for none. Weeks turn over
## at midnight US Eastern between Sunday and Monday, after the last War night
## (`WarSchedule`).
##
## Load with `const WarWeek := preload("res://core/war/war_week.gd")`.

const WarSchedule := preload("res://core/war/war_schedule.gd")
const SafeFile := preload("res://core/account/safe_file.gd")

const SAVE_VERSION := 1
const WEEK := 7 * WarSchedule.DAY
## Seconds of holding one landmark that make a point.
const POINT_TIME := 60.0
## The most landmarks a save may hold.
const MAX_SITES := 32

## The armies that compete.
var armies: Array[String] = []
## The week being fought (`week_of`), or -1 before the first tick.
var week := -1
## Army -> seconds of landmarks held this week.
var held := {}
## The last week that was fought: {"week", "winner" (an army, or "" for a
## draw), "points" (army -> points)}, or {} before one has ended.
var last := {}
## Landmark name -> {"holder", "name", "player", "army"}, as last noted.
var sites := {}
## Something changed since the last save.
var dirty := false


func _init(p_armies: Array[String] = []) -> void:
	armies = p_armies.duplicate()


## The week `unix` falls in, Monday to Sunday in US Eastern time.
static func week_of(unix: int) -> int:
	var day := floori(float(unix - WarSchedule.eastern_behind(unix) * WarSchedule.HOUR) / WarSchedule.DAY)
	# The epoch was a Thursday.
	return floori((day + 3) / 7.0)


## When week number `n` ends, in Unix seconds.
static func ends_at(n: int) -> int:
	var local := (n + 1) * WEEK - 3 * WarSchedule.DAY
	return local + WarSchedule.eastern_behind(local + 5 * WarSchedule.HOUR) * WarSchedule.HOUR


## Moves on to the week `unix` falls in. Returns the week that just ended
## (see `last`) when one that was fought did, else {}. A clock set back
## changes nothing.
func turn(unix: int) -> Dictionary:
	var now := week_of(unix)
	if week < 0:
		week = now
		dirty = true
		return {}
	if now <= week:
		return {}
	var ended := {}
	var points := scores()
	if points.values().any(func(n: int) -> bool: return n > 0):
		ended = {"week": week, "winner": leader(points), "points": points}
		last = ended
	else:
		# Nobody fought it: last week's winner is no longer last week's.
		last = {}
	week = now
	held.clear()
	dirty = true
	return ended


## `army` held a landmark for `delta` seconds.
func hold(army: String, delta: float) -> void:
	if army in armies and delta > 0.0:
		held[army] = float(held.get(army, 0.0)) + delta
		dirty = true


## Each army's points this week.
func scores() -> Dictionary:
	var out := {}
	for army in armies:
		out[army] = int(float(held.get(army, 0.0)) / POINT_TIME)
	return out


## The army with the most points, or "" for a draw.
static func leader(points: Dictionary) -> String:
	var best := ""
	var most := -1
	for army: String in points:
		if int(points[army]) > most:
			best = army
			most = int(points[army])
		elif int(points[army]) == most:
			best = ""
	return best


## What the plaza is told: {"points", "ends", "winner"} (`Raid.status`).
func summary() -> Dictionary:
	return {"points": scores(), "ends": ends_at(week) if week >= 0 else 0, "winner": str(last.get("winner", ""))}


## Notes who holds a landmark now.
func note(title: String, holder: String, holder_name: String, is_player: bool, army: String) -> void:
	var row := {"holder": holder, "name": holder_name, "player": is_player, "army": army}
	if sites.get(title) != row:
		sites[title] = row
		dirty = true


func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "week": week, "held": held, "last": last, "sites": sites}


## Takes back what `to_dict` gave, whatever the file really holds.
func load_dict(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		return
	week = maxi(-1, int(_number(raw.get("week"), -1)))
	held = {}
	last = {}
	sites = {}
	var p_held: Variant = raw.get("held")
	if typeof(p_held) == TYPE_DICTIONARY:
		for army in armies:
			held[army] = clampf(_number(p_held.get(army), 0.0), 0.0, float(WEEK * MAX_SITES))
	var p_last: Variant = raw.get("last")
	if typeof(p_last) == TYPE_DICTIONARY and typeof(p_last.get("points")) == TYPE_DICTIONARY:
		var points := {}
		for army in armies:
			points[army] = maxi(0, int(_number(p_last.points.get(army), 0)))
		last = {"week": int(_number(p_last.get("week"), -1)), "winner": leader(points), "points": points}
	var p_sites: Variant = raw.get("sites")
	if typeof(p_sites) == TYPE_DICTIONARY:
		for title: Variant in p_sites:
			var row: Variant = p_sites[title]
			if sites.size() >= MAX_SITES:
				break
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var is_player: bool = typeof(row.get("player")) == TYPE_BOOL and row.player
			var holder := str(row.get("holder", ""))
			var army := str(row.get("army", ""))
			# An army the world no longer has holds nothing.
			if not is_player and holder != "" and holder.trim_prefix("faction:") not in armies:
				continue
			sites[str(title)] = {"holder": holder, "name": str(row.get("name", "")).left(48), "player": is_player,
					"army": army if army in armies else ""}
	dirty = false


static func path_in(dir: String, world_id: String) -> String:
	return dir.path_join("war_%s.json" % world_id.validate_filename())


func open(path: String) -> void:
	if SafeFile.exists(path):
		load_dict(SafeFile.read_json(path))


## Writes the file if anything changed since the last time.
func save(path: String) -> void:
	if dirty and SafeFile.write(path, JSON.stringify(to_dict(), "\t")):
		dirty = false


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else otherwise
