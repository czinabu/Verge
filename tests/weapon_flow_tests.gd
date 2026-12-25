extends RefCounted
## How the katana, the spear, the hammer, the axe and the knife look on the
## body (`tools/blender/clips/<name>.py`, `MeleeClips`, docs/systems/melee.md
## "A set for each weapon"): each picks a set of its own; three taps are its
## three blows, swung from the shoulder with the trunk turning through them and
## a step under each; a heavy, and the ending two landed lights earn, never
## throw a hand or an elbow; both hands stay on a two-hander's handle; and a
## knife stays reversed in the fist. The measuring is the bare hands'
## (`fist_flow_tests.gd`).

const Flow := preload("res://tests/fist_flow_tests.gd")

## item -> [its set, ticks between taps, how far (m) the hand goes from where a
## light is drawn to where it ends, how far (degrees) the chest turns through
## the string].
const WEAPONS := {
	"blade_arc": ["katana", 14, 0.4, 60.0],
	"spear_lancer": ["spear", 14, 0.25, 40.0],
	"hammer_breaker": ["hammer", 42, 0.5, 60.0],
	"axe_splitter": ["axe", 20, 0.5, 60.0],
	"knife_gutter": ["knife", 14, 0.4, 60.0],
}
## The elbows and knees watched, each from the joint above it.
const HINGES := {"R": ["UpperArm.R", "LowerArm.R"], "L": ["UpperArm.L", "LowerArm.L"], "KR": ["UpperLeg.R", "LowerLeg.R"], "KL": ["UpperLeg.L", "LowerLeg.L"]}


static func run(t: Node) -> void:
	print("Each weapon in motion")
	Look.enabled = true
	for item: String in WEAPONS:
		await _weapon(t, item)
	Flow._seen.clear()
	Look.enabled = false


static func _weapon(t: Node, item: String) -> void:
	var want: Array = WEAPONS[item]
	var raid: Raid = await Flow._raid(t, [item])
	var p := raid.player
	p._draw_weapon(0)
	await t.frames(60)
	var clips: Node = p.get_node("Skin").clips
	var blade := p.get_active_weapon() as MeleeWeapon
	t.check(clips.set_for(blade) == want[0], "%s has a set of its own (%s)" % [item, clips.set_for(blade)])
	Flow._watch(p, clips)
	_watch_hands(p, clips, blade)
	await t.frames(5)

	var beat: int = want[1]
	_open(p)
	var string: Array[Dictionary] = await Flow._play(t, p, [0, beat, beat * 2], -1, 0, beat * 3 + 20, Vector2.ZERO, 130)
	var order: Array[String] = []
	for row in string:
		var clip := String(row["clip"])
		if clip != "" and not clip.ends_with("_Ready") and (order.is_empty() or order[-1] != clip):
			order.append(clip)
	t.check(order.size() == 3, "%s: three taps are three blows, one after the other (%s)" % [item, order])
	for blow in order.size():
		var went := _hand_goes(string.filter(func(row: Dictionary) -> bool: return row["clip"] == order[blow]))
		t.check(went > want[2], "%s: blow %d is swung from the shoulder, not from the chest (the hand goes %.2f m)" % [item, blow + 1, went])
	var turns := rad_to_deg(Flow._most(string, _chest) - Flow._least(string, _chest))
	t.check(turns > want[3], "%s: the trunk turns through the string (%.0f degrees)" % [item, turns])
	var feet: Dictionary = Flow._feet(string.slice(2))
	t.check(feet["steps"] >= 3 and feet["slide"] < 0.1,
			"%s: the feet step under it and never slide (%d steps, %.3f m in a tick at most)" % [item, feet["steps"], feet["slide"]])
	_check_hands(t, item, "the string", string)

	_open(p)
	var heavy: Array[Dictionary] = await Flow._play(t, p, [], 0, 50, 120, Vector2.ZERO, 130)
	_check_hands(t, item, "a heavy", heavy)

	_open(p)
	await t.frames(130)
	var ending: Array[Dictionary] = await _finish(t, p, blade, beat)
	t.check(ending.any(func(row: Dictionary) -> bool: return String(row["clip"]).ends_with("_Finish")),
			"%s: two lights that land and a heavy bring its ending" % item)
	_check_hands(t, item, "its ending", ending)
	raid.queue_free()
	await t.frames(2)


