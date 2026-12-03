extends RefCounted
## Checks for the scheduled war events (docs/solo-and-community.md 2.1,
## `core/war/war_schedule.gd`): War night every evening at 8 pm US Eastern
## and the Weekend push at 2 pm Eastern on Saturday and Sunday, daylight
## saving followed, the warlord they start in a world that takes part, and
## the War Room's countdown. Called from the test runner
## (`-- --groups war_schedule`).

const WarSchedule := preload("res://core/war/war_schedule.gd")
const PlazaLocals := preload("res://core/social/plaza_locals.gd")
## Wednesday 2 December 2026, noon Eastern (17:00 UTC): the runner's frozen clock.
const WED_NOON := 1796230800
const HOUR := 3600


static func run(t: Node) -> void:
	var frozen := WarSchedule.frozen_at
	_times(t)
	await _raid(t)
	WarSchedule.frozen_at = frozen


static func _times(t: Node) -> void:
	print("War schedule: the times")
	t.check(WarSchedule.eastern_behind(WED_NOON) == 5, "December is standard time, five hours behind UTC")
	t.check(WarSchedule.eastern_behind(WED_NOON - 147 * 86400) == 4, "July is daylight time, four behind")
	# Daylight saving in 2026 starts on Sunday 8 March at 2 am (7:00 UTC).
	var dst_starts := 1772953200
	t.check(WarSchedule.eastern_behind(dst_starts - 1) == 5 and WarSchedule.eastern_behind(dst_starts) == 4,
			"the clocks change on the second Sunday in March at 2 am")

	var next := WarSchedule.next_after(WED_NOON)
	t.check(next.slot.id == "war_night" and int(next.at) == WED_NOON + 8 * HOUR,
			"the next on a weekday is War night at 8 pm Eastern (%d)" % int(next.at))
	# Saturday 5 December: the Weekend push at 2 pm Eastern (19:00 UTC), then War night.
	var sat_morning := WED_NOON + 3 * 86400 - 3 * HOUR
	var push := WarSchedule.next_after(sat_morning)
	t.check(push.slot.id == "weekend_push" and int(push.at) == WED_NOON + 3 * 86400 + 2 * HOUR,
			"on Saturday the Weekend push comes at 2 pm Eastern")
	t.check(WarSchedule.next_after(int(push.at)).slot.id == "war_night", "and War night after it")
	var summer := WarSchedule.next_after(WED_NOON - 147 * 86400)
	t.check(int(summer.at) == WED_NOON - 147 * 86400 + 7 * HOUR,
			"in summer War night is still 8 pm Eastern (midnight UTC)")

	var night := WED_NOON + 8 * HOUR
	t.check(WarSchedule.due(night - 5, night).get("id", "") == "war_night"
			and WarSchedule.due(night, night + 5).is_empty() and WarSchedule.due(night - 10, night - 5).is_empty(),
			"a slot is due once, when its time passes")
	t.check(WarSchedule.countdown_line(night - 600) == "War night in 10:00"
			and WarSchedule.countdown_line(night - 2 * HOUR) == "", "the countdown runs in the last hour only")
	t.check(PlazaLocals.schedule_line(WED_NOON) == "Next call is War night, 8 pm Eastern. That's when everyone shows up."
			and PlazaLocals.schedule_line(night - 600).begins_with("War night in 10:00"),
			"Marlo tells you when the next call is")
	t.check(PlazaLocals.dispatch_lines({}).has(PlazaLocals.schedule_line(WarSchedule.now())), "and says it at his desk")


static func _raid(t: Node) -> void:
	print("War schedule: the event in the world")
	var night := WED_NOON + 8 * HOUR
	var ashfront := Worlds.get_world("ashfront")
	t.check(ashfront.scheduled_events and not Worlds.get_world("frostline").scheduled_events,
			"Ashfront takes part, Frostline does not")
	t.check(ashfront.clock_moments(night - 600).any(func(m: Dictionary) -> bool:
		return m.kind == "schedule" and m.text == "War night in 10:00"), "the War Room counts down to it")

	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(ashfront, 81)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	var feed: Array[String] = []
	raid.war_feed.connect(func(line: String) -> void: feed.append(line))
	WarSchedule.frozen_at = night - 30
	await t.frames(3)
	raid.end_event()
	t.check(raid.start_event("supply_pod"), "a supply pod is running")
	WarSchedule.frozen_at = night + 1
	await t.frames(3)
	t.check(raid.event.get("kind", "") == "warlord" and raid.event.get("title", "") == "War night",
			"at 8 pm Eastern War night replaces it with a warlord (%s)" % [raid.event])
	t.check(feed.any(func(line: String) -> bool: return line.begins_with("War night")), "and the war feed calls it")
	raid.end_event()
	WarSchedule.frozen_at = night + 60
	await t.frames(3)
	t.check(raid.event.is_empty(), "it starts once, not again a minute later")
	raid.queue_free()
	await t.frames(2)

	var late := Raid.new()
	t.add_child(late)
	WarSchedule.frozen_at = night + 120
	late.start_server(ashfront, 82)
	for bot in late.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	late.end_event()
	await t.frames(3)
	t.check(late.event.is_empty() or late.event.get("title", "") != "War night",
			"a world started after the slot never starts a late one")
	late.queue_free()
	await t.frames(2)
