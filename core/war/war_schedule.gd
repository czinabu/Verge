extends RefCounted
## Scheduled war events (Caleb's call, 3 December 2026,
## docs/solo-and-community.md 2.1): a few fixed times a week when a world
## that takes part (`WorldDef.scheduled_events`) starts a big event at once,
## so a small audience is online together. Static rules on the wall clock,
## like `Contracts`: every machine works out the same times, and only the
## authority's `Raid` acts on them (`Raid._tick_schedule`).
##
## Load with `const WarSchedule := preload("res://core/war/war_schedule.gd")`.
##
## The times are US Eastern (the official servers are one US region), with
## daylight saving, so they stay at the same hour for players all year:
##   - War night, every evening at 8 pm Eastern (7 pm Central)
##   - Weekend push, Saturday and Sunday at 2 pm Eastern (8 pm in Central
##     Europe)
## Each starts a warlord (`Raid.start_event`), clearing whatever event was
## running. The War Room counts down to the next one (`WorldDef.clock_moments`).

## Each slot: "id", "title" (the war feed and the War Room), "days"
## (weekdays, 0 Sunday to 6 Saturday, in Eastern time), "hour" and "minute"
## (Eastern) and "kind" (the `Raid.start_event` kind).
const SLOTS: Array[Dictionary] = [
	{"id": "war_night", "title": "War night", "days": [0, 1, 2, 3, 4, 5, 6], "hour": 20, "minute": 0,
		"kind": "warlord"},
	{"id": "weekend_push", "title": "Weekend push", "days": [0, 6], "hour": 14, "minute": 0, "kind": "warlord"},
]

## How long before a slot the War Room starts counting down, in seconds.
const COUNTDOWN := 3600

const HOUR := 3600
const DAY := 86400

## Tests only: the clock stands still at this time (Unix) when 0 or more,
## so no slot passes in the middle of a check. The test runner sets it, and
## `CLOCK_ENV` with it for the servers it starts.
static var frozen_at := -1
const CLOCK_ENV := "ARES_WAR_CLOCK"


## The wall clock, in Unix seconds (UTC).
static func now() -> int:
	if frozen_at >= 0:
		return frozen_at
	if OS.has_environment(CLOCK_ENV):
		return int(OS.get_environment(CLOCK_ENV))
	return int(Time.get_unix_time_from_system())


## Hours US Eastern is behind UTC at `unix`: 4 in daylight saving (from the
## second Sunday in March, 2 am, to the first Sunday in November, 2 am), else 5.
static func eastern_behind(unix: int) -> int:
	var year := int(Time.get_datetime_dict_from_unix_time(unix).year)
	# 2 am standard time is 7:00 UTC; 2 am daylight time is 6:00 UTC.
	var starts := _nth_sunday(year, 3, 2) + 7 * HOUR
	var ends := _nth_sunday(year, 11, 1) + 6 * HOUR
	return 4 if unix >= starts and unix < ends else 5


## Midnight UTC of the `nth` Sunday of a month.
static func _nth_sunday(year: int, month: int, nth: int) -> int:
	var first := int(Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": 1,
			"hour": 0, "minute": 0, "second": 0}))
	var weekday := int(Time.get_datetime_dict_from_unix_time(first).weekday)
	return first + ((7 - weekday) % 7 + (nth - 1) * 7) * DAY


## The slot times (Unix) that fall in the Eastern day holding `unix`, each
## {"slot", "at"}, earliest first.
static func _day_of(unix: int) -> Array[Dictionary]:
	var local := unix - eastern_behind(unix) * HOUR
	var midnight := local - posmod(local, DAY)
	var weekday := int(Time.get_datetime_dict_from_unix_time(midnight).weekday)
	var out: Array[Dictionary] = []
	for slot in SLOTS:
		if weekday in slot.days:
			var at_local := midnight + int(slot.hour) * HOUR + int(slot.minute) * 60
			# Back to UTC by the offset at that hour (a change of clocks at
			# 2 am never moves an afternoon or evening slot).
			out.append({"slot": slot, "at": at_local + eastern_behind(at_local + 5 * HOUR) * HOUR})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.at) < int(b.at))
	return out


## The next slot after `unix` ({"slot", "at"}), looking a week ahead.
static func next_after(unix: int) -> Dictionary:
	for d in 8:
		for entry in _day_of(unix + d * DAY):
			if int(entry.at) > unix:
				return entry
	return {}


## The slot whose time falls in (`from`, `to`], or {} for none. When a long
## gap holds several, the last.
static func due(from: int, to: int) -> Dictionary:
	if to <= from:
		return {}
	var found := {}
	var at := next_after(from)
	while not at.is_empty() and int(at.at) <= to:
		found = at.slot
		at = next_after(int(at.at))
	return found


## The War Room's line for the next slot while it is under `COUNTDOWN`
## away, or "".
static func countdown_line(unix: int) -> String:
	var next := next_after(unix)
	if next.is_empty():
		return ""
	var left := int(next.at) - unix
	if left > COUNTDOWN:
		return ""
	return "%s in %d:%02d" % [next.slot.title, left / 60, left % 60]