## The string of two lights that both landed (nobody stands here, so it is
## said they did) and the heavy they earn.
static func _finish(t: Node, p: Actor, blade: MeleeWeapon, beat: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in beat * 2 + 110:
		var held := i >= beat * 2 and i < beat * 2 + 34
		p.cmd.primary_pressed = i in [0, beat, beat * 2]
		p.cmd.primary = p.cmd.primary_pressed or held
		if i == beat * 2:
			blade.string_hits = blade.combo_step
		await t.frames(1)
		p.cmd.primary_pressed = false
		rows.append(Flow._seen.duplicate())
	p.cmd.primary = false
	return rows


## Adds what the limbs do to what is seen each tick: where each elbow and knee
## lies from its shoulder or hip, how far the off hand's palm is from the handle's line, and
## how the blade runs along the fist (1 out of the thumb's side, -1 the little
## finger's).
static func _watch_hands(p: Actor, clips: Node, blade: MeleeWeapon) -> void:
	var skeleton: Skeleton3D = clips.skeleton
	var arm: Variant = clips.arm
	skeleton.skeleton_updated.connect(func() -> void:
		var at := func(bone_name: String) -> Vector3: return skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin
		for side: String in HINGES:
			Flow._seen["hinge" + side] = at.call(HINGES[side][1]) - at.call(HINGES[side][0])
		var across: Vector3 = at.call("UpperArm.L") - at.call("UpperArm.R")
		Flow._seen["chest"] = atan2(across.z, -across.x)
		if blade.visual == null:
			return
		var line := blade.visual.global_basis.y.normalized()
		var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(arm._wrist)
		Flow._seen["along"] = (wrist.basis.orthonormalized() * (arm._grip_axis as Vector3)).normalized().dot(line)
		if blade.is_two_handed() and arm._off_hold_point != null:
			var off: Vector3 = skeleton.global_transform * (skeleton.get_bone_global_pose(arm._off_wrist) * (arm._off_hold_point as Vector3))
			var from := off - blade.visual.global_position
			Flow._seen["off_handle"] = (from - line * from.dot(line)).length())


static func _chest(row: Dictionary) -> float:
	return row["chest"]


## The furthest the weapon hand gets from any place it was in, in the
## actor's frame.
static func _hand_goes(rows: Array[Dictionary]) -> float:
	var most := 0.0
	for a in rows:
		for b in rows:
			most = maxf(most, (a["Wrist.R"] as Vector3).distance_to(b["Wrist.R"]))
	return most


static func _check_hands(t: Node, item: String, what: String, rows: Array[Dictionary]) -> void:
	# A joint thrown over goes there and back in two ticks. The fastest of
	# these swings turn an elbow or a stepping knee round by 8 cm.
	var kink := 0.0
	var off := 0.0
	var loose := 0
	for i in range(3, rows.size()):
		for side: String in HINGES:
			var went: Vector3 = rows[i - 1]["hinge" + side] - rows[i - 2]["hinge" + side]
			var back: Vector3 = rows[i]["hinge" + side] - rows[i - 1]["hinge" + side]
			if went.dot(back) < 0.0:
				var there := minf(went.length(), -went.normalized().dot(back))
				kink = maxf(kink, there)
		off = maxf(off, rows[i].get("off_handle", 0.0))
		if rows[i].get("off_handle", 0.0) > 0.02:
			loose += 1
	print("  %s, %s: joints there and back %.3f m, off hand %.3f m, off for %d ticks" % [item, what, kink, off, loose])
	t.check(kink < 0.1, "%s: %s never throws an elbow or a knee over (%.3f m there and back)" % [item, what, kink])
	if rows[-1].has("off_handle"):
		t.check(loose <= 2 and off < 0.05, "%s: %s keeps both hands on the handle (%.3f m off it at most, %d ticks)" % [item, what, off, loose])
	var sign := -1.0 if item == "knife_gutter" else 1.0
	var held: float = Flow._least(rows.slice(3), func(row: Dictionary) -> float: return float(row["along"]) * sign)
	t.check(held > 0.7, "%s: %s keeps the weapon the same way round in the fist (%.2f)" % [item, what, held])


static func _open(p: Actor) -> void:
	p.global_position = Vector3(12.0, 0.05, 32.0)
	p.velocity = Vector3.ZERO
