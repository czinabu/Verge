extends RefCounted
## Fighting footwork on the move (`core/visual/fight_steps.gd`,
## docs/systems/melee.md "Fighting footwork"): with a blow thrown or a foe in
## front, a body with its fists or a one-handed blade up shuffles in its
## stance whichever way it goes. Its feet stay where they stand, take turns and
## do not pass each other while the blows come (between them, circling, they
## do: `duel_strafe_tests.gd`), no knee is thrown round, a turn of the stick is followed
## without a snap, and out of the fight, or sprinting, it runs as before.

const Sword := preload("res://tests/sword_flow_tests.gd")
const Flow := preload("res://tests/fist_flow_tests.gd")

const WAYS := [["ahead", Vector2(0, 1)], ["back", Vector2(0, -1)], ["left", Vector2(-1, 0)], ["right", Vector2(1, 0)],
		["ahead and to the right", Vector2(0.7, 0.7)]]


static func run(t: Node) -> void:
	print("Fighting footwork")
	Look.enabled = true
	for held: String in ["", "blade_scrap"]:
		await _held(t, held)
	Flow._seen.clear()
	Look.enabled = false


static func _held(t: Node, held: String) -> void:
	var raid := await Flow._raid(t, [] if held == "" else [held])
	var p := raid.player
	p._draw_weapon(Actor.FISTS if held == "" else 0)
	await t.frames(60)
	var clips: Node = p.get_node("Skin").clips
	Flow._watch(p, clips)
	var who := "fists" if held == "" else "a blade"
	for way: Array in WAYS:
		_place(p, way[1])
		var before := await _go(t, p, clips, way[1], 40, [])
		t.check(not before[-1]["shuffles"], "%s, going %s with nobody about: an ordinary run" % [who, way[0]])
		var rows := await _go(t, p, clips, way[1], 75, [0, 14, 28])
		t.check(rows[3]["shuffles"] and rows[-1]["shuffles"], "%s, a blow thrown going %s: the body shuffles" % [who, way[0]])
		_judge(t, rows, 14, "%s, going %s" % [who, way[0]], way[1], maxf(_snap(before), 0.3))
		t.check(Flow._whirl(rows) < 1.5, "%s, going %s: no arm whirls (%.2f rad in a tick at most)" % [who, way[0], Flow._whirl(rows)])
		# (The string's last blow is paid out before the next run.)
		p.cmd.move = Vector2.ZERO
		await t.frames(40)
	# One way and straight back the other, and to a stop.
	_place(p, Vector2(1, 0))
	await _go(t, p, clips, Vector2(1, 0), 30, [0])
	var turned := await _go(t, p, clips, Vector2(-1, 0), 40, [0])
	turned.append_array(await _go(t, p, clips, Vector2.ZERO, 40, [0]))
	t.check(_snap(turned) < 0.27, "%s, turned back and stopped: no foot jumps (%.2f m in a tick at most)" % [who, _snap(turned)])
	t.check(Sword._knees(turned) < 1.0, "and no knee is thrown round its leg (%.2f rad in a tick at most)" % Sword._knees(turned))
	# Sprinting off, and once the fight is over.
	_place(p, Vector2(0, 1))
	await _go(t, p, clips, Vector2(0, 1), 20, [0])
	p.cmd.sprint = true
	var off := await _go(t, p, clips, Vector2(0, 1), 20, [])
	t.check(not off[-1]["shuffles"] and clips.legs < 0.1, "%s, sprinting off: the run has the legs again" % who)
	p.cmd.sprint = false
	p.cmd.move = Vector2.ZERO
	raid.queue_free()
	await t.frames(2)


static func _place(p: Actor, move: Vector2) -> void:
	# (In open ground: a blow steps toward a dummy in reach.)
	p.global_position = Vector3(12.0 - move.x * 8.0, 0.05, 32.0 + move.y * 4.0)
	p.velocity = Vector3.ZERO
	p.get_node("Skin").clips._fight_left = 0.0


static func _go(t: Node, p: Actor, clips: Node, move: Vector2, ticks: int, taps: Array) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in ticks:
		p.cmd.move = move
		p.cmd.primary_pressed = i in taps
		p.cmd.primary = i in taps
		await t.frames(1)
		p.cmd.primary_pressed = false
		var row := Flow._seen.duplicate()
		row["shuffles"] = clips.shuffles()
		row["down"] = [clips._walk.running and not clips._walk.up[0], clips._walk.running and not clips._walk.up[1]]
		row["leading"] = clips._walk.leading
		row["passing"] = clips._walk.passing
		row["at"] = p.global_position
		rows.append(row)
	p.cmd.primary = false
	return rows


static func _judge(t: Node, rows: Array[Dictionary], from: int, who: String, move: Vector2, usual: float) -> void:
	var slide := 0.0
	var steps := [0, 0]
	var crossed := 0.0
	var way := Vector3(move.x, 0.0, -move.y).normalized()
	var settled := true
	var high := -INF
	var low := INF
	var under := INF
	for i in range(from, rows.size()):
		for k in 2:
			var side: String = ["L", "R"][k]
			if rows[i]["down"][k] and rows[i - 1]["down"][k]:
				var moved: Vector3 = rows[i]["ground" + side] - rows[i - 1]["ground" + side]
				slide = maxf(slide, Vector2(moved.x, moved.z).length())
			if rows[i]["down"][k] and not rows[i - 1]["down"][k]:
				steps[k] += 1
		var lead := "L" if rows[i]["leading"] == 0 else "R"
		var other := "R" if lead == "L" else "L"
		# (Turned round mid step, the new leading foot first has to come by.)
		settled = (settled and rows[i]["leading"] == rows[i - 1]["leading"]) or rows[i]["down"][rows[i]["leading"]]
		if settled and rows[i]["passing"] < 0.05:
			crossed = maxf(crossed, ((rows[i]["Toe." + other] - rows[i]["Toe." + lead]) as Vector3).dot(way))
		under = minf(under, minf(rows[i]["Toe.L"].y, rows[i]["Toe.R"].y))
		high = maxf(high, rows[i]["Head"].y)
		low = minf(low, rows[i]["Head"].y)
	t.check(slide < 0.03, "%s: a foot on the ground stays where it stands (%.3f m in a tick at most)" % [who, slide])
	t.check(steps[0] >= 2 and steps[1] >= 2 and absi(steps[0] - steps[1]) <= 2, "%s: the feet take turns (%d and %d steps)" % [who, steps[0], steps[1]])
	t.check(crossed < 0.1, "%s: and never pass each other under a blow (%.2f m at most)" % [who, crossed])
	t.check(_snap(rows) <= usual, "%s: neither foot jumps, coming out of the run included (%.2f m in a tick at most, %.2f allowed)" % [who, _snap(rows), usual])
	t.check(under > -0.03, "%s: no toe goes through the ground (%.2f m)" % [who, under])
	t.check(Sword._knees(rows) < 0.8, "%s: no knee is thrown round its leg (%.2f rad in a tick at most)" % [who, Sword._knees(rows)])
	t.check(high - low < 0.15, "%s: the head stays level (%.2f m up and down)" % [who, high - low])


## The furthest a foot goes over the body in one tick.
static func _snap(rows: Array[Dictionary]) -> float:
	var most := 0.0
	for i in range(1, rows.size()):
		for bone: String in ["Toe.L", "Toe.R"]:
			most = maxf(most, (rows[i][bone] as Vector3).distance_to(rows[i - 1][bone]))
	return most
