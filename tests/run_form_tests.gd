extends RefCounted
## The run moves like a runner's (Caleb: it must look symmetrical and the
## joints must swing how a regular runner's do). On the Test Range a
## dressed body with its hands free runs in place at the jog's pace and
## flat out, and each joint's swing is measured on both sides, side on in
## the actor's frame: the thigh off vertical (forward positive), the knee's
## bend, the upper arm off vertical and the elbow's bend. Each range is
## checked against a runner's (`FORM`, from running studies: a jogger's
## thigh swings about 30 deg ahead and 15 to 20 behind, the knee bends
## 15 to 25 deg landing and 90 to 110 in the swing, the elbow stays about
## 70 to 110; the game's jog is a quick 6 m/s, where the thigh drives to
## about 50; a sprinter's thigh drives to 50 to 70 ahead, the knee folds
## past 110, the upper arm swings about 40 ahead and 50 behind), and the
## left side against the right (`SIDES`): the same reach each way, half a
## cycle apart. And it is a run, never a speed walk: each step has a moment
## with both feet clear of the ground (`FLIGHT`). The cycles are keyed in
## Blender (`tools/blender/clips/gait.py`).

const ArmScript := preload("res://core/visual/weapon_arm.gd")

## What each joint must reach, in degrees: [least of its most, most of its
## most] for its forward (or folded) end, and the same for its back (or
## open) end.
## A walk's and a slow run's: the leg lands nearly straight, the thigh swings
## less and the arms hang (walking) or only rock (at a slow run).
const FORM := {
	"walk": {
		"thigh": {"ahead": [18.0, 35.0], "behind": [-25.0, -5.0]},
		"knee": {"most": [50.0, 75.0], "least": [2.0, 20.0]},
		"arm": {"ahead": [5.0, 28.0], "behind": [-35.0, -12.0]},
		"elbow": {"most": [25.0, 50.0], "least": [5.0, 30.0]},
	},
	"slow": {
		"thigh": {"ahead": [28.0, 45.0], "behind": [-35.0, -12.0]},
		"knee": {"most": [80.0, 105.0], "least": [10.0, 35.0]},
		"arm": {"ahead": [-5.0, 20.0], "behind": [-50.0, -22.0]},
		"elbow": {"most": [90.0, 120.0], "least": [70.0, 100.0]},
	},
	"jog": {
		"thigh": {"ahead": [30.0, 60.0], "behind": [-30.0, -8.0]},
		"knee": {"most": [100.0, 125.0], "least": [12.0, 35.0]},
		# Keyed at the 6 m/s the game runs at, the arm swings further than a
		# jogger's: the elbow comes past the ribs in front and drives well
		# back, opening a little (Caleb: with the hands held up at the chest
		# the jog still looked like the old one). Less than the sprint's.
		"arm": {"ahead": [8.0, 28.0], "behind": [-62.0, -40.0]},
		"elbow": {"most": [110.0, 135.0], "least": [68.0, 95.0]},
	},
	"sprint": {
		"thigh": {"ahead": [55.0, 80.0], "behind": [-45.0, -20.0]},
		"knee": {"most": [110.0, 145.0], "least": [12.0, 50.0]},
		# The elbow comes ahead of the body and the hand up to the shoulder,
		# then back past the hip with the elbow opening.
		"arm": {"ahead": [20.0, 45.0], "behind": [-75.0, -45.0]},
		"elbow": {"most": [115.0, 150.0], "least": [55.0, 85.0]},
	},
	# Running backward the thigh swings ahead and hardly behind, the knee is
	# bent landing and never folds as far as a run's, and the arms only rock.
	"back": {
		"thigh": {"ahead": [35.0, 52.0], "behind": [-25.0, -5.0]},
		"knee": {"most": [80.0, 108.0], "least": [18.0, 42.0]},
		"arm": {"ahead": [-10.0, 15.0], "behind": [-48.0, -22.0]},
		"elbow": {"most": [92.0, 118.0], "least": [75.0, 98.0]},
	},
	"back_slow": {
		"thigh": {"ahead": [25.0, 45.0], "behind": [-25.0, -5.0]},
		"knee": {"most": [62.0, 90.0], "least": [15.0, 38.0]},
		"arm": {"ahead": [-15.0, 10.0], "behind": [-42.0, -15.0]},
		"elbow": {"most": [82.0, 108.0], "least": [65.0, 90.0]},
	},
}
## How far apart (degrees) the left and right may be at either end of a
## swing, and how far (share of a cycle) from half a cycle apart.
const SIDES := 4.0
const PHASE := 0.06
## The least share of the cycle with both feet more than `CLEAR` metres up
## (a runner at 6 m/s is in the air about a third of the time, a sprinter
## more; a walk never is; backing up slowly the feet only skim it, which
## keeps a gun aimed over them level).
const FLIGHT := {"slow": 0.1, "jog": 0.15, "sprint": 0.25, "back": 0.3}
## The least and most the trunk leans over the toes (degrees) going backward,
## so the body never topples after its feet.
const BACK_LEAN := {"back": [6.0, 22.0], "back_slow": [3.0, 18.0]}
const CLEAR := 0.02
## Running backward the feet pass low, 1 to 3 cm over where they stand, so
## there less counts as clear. At `CLEAR` the share was 6 to 18% by chance:
## the step is a whole number of frames, so a run of this group sees the same
## 16 points of it over and over, and which ones depends on what ran before.
## At this it is 37 to 45% wherever they fall, and a walk's still none.
const CLEAR_BACK := 0.01
## How fast each gait goes (m/s); the jog and the sprint are the player's own.
const PACES := {"walk": 1.5, "slow": 3.3, "back_slow": -3.3, "back": -6.0}


