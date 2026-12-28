extends RefCounted
## How the one-handed blade's cuts look on the body (`tools/blender/clips/
## sword.py`, `MeleeClips`, docs/systems/melee.md "The one-handed blade"):
## each cut goes on from where the last one ended, lands on an arm that is
## out but not locked, and never hangs at its end; the feet step under a
## string; a heavy held down never jumps, off no cut, one or two, with the
## sword and the hookblade; a slow foe's windup still moves all the way; and
## the stance after a cut is let go for the ready carry by itself. The
## measuring is the bare hands' (`fist_flow_tests.gd`).

const Flow := preload("res://tests/fist_flow_tests.gd")


static func run(t: Node) -> void:
	print("One-handed blade in motion")
	Look.enabled = true
	await _blade(t, "blade_scrap", "m", "")
	await _blade(t, "blade_scrap", "f", "frame_bulwark")
	await _blade(t, "blade_hook", "f", "")
	Flow._seen.clear()
	Look.enabled = false


static func _blade(t: Node, item: String, build: String, frame: String) -> void:
	var raid: Raid = await Flow._raid(t, [item])
	var p := raid.player
	Look.set_appearance(p, {"build": build})
	if frame != "":
		p.frame_id = frame
	p._draw_weapon(0)
	await t.frames(60)
	var clips: Node = p.get_node("Skin").clips
	var who := "%s, %s build%s" % [item, build, ", heavy frame" if frame != "" else ""]
	Flow._watch(p, clips)
	await t.frames(5)

	# In open ground: a blow steps toward a dummy in reach.
	_open(p)
	var string: Array[Dictionary] = await Flow._play(t, p, [0, 14, 28], -1, 0, 60, Vector2.ZERO, 130)
	_check_string(t, who, string)
	# (Not the press itself: the ready carry's own legs shift as they go.)
	var feet: Dictionary = Flow._feet(string.slice(2))
	t.check(feet["slide"] < 0.04 and feet["steps"] >= 2,
			"%s: both feet step under it and never slide (%d steps, %.3f m in a tick at most)" % [who, feet["steps"], feet["slide"]])
	for held: Array in [["a heavy held down", [], 0], ["held after a cut", [0], 14], ["held after two", [0, 14], 28]]:
		_open(p)
		var rows: Array[Dictionary] = await Flow._play(t, p, held[1], held[2], 30, held[2] + 60, Vector2.ZERO, 130)
		# (The first tap or hold comes out of the ready carry, at a cut's own pace.)
		var jump: float = Flow._jump(rows, held[2] + 1, held[2] + 20)
		t.check(jump < (0.25 if held[2] == 0 else 0.16), "%s: %s never jumps (%.3f m in a tick at most)" % [who, held[0], jump])
		var knees := _knees(rows)
		t.check(knees < 0.45, "%s: %s, no knee is thrown round its leg (%.2f rad in a tick at most)" % [who, held[0], knees])
	if item == "blade_scrap" and build == "m":
		await _once(t, p, clips)
	raid.queue_free()
	await t.frames(2)


