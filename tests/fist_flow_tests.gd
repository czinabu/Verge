extends RefCounted
## How the bare hands' blows look on the body (`tools/blender/clips/fists.py`,
## `MeleeClips`, docs/systems/melee.md "Bare hands"): a punch shows at once
## and goes out to a straight arm, standing and at a run, a hook stays bent,
## the other fist stays home with its elbow hanging, on a man's and a
## woman's build and in heavy armor, no arm whirls between blows, no knee is
## thrown round, the feet step under a string and land flat, the stance
## between blows is never a held frame and never twitches, a heavy held
## down never jumps, and a run or a strafe changes none of it.

const BONES := ["UpperArm.L", "LowerArm.L", "Wrist.L", "Middle1.L", "UpperArm.R", "LowerArm.R", "Wrist.R", "Middle1.R",
		"Head", "UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R", "Foot.L", "Foot.R", "Toe.L", "Toe.R"]

static var _seen := {}


static func run(t: Node) -> void:
	print("Bare hands in motion")
	Look.enabled = true
	await _fists(t, "m", "")
	await _fists(t, "f", "")
	await _fists(t, "f", "frame_bulwark")
	await _blade_held(t)
	_seen.clear()
	Look.enabled = false


static func _fists(t: Node, build: String, frame: String) -> void:
	var raid := await _raid(t, [])
	var p := raid.player
	Look.set_appearance(p, {"build": build})
	if frame != "":
		p.frame_id = frame
	p._draw_weapon(Actor.FISTS)
	await t.frames(60)
	var clips: Node = p.get_node("Skin").clips
	var who := "%s build%s" % [build, ", in the heavy frame" if frame != "" else ""]
	t.check(clips.clip == "Verge_Fists_Ready", "%s: the bare hands stand in their stance" % who)
	_watch(p, clips)
	await t.frames(5)

	var stand := await _play(t, p, [], -1, 0, 80)
	var elbows := maxf(_most(stand, _elbow.bind("L")), _most(stand, _elbow.bind("R")))
	t.check(elbows < (80.0 if frame != "" else 65.0), "%s: in the stance both elbows hang (%.0f degrees off it at most)" % [who, elbows])
	var string := await _play(t, p, [0, 14, 28], -1, 0, 60)
	var cover := _covering(string)
	t.check(cover < (95.0 if frame != "" else 85.0),
			"%s: behind a blow the other elbow never wings out level with the shoulder (%.0f degrees off hanging)" % [who, cover])
	var least := minf(_least(string, _ahead.bind("L")), _least(string, _ahead.bind("R")))
	t.check(least > 0.1, "%s: neither fist ever goes back behind the body (%.2f m ahead at least)" % [who, least])
	if build == "m":
		await _man(t, p, clips, stand, string)
	raid.queue_free()
	await t.frames(2)


