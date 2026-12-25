extends RefCounted
## Strafing in a duel (docs/systems/melee.md "Fighting footwork"): facing a foe
## with no blow thrown, whatever is in the hands, a body circles in long steps
## that pass each other, turns straight back off a planted foot and stops with
## no leg flung, no toe in the ground and its head level.
## `--duel-strafe-only` films the same moves.

const Flow := preload("res://tests/fist_flow_tests.gd")
const Film := preload("res://tests/visual/duel_strafe.gd")

const HELD := ["blade_scrap", "", "blade_arc"]


static func run(t: Node) -> void:
	print("Strafing in a duel")
	Look.enabled = true
	for held: String in HELD:
		await _held(t, held)
	Flow._seen.clear()
	Look.enabled = false


static func _held(t: Node, held: String) -> void:
	var raid := await Flow._raid(t, [] if held == "" else [held])
	var p := raid.player
	p._draw_weapon(Actor.FISTS if held == "" else 0)
	var home := Vector3(12.0, 0.05, 32.0)
	var foe := raid.spawn_bot("Foe", home + Vector3(0.0, 0.0, -3.5), 7, false, "blades", -2, ["blade_scrap"])
	foe.weapons_locked = false
	foe._draw_weapon(0)
	# (Long enough that no blow, nor drawing, has anything left to show.)
	await t.frames(120)
	Flow._watch(p, p.get_node("Skin").clips)
	for row: Array in Film.ROWS:
		p.global_position = home
		p.velocity = Vector3.ZERO
		p.cmd.move = Vector2.ZERO
		p.cmd.yaw = 0.0
		foe.global_position = home + Vector3(0.0, 0.0, -3.5)
		await t.frames(60)
		_judge(t, await _go(t, p, foe, row[1]), "%s, %s" % [held if held != "" else "fists", row[0]], String(row[0]).begins_with("round"))
	raid.queue_free()
	await t.frames(2)


static func _go(t: Node, p: Actor, foe: Actor, parts: Array) -> Array[Dictionary]:
	var clips: Node = p.get_node("Skin").clips
	var rows: Array[Dictionary] = []
	for part: Array in parts:
		for i in int(part[1]):
			p.cmd.move = part[0]
			p.cmd.yaw = Film.facing(p, foe)
			await t.frames(1)
			var row := Flow._seen.duplicate()
			row["moving"] = Vector2(p.velocity.x, p.velocity.z).length() > 1.0
			row["shuffles"] = clips.shuffles()
			row["down"] = [clips._walk.running and not clips._walk.up[0], clips._walk.running and not clips._walk.up[1]]
			rows.append(row)
	return rows


static func _judge(t: Node, rows: Array[Dictionary], who: String, circling: bool) -> void:
	var dragged := 0
	var slide := 0.0
	var nod := 0.0
	var under := INF
	var high := 0.0
	var flung := 0.0
	var steps := [0, 0]
	var apart := [INF, -INF]
	for i in range(1, rows.size()):
		var now := rows[i]
		var last := rows[i - 1]
		if now["moving"] and not now["shuffles"]:
			dragged += 1
		for k in 2:
			var side: String = ["L", "R"][k]
			under = minf(under, now["Toe." + side].y)
			high = maxf(high, now["Toe." + side].y)
			if now["down"][k] and last["down"][k]:
				var moved: Vector3 = now["ground" + side] - last["ground" + side]
				slide = maxf(slide, Vector2(moved.x, moved.z).length())
			if now["down"][k] and not last["down"][k] and i > 30:
				steps[k] += 1
		nod = maxf(nod, absf(now["Head"].y - last["Head"].y))
		flung = maxf(flung, Flow._turned(now))
		if i > 30:
			var gap: float = now["Toe.R"].x - now["Toe.L"].x
			apart = [minf(apart[0], gap), maxf(apart[1], gap)]
	t.check(dragged == 0, "%s: with a foe in front the feet step under the body (%d ticks they did not)" % [who, dragged])
	t.check(slide < 0.04, "%s: a foot on the ground stays where it stands (%.3f m in a tick at most)" % [who, slide])
	t.check(under > -0.03 and high < 0.3, "%s: the toes stay between the ground and the shin (%.2f to %.2f m)" % [who, under, high])
	t.check(flung < 35.0, "%s: no leg or arm is flung round (%.0f degrees in a tick at most)" % [who, flung])
	t.check(nod < 0.02, "%s: the head rises and sinks without a jolt (%.3f m in a tick at most)" % [who, nod])
	if circling:
		# (A second of it, once it is under way. The old shuffle took seven.)
		t.check(absi(steps[0] - steps[1]) <= 1 and steps[0] + steps[1] >= 3 and steps[0] + steps[1] <= 5,
				"%s: long steps in turn (%d and %d in a second)" % [who, steps[0], steps[1]])
		t.check(apart[0] < -0.15 and apart[1] > 0.4, "%s: that pass each other (%.2f m across to %.2f m apart)" % [who, -apart[0], apart[1]])