## What needs looking at once, not on every build.
static func _once(t: Node, p: Actor, clips: Node) -> void:
	await Flow._play(t, p, [0], -1, 0, 60, Vector2.ZERO, 130)
	t.check(clips.clip == "Verge_Sword_Ready" and clips.weight > 0.99, "after a cut the blade waits in its stance")
	var let_go: Array[Dictionary] = await Flow._play(t, p, [], -1, 0, 120, Vector2.ZERO, 0)
	t.check(clips.weight <= 0.0, "and goes back to the ready carry by itself a while later")
	var drift: float = Flow._jump(let_go, 1, let_go.size())
	t.check(drift < 0.04, "without a twitch (%.3f m in a tick at most)" % drift)

	for way: Array in [["at a run", Vector2(0, 1), Vector3(12.0, 0.05, 34.0)], ["strafing right", Vector2(1, 0), Vector3(2.0, 0.05, 30.0)],
			["strafing left", Vector2(-1, 0), Vector3(16.0, 0.05, 30.0)]]:
		p.global_position = way[2]
		p.velocity = Vector3.ZERO
		p.cmd.move = way[1]
		var rows: Array[Dictionary] = await Flow._play(t, p, [0, 20, 40], -1, 0, 80, way[1], 50)
		p.cmd.move = Vector2.ZERO
		_check_string(t, way[0], rows)

	# A foe's slow windup, first on its own, then coming on from a cut.
	var blade := p.get_active_weapon() as MeleeWeapon
	var windup := blade.light_windup
	blade.light_windup = 0.5
	_open(p)
	var slow: Array[Dictionary] = await Flow._play(t, p, [0, 48], -1, 0, 100, Vector2.ZERO, 130)
	for from: int in [0, 48]:
		var still := 0
		var longest := 0
		for i in range(from + 2, from + 26):
			var moved: float = slow[i]["Wrist.R"].distance_to(slow[i - 1]["Wrist.R"])
			still = still + 1 if moved < 0.001 else 0
			longest = maxi(longest, still)
		# (The second shows a follow-up's tell on top.)
		var went: float = slow[from]["Wrist.R"].distance_to(slow[from + (26 if from == 0 else 32)]["Wrist.R"])
		print("  slow windup from %d: hand went %.2f m, still for %d ticks" % [from, went, longest])
		t.check(went > 0.12 and longest < 6, "a slow windup is seen all the way (%.2f m, still for %d ticks)" % [went, longest])
	blade.light_windup = windup


static func _open(p: Actor) -> void:
	p.global_position = Vector3(12.0, 0.05, 32.0)
	p.velocity = Vector3.ZERO


static func _check_string(t: Node, who: String, rows: Array[Dictionary]) -> void:
	var order: Array[String] = []
	var starts: Array[int] = []
	var straightest := 0.0
	var hang := INF
	for i in range(1, rows.size()):
		var clip: String = rows[i]["clip"]
		if clip != "" and clip != "Verge_Sword_Ready" and (order.is_empty() or order[-1] != clip):
			order.append(clip)
			starts.append(i)
	# From the hit on: out, but bent, and still travelling as the next begins.
	for start in starts.slice(1):
		for i in range(start - 9, start - 1):
			straightest = maxf(straightest, Flow._straight(rows[i], "R"))
			hang = minf(hang, rows[i]["Wrist.R"].distance_to(rows[i - 1]["Wrist.R"]))
	# (A strafe picks the side of the first cut, and the rest alternate from it.)
	t.check(order.size() == 3, "%s: three taps are three cuts, one after the other (%s)" % [who, order])
	t.check(straightest > 0.9 and straightest < 0.995, "%s: the cuts land on an arm that is out, not locked (%.3f of it)" % [who, straightest])
	t.check(hang > 0.004, "%s: and never hang after the hit (%.3f m in a tick at least)" % [who, hang])
	# As the next cut takes over, the hand is where the last one left it: it
	# never comes home between them (ten ticks on it is on its way again).
	var join := 0.0
	for start in starts.slice(1):
		join = maxf(join, Flow._jump(rows, start, start + 2))
	# (A forehand after a backhand, a strafe to the right's second cut, is
	# drawn on back from there as it loads.)
	var most := 0.4 if order[0] == "Verge_Sword_Light_L" else 0.2
	var home: float = minf(rows[starts[1] + 3]["Wrist.R"].distance_to(rows[starts[1] - 1]["Wrist.R"]), 1.0)
	t.check(join < 0.12 and home < most, "%s: each starts where the last one ended (%.3f m in a tick, %.2f m from there as it loads)" % [who, join, home])


## The most the way a knee points off its leg's line turns in a tick, radians.
static func _knees(rows: Array[Dictionary]) -> float:
	var most := 0.0
	for side: String in ["L", "R"]:
		var last := Vector3.ZERO
		for row in rows:
			var hip: Vector3 = row["UpperLeg." + side]
			var line: Vector3 = (row["Foot." + side] - hip).normalized()
			var off: Vector3 = (row["LowerLeg." + side] - hip).slide(line)
			# (Nearly straight, a leg's knee points no way worth measuring.)
			if off.length() < 0.04:
				last = Vector3.ZERO
				continue
			if last != Vector3.ZERO:
				most = maxf(most, last.angle_to(off))
			last = off
	return most