## What needs looking at once, not on every build.
static func _man(t: Node, p: Actor, clips: Node, stand: Array[Dictionary], string: Array[Dictionary]) -> void:
	var low := _least(stand, _height.bind("Wrist.L"))
	var high := _most(stand, _height.bind("Wrist.L"))
	t.check(high - low > 0.006 and high - low < 0.06, "the stance breathes and shifts, never a held frame (%.3f m)" % (high - low))
	t.check(low > 1.2 and _least(stand, _height.bind("Wrist.R")) > 1.2, "with both fists up by the chin, not at the belly")
	var twitch := _most(stand, _turned)
	t.check(twitch < 1.5, "and nothing in it twitches (%.2f degrees in a tick at most)" % twitch)
	var cocked := maxf(_most(stand, _wrist.bind("L")), _most(stand, _wrist.bind("R")))
	t.check(cocked < 30.0, "the wrists run on from the forearms (%.0f degrees at most)" % cocked)

	var home := _ahead(string[0], "L")
	t.check(_ahead(string[2], "L") - home > 0.03, "a jab is on its way two ticks after the press (%.3f m)" % (_ahead(string[2], "L") - home))
	t.check(_most(string, _straight.bind("L")) > 0.9 and _most(string, _straight.bind("R")) > 0.9,
			"the jab and the cross go out to a nearly straight arm (%.2f, %.2f of it)"
			% [_most(string, _straight.bind("L")), _most(string, _straight.bind("R"))])
	for row in string:
		if row["clip"] == "Verge_Fists_Hook" and row["frame"] >= 5.0:
			t.check(_straight(row, "L") < 0.87, "the hook lands on a bent arm (%.2f of its length)" % _straight(row, "L"))
			break
	t.check(_whirl(string) < 1.2, "no arm whirls round between blows (%.2f rad in a tick at most)" % _whirl(string))
	var feet := _feet(string)
	t.check(feet["slide"] < 0.03, "a foot on the ground stays where it stands (%.3f m in a tick at most)" % feet["slide"])
	t.check(feet["steps"] >= 2, "and both step after the body (%d steps)" % feet["steps"])

	# Held: the light a tap would bring shows first, then the heavy.
	var heavy := await _play(t, p, [], 0, 40, 92)
	var finish := await _play(t, p, [0, 14], 28, 30, 104)
	for held: Array in [["held down", heavy, 0], ["held at the end of a string", finish, 28]]:
		var jump := _jump(held[1], held[2], held[2] + 12)
		t.check(jump < 0.15, "%s, a heavy winds up without a jump (%.3f m in a tick at most)" % [held[0], jump])
	var landed := _landing(heavy)
	t.check(landed > -INF and landed < 0.03, "the front foot lands its heavy flat, not on its toes (heel %.3f m up)" % landed)
	t.check(clips.locomotion != null and heavy[0]["flips"] == finish[-1]["flips"] and string[0]["flips"] == string[-1]["flips"],
			"no knee is thrown round its leg in any of it")

	await _play(t, p, [], -1, 0, 60)
	p.cmd.secondary = true
	await t.frames(30)
	t.check(clips.clip == "Verge_Fists_Guard" and stand[0]["Head"].y - _seen["Head"].y > 0.04
			and _seen["Wrist.R"].y - _seen["Head"].y > stand[0]["Wrist.R"].y - stand[0]["Head"].y + 0.05,
			"a guard shows: the body sinks and the fists come up in front of the face")
	p.cmd.secondary = false
	await t.frames(40)

	for way: Array in [["at a run", Vector2(0, 1), Vector3(12.0, 0.05, 34.0), ["L", "R"]],
			["strafing right", Vector2(1, 0), Vector3(2.0, 0.05, 30.0), ["R", "R"]],
			["strafing left", Vector2(-1, 0), Vector3(16.0, 0.05, 30.0), ["L", "L"]]]:
		# (In open ground: a punch steps toward a dummy in reach.)
		p.global_position = way[2]
		p.velocity = Vector3.ZERO
		p.cmd.move = way[1]
		var rows := await _play(t, p, [0, 14, 28], -1, 0, 60, way[1], 50)
		p.cmd.move = Vector2.ZERO
		var bend := maxf(_straight(rows[0], "L"), _straight(rows[0], "R"))
		var hang := maxf(_elbow(rows[0], "L"), _elbow(rows[0], "R"))
		t.check(bend < 0.9 and hang < 70.0, "%s both arms wait bent, elbows down (%.2f of their length, %.0f degrees)" % [way[0], bend, hang])
		var out := minf(_most(rows.slice(0, 14), _straight.bind(way[3][0])), _most(rows.slice(14, 28), _straight.bind(way[3][1])))
		t.check(out > 0.95 and _whirl(rows) < 1.2,
				"%s the first two punches go out to a straight arm, without a whirl (%.2f, %.2f rad)" % [way[0], out, _whirl(rows)])
		var again := 0.0
		for i in range(10, 18):
			again = maxf(again, _ahead(rows[i], way[3][0]) - _ahead(rows[i - 1], way[3][0]))
		t.check(again < 0.02, "%s the first fist only comes home before the next punch (%.3f m out again)" % [way[0], again])


## A blade's heavy starts as the light a tap would bring, too, and the
## change over, five ticks into the hold, threw the hand 40 cm in one.
static func _blade_held(t: Node) -> void:
	var raid := await _raid(t, ["blade_scrap"])
	var p := raid.player
	p._draw_weapon(0)
	await t.frames(60)
	_watch(p, p.get_node("Skin").clips)
	await t.frames(5)
	var held := await _play(t, p, [], 0, 30, 30)
	var jump := _jump(held, 5, 9)
	t.check(jump < 0.3, "a sword held down goes from the light's start into the heavy's without one either (%.3f m in a tick at most)" % jump)
	raid.queue_free()
	await t.frames(2)


static func _raid(t: Node, kit: Array) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, kit)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(10)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	return raid


## Keeps `_seen` as the body is posed: the skeleton puts its bones back after
## its modifiers. Places in the actor's frame, the toes also in the world.
static func _watch(p: Actor, clips: Node) -> void:
	var skeleton: Skeleton3D = clips.skeleton
	var limits: JointLimits = p.get_node("Skin").joint_limits
	limits.watch = true
	skeleton.skeleton_updated.connect(func() -> void:
		var to_actor := p.global_transform.affine_inverse() * skeleton.global_transform
		for bone_name: String in BONES:
			_seen[bone_name] = to_actor * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin
		for side: String in ["L", "R"]:
			_seen["ground" + side] = p.global_transform * (_seen["Toe." + side] as Vector3)
		var turns: Array[Quaternion] = []
		for bone in skeleton.get_bone_count():
			turns.append(skeleton.get_bone_pose_rotation(bone))
		_seen["before"] = _seen.get("turns", turns)
		_seen["turns"] = turns
		_seen["flips"] = limits.limbs_flipped
		_seen["clip"] = clips.clip
		_seen["frame"] = clips.frame)


