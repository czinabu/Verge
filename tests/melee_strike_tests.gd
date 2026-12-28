extends RefCounted
## What of a melee weapon meets the foe: the head, blade or point, never the
## haft or the hilt; and where the hand holds it to swing it so. A haft is
## held well up from its foot (`Look.haft_grip`), a hilt under its guard, and
## with both hands on it the off one is a good way from the other
## (docs/systems/melee.md, "Where a weapon is held"). `melee_orientation_tests.gd`
## checks which face leads.

const Turn := preload("res://tests/melee_turn_tests.gd")
## Each kind of weapon: the least and most of its length under the hand, how
## far apart its two hands are at least (0: one hand), and where along its
## length the striking part starts.
const WEAPONS := {
	"axe_splitter": [0.22, 0.4, 0.0, 0.74],
	"hammer_breaker": [0.28, 0.45, 0.2, 0.83],
	"spear_lancer": [0.18, 0.32, 0.25, 0.82],
	"blade_arc": [0.12, 0.25, 0.14, 0.28],
	"blade_scrap": [0.12, 0.25, 0.0, 0.32],
	"knife_gutter": [0.15, 0.35, 0.0, 0.42],
}
## The furthest (m) the striking part may be from the middle of the foe at the
## nearest it comes round the hit.
const MEETS := 0.8
## Ticks either side of the hit.
const ROUND := 1


static func run(t: Node) -> void:
	print("Melee weapons are held right and land with the right end")
	Look.enabled = true
	for id: String in WEAPONS:
		await _check(t, id)
	Look.enabled = false


static func _check(t: Node, id: String) -> void:
	var want: Array = WEAPONS[id]
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(5)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -1.6), 3, false, "blades", 1)
	foe.set_meta("raider_kit", true)
	await t.frames(5)
	Turn._mindless(foe)
	await Turn._arm(t, p, id)
	await t.frames(60)
	var blade := p.get_active_weapon() as MeleeWeapon
	var holder: Node3D = blade.visual.get_node("Model")
	var span := _span(holder)
	var length := span.y - span.x
	var under := (-holder.position.y - span.x) / length
	t.check(under >= want[0] and under <= want[1], "%s: the hand is %.0f%% up it" % [id, under * 100.0])
	if want[2] > 0.0:
		var apart := absf(p.get_node("Skin").arm.clip_slide)
		t.check(apart >= want[2], "%s: its two hands are %.2f m apart" % [id, apart])
	var hits := []
	blade.contact.connect(func(_a: Actor, how: String, _at: Vector3) -> void: hits.append(how))
	var beat: int = maxi(20, ceili((blade.light_windup + blade.light_recover) * 60.0) + 14)
	# A spear is fought with from further off.
	var gap := 1.9 if id == "spear_lancer" else 1.3
	# Lights to press, and when a heavy is.
	var moves := {"string": [beat * 3 + 20, [0, beat, beat * 2], -1], "heavy": [100, [], 0],
			"opener": [beat + 80, [0], beat], "finish": [beat * 2 + 110, [0, beat], beat * 2]}
	var seen := {}
	for move: String in moves:
		await Turn._ready_up(t, p, foe, home, gap)
		p.cmd.move = Vector2.ZERO
		await t.frames(40)
		p.global_position = home
		foe.global_position = home + Vector3(0, 0, -gap)
		await t.frames(3)
		var m: Array = moves[move]
		var track: Array[Vector2] = []
		var landed := []
		for i: int in m[0]:
			Turn._face(p, foe)
			p.cmd.primary_pressed = i in (m[1] as Array) or i == m[2]
			p.cmd.primary = (m[2] >= 0 and i >= m[2] and i < m[2] + 40) or i in (m[1] as Array)
			if i == m[2]:
				blade.string_hits = blade.combo_step
			var was := hits.size()
			await t.frames(1)
			p.cmd.primary_pressed = false
			track.append(_near(holder, span, want[3], foe))
			var clip := String(p.get_node("Skin").clips.clip)
			if hits.size() > was and clip != "":
				landed.append([track.size() - 1, clip])
		for hit: Array in landed:
			if seen.has(hit[1]):
				continue
			var best := Vector2(INF, INF)
			for i in range(maxi(hit[0] - ROUND, 0), mini(hit[0] + ROUND, track.size() - 1) + 1):
				if track[i].x < best.x:
					best = track[i]
			seen[hit[1]] = true
			t.check(best.x <= best.y and best.x < MEETS, "%s: %s lands with the striking end (%.2f m off, the rest %.2f)"
					% [id, hit[1], best.x, best.y])
	t.check(seen.size() >= 5, "%s: its blows land (%d kinds)" % [id, seen.size()])
	raid.queue_free()
	await t.frames(2)


## The model's foot and top along its length, in its holder's space.
static func _span(holder: Node3D) -> Vector2:
	var out := Vector2(INF, -INF)
	for part: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var x := holder.global_transform.affine_inverse() * part.global_transform
		for v in part.mesh.get_faces():
			var y := (x * v).y
			out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


## How near (m) the striking part (from `share` of the length up) and the rest
## of the weapon are to the line up the middle of `foe`.
static func _near(holder: Node3D, span: Vector2, share: float, foe: Actor) -> Vector2:
	var out := Vector2(9.0, 9.0)
	for k in 25:
		var at := holder.global_transform * Vector3(0.0, lerpf(span.x, span.y, k / 24.0), 0.0) - foe.global_position
		if at.y < 0.0 or at.y > 1.95:
			continue
		var off := Vector2(at.x, at.z).length()
		if k / 24.0 >= share:
			out.x = minf(out.x, off)
		else:
			out.y = minf(out.y, off)
	return out
