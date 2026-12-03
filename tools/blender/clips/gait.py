"""The run cycles (the jog and the sprint), keyed for `keyer.py`.

The library's jog kept a foot on the ground only about 27% of its cycle and
locked the knees straight at push-off (measured by `tests/run_feel_tests.gd`
on the Test Range); real running keeps a foot down most of the time at a
jog (70 to 80%) and about half to 60% of it flat out, with the knees bent
through the whole stride (landing and pushing off at 15 to 45 deg). These
are keyed from that: each foot lands ahead of the hips and slides back
under them at an even pace (the game reads the run's speed off that
planted foot, `Locomotion`), peels off heel first behind, and swings
through high and folded; the hips are lowest at mid-stance and highest in
the short flight, the trunk turns a little against the legs, and the arms
swing loosely, bent near 90 deg, each against the opposite leg.

Frames at 30 a second, the actor frame (x right, y up, z back). A cycle
starts with the left foot landing; the right foot runs half a cycle
behind. The first and last frames are the same pose, so it loops.
"""
import math

WEAPON = ""


def _phase_foot(t: float, duty: float, front: float, back: float, lift: float, heel: float,
		toe_up: float) -> tuple:
	"""A foot at cycle share `t` (0 = landing): (position, (yaw, heel)).

	On the ground from 0 to `duty`, sliding from `front` ahead to `back`
	behind at an even pace; then it peels off (heel first) and swings
	through, lifted up to `lift`, back to `front` for the next landing."""
	t %= 1.0
	if t < duty:
		s = t / duty
		z = -front + (front + back) * s
		# The heel rises off the floor over the last third of the stance.
		h = heel * max(0.0, (s - 0.66) / 0.34) ** 1.5
		return (0.0, 0.0, z), (0.0, h)
	s = (t - duty) / (1.0 - duty)
	# Swung forward on an eased path, folded high under the hips mid-swing.
	z = back - (front + back) * (0.5 - 0.5 * math.cos(math.pi * s))
	# Off the ground quickly behind, set down gently in front.
	y = lift * math.sin(math.pi * s ** 0.75) ** 1.1
	# The heel stays up as the foot leaves, then the toes come up to land.
	h = heel * (1.0 - s) ** 2 - toe_up * max(0.0, (s - 0.8) / 0.2)
	return (0.0, y, z), (0.0, h)


def _cycle(name: str, frames: int, duty: float, front: float, back: float, lift: float, heel: float,
		toe_up: float, drop: float, bounce: float, lean: float, twist: float, swing: float, width: float) -> dict:
	keys = {"foot_L": [], "foot_R": [], "foot_L_turn": [], "foot_R_turn": [], "hips": [], "turn": [],
			"hand": [], "off": [], "elbow": [], "off_elbow": []}
	for f in range(frames + 1):
		t = f / frames
		for side, offset, x in (("L", 0.0, -width), ("R", 0.5, width)):
			pos, turn = _phase_foot(t + offset, duty, front, back, lift, heel, toe_up)
			keys["foot_" + side].append((f, (pos[0] + x, pos[1], pos[2]), "linear"))
			keys["foot_" + side + "_turn"].append((f, (0.0, turn[1], 0.0), "linear"))
		# Two strides a cycle: lowest at each mid-stance (duty / 2 after a
		# landing), highest half a stride later, in the flight.
		low = 2.0 * math.pi * 2.0 * (t - duty * 0.5)
		y = -drop - bounce * 0.5 * (1.0 + math.cos(low))
		# Over the planted foot: the hips shift a touch toward it.
		left_down = 0.5 * (1.0 + math.cos(2.0 * math.pi * (t - duty * 0.5)))
		x = -0.012 * (left_down * 2.0 - 1.0)
		keys["hips"].append((f, (x, y, -0.02), "linear"))
		# The trunk leans into the run and turns with the swinging arm: the
		# right shoulder forward (yaw left) as the left leg lands.
		yaw = twist * math.cos(2.0 * math.pi * t)
		keys["turn"].append((f, (yaw, -lean, 0.0), "linear"))
		# The arms: the right hand forward while the left leg is ahead.
		a = math.cos(2.0 * math.pi * t)
		for key, side_x, sign in (("hand", 0.2, 1.0), ("off", -0.2, -1.0)):
			s = a * sign
			# On an arc about the shoulder, the elbow held near 90 deg: up to
			# the chest and in toward the middle in front, down past the hip
			# pocket behind (clear of it, not brushing the hip).
			hand = (side_x * (1.0 - 0.25 * s), 1.2 + 0.6 * swing * s + 0.25 * swing * s * s,
					-0.1 - swing * s)
			# A loose fist, thumb up and the knuckles forward, tipping in as
			# it comes forward.
			thumb = (-0.25 * sign * max(s, 0.0), 1.0, 0.1)
			knuckles = (0.15 * sign * max(s, 0.0) * -1.0, 0.0, -1.0)
			keys[key].append((f, hand, thumb, knuckles, "linear"))
			keys["elbow" if key == "hand" else "off_elbow"].append(
					(f, (side_x * 2.5, 1.0, 0.45 + 0.1 * s), "linear"))
	return {
		"name": name,
		"frames": frames,
		"marks": {},
		"loose_fist": 0.6,
		"fist_tight": 1.0,
		"knees_follow": True,
		"knee_out": 0.6,
		"tuck": 0.08,
		# The hands' arc eased in short of the arm's length, so the elbow
		# keeps its bend and the arm never stops dead out straight.
		"arm_reach": 0.85,
		"soft_reach": 0.6,
		# And the hand's bend off the forearm eased in from 20 degrees, so
		# the pumping fist turns with the arm smoothly, never stopped dead
		# at the wrist's limit and then snapped round.
		"soft_wrist": 20.0,
		"keys": keys,
	}


# The game runs fast (`Actor.walk_speed` 6 m/s, `sprint_speed` 9.5), so
# `Locomotion` plays a run faster than keyed and lengthens the stride up
# to 1.7 times to cover the ground. Each cycle is keyed longer and shorter
# than it shows: the jog plays in about 0.6 s (about 195 steps a minute,
# a quick runner's cadence at that speed) and the sprint in about 0.42 s
# (a sprinter's), each planted foot stretched to cover 1.3 to 1.6 m.
# Measured in the game (`tests/run_feel_tests.gd`), a foot is down about
# 70% of the jog and 55% of the sprint.

# The jog: a foot down about 70% of the time at the game's 6 m/s (a
# slower jog keeps one down longer), landing a little ahead of the hips
# with the knee bent, a low quick swing.
RUN = _cycle("Verge_Run", 31, duty=0.34, front=0.4, back=0.5, lift=0.18, heel=0.6, toe_up=0.15,
		drop=0.035, bounce=0.075, lean=0.08, twist=0.12, swing=0.2, width=0.035)
# The sprint: a foot down a bit over half the time, a longer reach and push
# behind, the heel kicked up high under the hips, more lean and arm drive.
SPRINT = _cycle("Verge_Sprint", 30, duty=0.27, front=0.4, back=0.55, lift=0.3, heel=0.9, toe_up=0.1,
		drop=0.05, bounce=0.05, lean=0.2, twist=0.16, swing=0.25, width=0.03)

CLIPS = [RUN, SPRINT]