## What was seen on each of `ticks` ticks: the light tapped on `taps`, the
## button held `held_for` ticks from `held_from` (-1 never).
static func _play(t: Node, p: Actor, taps: Array, held_from: int, held_for: int, ticks: int, move := Vector2.ZERO,
		settle := 60) -> Array[Dictionary]:
	await t.frames(settle)
	var rows: Array[Dictionary] = []
	for i in ticks:
		p.cmd.move = move
		p.cmd.primary_pressed = i in taps or i == held_from
		p.cmd.primary = i in taps or (held_from >= 0 and i >= held_from and i < held_from + held_for)
		if i == held_from:
			# Nobody stands here to be hit, and only blows that land earn an
			# ending (`MeleeWeapon.string_hits`): say they did.
			var melee := p.get_active_weapon() as MeleeWeapon
			melee.string_hits = melee.combo_step
		await t.frames(1)
		p.cmd.primary_pressed = false
		rows.append(_seen.duplicate())
	p.cmd.primary = false
	return rows


static func _most(rows: Array[Dictionary], what: Callable) -> float:
	return rows.reduce(func(so_far: float, row: Dictionary) -> float: return maxf(so_far, what.call(row)), -INF)


static func _least(rows: Array[Dictionary], what: Callable) -> float:
	return rows.reduce(func(so_far: float, row: Dictionary) -> float: return minf(so_far, what.call(row)), INF)


static func _height(row: Dictionary, bone: String) -> float:
	return row[bone].y


## How far ahead of the body's middle the fist is.
static func _ahead(row: Dictionary, side: String) -> float:
	return -row["Wrist." + side].z


## How straight the arm is: 1 locked out, 0.7 bent at a right angle.
static func _straight(row: Dictionary, side: String) -> float:
	var s: Vector3 = row["UpperArm." + side]
	var e: Vector3 = row["LowerArm." + side]
	var w: Vector3 = row["Wrist." + side]
	return s.distance_to(w) / maxf(s.distance_to(e) + e.distance_to(w), 0.001)


## Degrees the upper arm is off hanging straight down.
static func _elbow(row: Dictionary, side: String) -> float:
	return rad_to_deg((row["LowerArm." + side] - row["UpperArm." + side]).angle_to(Vector3.DOWN))


## Degrees the hand is off its forearm.
static func _wrist(row: Dictionary, side: String) -> float:
	return rad_to_deg((row["Middle1." + side] - row["Wrist." + side]).angle_to(row["Wrist." + side] - row["LowerArm." + side]))


## The most any bone turned since the tick before, degrees.
static func _turned(row: Dictionary) -> float:
	var most := 0.0
	for i in row["turns"].size():
		most = maxf(most, (row["turns"][i] as Quaternion).angle_to(row["before"][i]))
	return rad_to_deg(most)


## The highest the elbow of the arm that is not punching comes.
static func _covering(rows: Array[Dictionary]) -> float:
	var most := 0.0
	for row in rows:
		if row["clip"] in ["Verge_Fists_Jab", "Verge_Fists_Hook"]:
			most = maxf(most, _elbow(row, "R"))
		elif row["clip"] == "Verge_Fists_Cross" and row["frame"] > 1.0:
			most = maxf(most, _elbow(row, "L"))
	return most


## The most an upper arm or forearm turns in a tick, radians.
static func _whirl(rows: Array[Dictionary]) -> float:
	var most := 0.0
	for i in range(1, rows.size()):
		for bone: Array in [["UpperArm.L", "LowerArm.L"], ["LowerArm.L", "Wrist.L"], ["UpperArm.R", "LowerArm.R"], ["LowerArm.R", "Wrist.R"]]:
			most = maxf(most, (rows[i - 1][bone[1]] - rows[i - 1][bone[0]]).angle_to(rows[i][bone[1]] - rows[i][bone[0]]))
	return most


## The furthest a hand goes in one tick, from tick `from` up to `to`.
static func _jump(rows: Array[Dictionary], from: int, to: int) -> float:
	var most := 0.0
	for i in range(maxi(from, 1), mini(to, rows.size())):
		for bone: String in ["Wrist.L", "Wrist.R"]:
			most = maxf(most, rows[i][bone].distance_to(rows[i - 1][bone]))
	return most


## The most a foot on the ground slides in a tick, and the steps taken.
static func _feet(rows: Array[Dictionary]) -> Dictionary:
	var out := {"slide": 0.0, "steps": 0}
	var ground := minf(rows[0]["groundL"].y, rows[0]["groundR"].y) + 0.006
	for i in range(1, rows.size()):
		for side: String in ["groundL", "groundR"]:
			var was: Vector3 = rows[i - 1][side]
			var at: Vector3 = rows[i][side]
			if at.y > ground and was.y <= ground:
				out["steps"] += 1
			elif at.y <= ground and was.y <= ground:
				out["slide"] = maxf(out["slide"], Vector2(at.x - was.x, at.z - was.z).length())
	return out


## How much higher than in the stance the front foot's heel is as it comes
## down from the first step it takes; -INF if it takes none.
static func _landing(rows: Array[Dictionary]) -> float:
	var ground: float = rows[0]["groundL"].y + 0.006
	var flat: float = rows[0]["Foot.L"].y - rows[0]["Toe.L"].y
	var up := false
	for row in rows:
		if up and row["groundL"].y <= ground:
			return row["Foot.L"].y - row["Toe.L"].y - flat
		up = up or row["groundL"].y > ground + 0.02
	return -INF