static func run(t: Node) -> void:
	print("The run moves like a runner's, both sides alike")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(20)
	var p := raid.player
	var skin: Node = p.get_node_or_null("Skin")
	if skin == null or skin._skeleton == null:
		t.check(false, "the player wears a skinned model")
		Look.enabled = false
		raid.queue_free()
		return
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	p.set_physics_process(false)
	await t.frames(30)
	for gait: String in ["walk", "slow", "jog", "sprint", "back", "back_slow"]:
		var got := await measure(t, p, skin, float(PACES.get(gait, p.sprint_speed if gait == "sprint" else p.walk_speed)))
		var form: Dictionary = FORM[gait]
		for joint: String in form:
			var ends: Dictionary = form[joint]
			for side: String in ["L", "R"]:
				var series: Array = got[joint + "." + side]
				var hi: float = series.max()
				var lo: float = series.min()
				var top_name: String = ends.keys()[0]
				var low_name: String = ends.keys()[1]
				var top: Array = ends[top_name]
				var low: Array = ends[low_name]
				print("  %s %s.%s: %.0f to %.0f deg" % [gait, joint, side, lo, hi])
				t.check(hi >= top[0] and hi <= top[1], "%s: the %s %s %s reaches %.0f deg (%.0f to %.0f)" % [gait,
						side, joint, top_name, hi, top[0], top[1]])
				t.check(lo >= low[0] and lo <= low[1], "%s: the %s %s %s reaches %.0f deg (%.0f to %.0f)" % [gait,
						side, joint, low_name, lo, low[0], low[1]])
			var left: Array = got[joint + ".L"]
			var right: Array = got[joint + ".R"]
			var top_off: float = absf(float(left.max()) - float(right.max()))
			var low_off: float = absf(float(left.min()) - float(right.min()))
			t.check(top_off <= SIDES and low_off <= SIDES, "%s: the %s swings alike on both sides (%.1f and %.1f deg apart, at most %.0f)"
					% [gait, joint, top_off, low_off, SIDES])
			var phase := _phase(left, right)
			if joint == "thigh":
				var clear_y: float = got["low"].min() + (CLEAR_BACK if gait == "back" else CLEAR)
				var up := 0
				for y: float in got["low"]:
					if y > clear_y:
						up += 1
				var share := float(up) / maxf(got["low"].size(), 1)
				print("  %s: both feet up %.0f%% of the time" % [gait, share * 100.0])
				if gait == "walk":
					t.check(share <= 0.001, "walk: one foot is always on the ground (both up %.0f%% of the time)" % (share * 100.0))
				elif FLIGHT.has(gait):
					t.check(share >= FLIGHT[gait], "%s: both feet are off the ground %.0f%% of the time (at least %.0f%%), a run, not a walk"
							% [gait, share * 100.0, FLIGHT[gait] * 100.0])
			t.check(absf(phase - 0.5) <= PHASE, "%s: the %s's two sides swing half a cycle apart (%.2f)" % [gait, joint, phase])
		if BACK_LEAN.has(gait):
			var least: float = got["lean"].min()
			var most: float = got["lean"].max()
			t.check(least >= BACK_LEAN[gait][0] and most <= BACK_LEAN[gait][1], "%s: the trunk leans over the toes (%.0f to %.0f deg)"
					% [gait, least, most])
	Look.enabled = false
	raid.queue_free()


## The share of a cycle by which `b` follows `a`, from the shift that best
## lines them up (the cycle's length from `a`'s own repeat).
static func _phase(a: Array, b: Array) -> float:
	var n := a.size()
	var best_shift := 0
	var best := INF
	var period := 0
	# The cycle: the first shift past the first few frames where `a` all but
	# matches itself (the best match of all may be two cycles on, when a
	# cycle is not a whole number of frames).
	var costs := {}
	for shift in range(6, n / 2):
		var cost := 0.0
		for i in n - shift:
			cost += absf(float(a[i]) - float(a[i + shift]))
		cost /= n - shift
		costs[shift] = cost
		best = minf(best, cost)
	for shift in range(6, n / 2):
		var before: float = costs.get(shift - 1, INF)
		var after: float = costs.get(shift + 1, INF)
		if costs[shift] <= best * 3.0 + 2.0 and costs[shift] <= before and costs[shift] <= after:
			period = shift
			break
	best = INF
	for shift in period:
		var cost := 0.0
		for i in n - shift:
			cost += absf(float(a[i]) - float(b[i + shift]))
		cost /= n - shift
		if cost < best:
			best = cost
			best_shift = shift
	return float(best_shift) / maxf(period, 1)


## Runs `p` in place at `speed` (backward below 0) and reads each joint's angle a frame:
## {"thigh.L": [...], "knee.L": [...], "arm.L": [...], "elbow.L": [...], ... }.
static func measure(t: Node, p: Actor, skin: Node, speed: float) -> Dictionary:
	var skeleton: Skeleton3D = skin._skeleton
	var bones := {}
	for side: String in ["L", "R"]:
		for bone: String in ["UpperLeg", "LowerLeg", "Foot", "UpperArm", "LowerArm", "Wrist"]:
			bones[bone + "." + side] = skeleton.find_bone(bone + "." + side)
	bones["Neck"] = skeleton.find_bone("Neck")
	var got := {"low": [], "lean": []}
	var feet := [bones["Foot.L"], bones["Foot.R"]]
	for foot in feet.duplicate():
		feet.append_array(skeleton.get_bone_children(foot))
	for side: String in ["L", "R"]:
		for joint: String in ["thigh", "knee", "arm", "elbow"]:
			got[joint + "." + side] = []
	p.velocity = -p.global_basis.z * speed
	await t.frames(60)
	var probe: SkeletonModifier3D = ArmScript.Hook.new()
	probe.name = "RunFormProbe"
	probe.run = func() -> void:
		var to_actor := p.global_transform.affine_inverse() * skeleton.global_transform
		var low := INF
		for foot: int in feet:
			low = minf(low, (to_actor * skeleton.get_bone_global_pose(foot)).origin.y)
		got["low"].append(low)
		var at := func(name: String) -> Vector3:
			return (to_actor * skeleton.get_bone_global_pose(bones[name])).origin
		var trunk: Vector3 = at.call("Neck") - (at.call("UpperLeg.L") + at.call("UpperLeg.R")) * 0.5
		var lean := rad_to_deg(atan2(-trunk.z, trunk.y))
		got["lean"].append(lean)
		for side: String in ["L", "R"]:
			var hip: Vector3 = at.call("UpperLeg." + side)
			var knee: Vector3 = at.call("LowerLeg." + side)
			var ankle: Vector3 = at.call("Foot." + side)
			var shoulder: Vector3 = at.call("UpperArm." + side)
			var elbow: Vector3 = at.call("LowerArm." + side)
			var wrist: Vector3 = at.call("Wrist." + side)
			got["thigh." + side].append(_ahead(knee - hip))
			got["knee." + side].append(rad_to_deg((knee - hip).angle_to(ankle - knee)))
			got["arm." + side].append(_ahead(elbow - shoulder) + lean)
			got["elbow." + side].append(rad_to_deg((elbow - shoulder).angle_to(wrist - elbow)))
	skeleton.add_child(probe)
	await t.frames(130)
	probe.queue_free()
	p.velocity = Vector3.ZERO
	await t.frames(30)
	return got


## A limb's swing off hanging straight down, side on (forward positive).
static func _ahead(limb: Vector3) -> float:
	return rad_to_deg(atan2(-limb.z, -limb.y))
