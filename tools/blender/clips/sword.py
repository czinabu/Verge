"""The sword's clips (a straight one-handed blade), keyed for `keyer.py`.

Frames at 30 a second. Positions are the grip (the middle of the closed
fist) in the actor frame: x right, y up, z back, metres from the ground.
A hand key is (frame, position, blade direction, edge direction, ease into
it); the edge is the side that leads the cut. "turn" keys are (yaw, pitch,
roll) of the whole trunk in radians (yaw left positive, pitch back
positive), shared out from the hips up with the hips leading. "hips" keys
shift the hips (metres).

Every clip follows the melee rules the game holds its swings to
(`docs/systems/melee.md`): the weapon arm never locks straight (the grip
stays inside 0.9 of the arm's reach), the empty hand is a loose fist bent
up in front of the chest, a backhand windup passes low across the chest
(never in front of the eyes), and the cut is in view for its last 0.13 s
before the hit. "cut" names the frames the blade sweeps one plane, edge
first, so it never rolls about its length mid-swing. Marks: windup start, the swing's lead (when the cut starts
toward the hit), the hit, the end of the follow-through, back at ready.
"""

READY = (0.26, 1.15, -0.18)
READY_BLADE = (-0.15, 0.8, -0.6)
READY_EDGE = (-0.2, 0.0, -1.0)
OFF_GUARD = (-0.16, 1.3, -0.26)
OFF_UP = (0.25, 1.0, -0.1)
OFF_KNUCKLES = (0.0, 0.2, -1.0)

# The fighting stance every clip stands in: the left foot a short step
# ahead, the right one back and out, the knees soft (the hips a little
# down), so a weight shift moves the hips over the feet rather than folding
# the knees.
FOOT_L = (-0.03, 0.0, -0.13)
FOOT_R = (0.06, 0.0, 0.15)
HIPS_SET = (0.0, -0.025, 0.0)


def stance(keys: dict, frames: int) -> dict:
	"""`keys` with the stance's feet added where it keys none."""
	keys.setdefault("foot_L", [(0, FOOT_L, "inout"), (frames, FOOT_L, "inout")])
	keys.setdefault("foot_R", [(0, FOOT_R, "inout"), (frames, FOOT_R, "inout")])
	return keys

LIGHT_RIGHT = {
	"name": "Verge_Sword_Light_R",
	"frames": 26,
	"marks": {"windup_start": 0, "lead": 8, "hit": 12, "follow_end": 17, "ready": 26},
	# The blade sweeps through the cut from the end of the windup to the
	# end of the follow-through, its edge leading the tip's path.
	"cut": (8, 17),
	"keys": {
		# Cocked high over the right shoulder, the arm thrown out long
		# through the hit, the cut carried on wide past the left hip, out
		# beside the body (Caleb: wide, full-body swings).
		"hand": [
			(0, READY, READY_BLADE, READY_EDGE, "inout"),
			(5, (0.4, 1.62, -0.05), (0.25, 0.85, 0.45), (-0.3, 0.3, -0.9), "out"),
			(8, (0.46, 1.72, 0.02), (0.3, 0.6, 0.75), (-0.5, -0.3, -0.8), "out2"),
			(10, (0.42, 1.6, -0.28), (0.2, 0.6, -0.78), (-0.9, -0.3, -0.1), "in"),
			(12, (0.1, 1.38, -0.43), (-0.6, 0.15, -0.78), (-0.6, -0.6, 0.4), "in"),
			(14, (-0.14, 1.15, -0.41), (-0.8, -0.35, -0.45), (-0.2, -0.9, 0.3), "out"),
			(17, (-0.28, 1.02, -0.38), (-0.7, -0.65, -0.1), (-0.2, -0.9, 0.3), "out2"),
			(26, READY, READY_BLADE, READY_EDGE, "inout"),
		],
		# The empty hand reaches toward the target on the windup and pulls
		# back to the hip as the body turns through.
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(8, (-0.22, 1.3, -0.32), OFF_UP, OFF_KNUCKLES, "inout"),
			(14, (-0.28, 1.12, -0.25), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(26, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (8, (0.9, 1.8, 0.3), "inout"), (12, (0.6, 1.0, 0.2), "in"),
				(17, (0.4, 0.6, 0.3), "out"), (26, (0.6, 0.9, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (8, (-0.55, 0.05, 0.05), "out2"), (12, (0.2, -0.1, -0.04), "in"),
				(15, (0.55, -0.16, -0.06), "out"), (18, (0.6, -0.16, -0.05), "out"), (26, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (8, (0.04, -0.025, 0.05), "out2"), (13, (-0.03, -0.04, -0.09), "in"),
				(18, (-0.04, -0.045, -0.09), "out"), (26, HIPS_SET, "inout")],
	},
}

# The backhand: the mirror of the forehand, its windup low across the chest
# (never past the chin), the cut rising from the left shoulder's front and
# falling through the line to the right hip.
LIGHT_LEFT = {
	"name": "Verge_Sword_Light_L",
	"frames": 26,
	"marks": {"windup_start": 0, "lead": 8, "hit": 12, "follow_end": 17, "ready": 26},
	"cut": (8, 17),
	"keys": {
		# Cocked over the left shoulder's front, the forearm across the
		# chest (clear of it), thrown out long through the hit and carried
		# wide past the right hip.
		"hand": [
			(0, READY, READY_BLADE, READY_EDGE, "inout"),
			(4, (0.1, 1.36, -0.4), (-0.2, 0.9, -0.3), (0.9, 0.0, 0.3), "inout"),
			(8, (-0.16, 1.5, -0.2), (-0.5, 0.6, 0.6), (0.7, 0.3, 0.6), "out2"),
			(10, (-0.06, 1.5, -0.42), (-0.35, 0.55, -0.75), (0.9, 0.2, -0.3), "in"),
			(12, (0.2, 1.36, -0.48), (0.6, 0.15, -0.78), (0.6, -0.6, 0.4), "in"),
			(14, (0.46, 1.16, -0.38), (0.8, -0.35, -0.45), (0.2, -0.9, 0.3), "out"),
			(17, (0.56, 1.04, -0.22), (0.7, -0.65, 0.0), (0.2, -0.9, 0.3), "out2"),
			(26, READY, READY_BLADE, READY_EDGE, "inout"),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(8, (-0.3, 1.2, 0.0), OFF_UP, OFF_KNUCKLES, "inout"),
			(14, (-0.34, 1.26, -0.24), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(26, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (8, (0.3, 0.9, -0.3), "inout"), (12, (0.6, 0.9, 0.1), "in"),
				(17, (0.9, 0.8, 0.2), "out"), (26, (0.6, 0.9, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (8, (0.3, 0.05, -0.05), "out2"), (12, (-0.15, -0.08, 0.04), "in"),
				(15, (-0.45, -0.12, 0.05), "out"), (18, (-0.5, -0.12, 0.05), "out"), (26, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (8, (-0.03, -0.025, 0.04), "out2"), (13, (0.03, -0.04, -0.08), "in"),
				(18, (0.04, -0.045, -0.08), "out"), (26, HIPS_SET, "inout")],
	},
}

# Straight down from over the weapon shoulder, kept to the weapon side of
# the face, the body folding over the cut.
OVERHEAD = {
	"name": "Verge_Sword_Overhead",
	"frames": 28,
	"marks": {"windup_start": 0, "lead": 9, "hit": 13, "follow_end": 18, "ready": 28},
	"cut": (9, 18),
	"keys": {
		"hand": [
			(0, READY, READY_BLADE, READY_EDGE, "inout"),
			(9, (0.22, 1.95, 0.08), (0.05, 0.5, 0.86), (0.0, 0.86, -0.5), "out2"),
			(11, (0.2, 1.74, -0.33), (0.02, 0.85, -0.5), (0.0, 0.5, 0.86), "in"),
			(13, (0.14, 1.4, -0.48), (0.0, 0.3, -0.95), (0.0, -0.95, -0.3), "in"),
			(15, (0.15, 1.12, -0.47), (0.0, -0.3, -0.95), (0.0, -0.95, 0.3), "out"),
			(18, (0.16, 1.0, -0.4), (0.0, -0.6, -0.8), (0.0, -0.8, 0.6), "out2"),
			(28, READY, READY_BLADE, READY_EDGE, "inout"),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(9, (-0.2, 1.36, -0.24), OFF_UP, OFF_KNUCKLES, "inout"),
			(14, (-0.18, 1.2, -0.16), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(28, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (9, (0.8, 1.6, 0.2), "inout"), (13, (0.9, 1.0, 0.0), "in"),
				(18, (0.9, 0.9, 0.0), "out"), (28, (0.6, 0.9, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (9, (-0.15, 0.22, 0.0), "out2"), (13, (0.05, -0.2, 0.0), "in"),
				(18, (0.08, -0.4, 0.0), "out"), (28, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (9, (0.0, -0.015, 0.05), "out2"), (14, (0.0, -0.045, -0.1), "in"),
				(19, (0.0, -0.05, -0.1), "out"), (28, HIPS_SET, "inout")],
	},
}

# The heavy: drawn back to the hip and driven straight out along the aim,
# the whole body behind it, the back foot pushing and the front knee
# taking the weight.
HEAVY = {
	"name": "Verge_Sword_Heavy",
	"frames": 38,
	"marks": {"windup_start": 0, "lead": 14, "hit": 18, "follow_end": 25, "ready": 38},
	"keys": {
		"hand": [
			(0, READY, READY_BLADE, READY_EDGE, "inout"),
			(14, (0.36, 1.44, 0.02), (-0.1, -0.08, -0.99), (1.0, 0.0, 0.0), "out2"),
			(18, (0.24, 1.32, -0.7), (-0.04, 0.04, -1.0), (1.0, 0.0, 0.0), "in2"),
			(25, (0.23, 1.3, -0.68), (-0.02, 0.0, -1.0), (1.0, 0.0, 0.0), "out"),
			(31, (0.34, 1.24, -0.42), (-0.1, 0.4, -0.9), (1.0, 0.0, 0.0), "inout"),
			(38, READY, READY_BLADE, READY_EDGE, "inout"),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(14, (-0.14, 1.34, -0.3), OFF_UP, OFF_KNUCKLES, "inout"),
			(18, (-0.3, 1.2, -0.42), (0.1, 1.0, 0.1), OFF_KNUCKLES, "in"),
			(38, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (14, (0.95, 1.35, 0.3), "inout"), (18, (1.0, 1.2, -0.1), "in"), (25, (1.0, 1.2, -0.1), "inout"), (31, (0.9, 1.0, 0.1), "inout"),
				(38, (0.6, 0.9, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (14, (-0.35, 0.05, 0.0), "out2"), (18, (0.05, -0.2, 0.0), "in2"),
				(25, (0.05, -0.22, 0.0), "out"), (38, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (14, (0.02, -0.04, 0.07), "out2"), (18, (0.0, -0.06, -0.24), "in2"),
				(25, (0.0, -0.06, -0.24), "out"), (38, HIPS_SET, "inout")],
		# The front foot steps in on the drive and back on the recovery.
		"foot_L": [(0, FOOT_L, "inout"), (14, (-0.03, 0.0, -0.1), "inout"), (16, (-0.03, 0.07, -0.3), "out"),
				(18, (-0.03, 0.0, -0.48), "in"), (26, (-0.03, 0.0, -0.48), "inout"), (31, (-0.03, 0.06, -0.3), "out"),
				(36, FOOT_L, "in"), (38, FOOT_L, "inout")],
		"foot_R": [(0, FOOT_R, "inout"), (18, (0.06, 0.0, 0.08), "in2"), (26, (0.06, 0.0, 0.08), "inout"),
				(38, FOOT_R, "inout")],
	},
}


def _guard(name: str, hand: tuple, blade: tuple, edge: tuple, turn: tuple, elbow: tuple) -> dict:
	"""A guard: raised from ready over 6 frames and held (the game holds the
	last frame while the guard is up). Marks: "up" when it covers."""
	return {
		"name": name,
		"frames": 12,
		"marks": {"up": 6},
		"keys": {
			"hand": [(0, READY, READY_BLADE, READY_EDGE, "inout"), (6, hand, blade, edge, "out2"),
					(12, hand, blade, edge, "inout")],
			"off": [(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"), (6, (-0.18, 1.28, -0.22), OFF_UP, OFF_KNUCKLES, "out2"),
					(12, (-0.18, 1.28, -0.22), OFF_UP, OFF_KNUCKLES, "inout")],
			"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (6, elbow, "out2"), (12, elbow, "inout")],
			"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
			"turn": [(0, (0.0, 0.0, 0.0), "inout"), (6, turn, "out2"), (12, turn, "inout")],
			"hips": [(0, HIPS_SET, "inout"), (6, (0.0, -0.035, 0.02), "out2"), (12, (0.0, -0.035, 0.02), "inout")],
		},
	}


# Each guard holds the blade upright across the side it covers, edge out,
# where the eyes see it; the overhead one flat over the head.
GUARD_R = _guard("Verge_Sword_Guard_R", (0.36, 1.3, -0.3), (0.2, 1.0, -0.12), (1.0, 0.0, 0.1),
		(-0.2, 0.0, 0.0), (0.75, 0.7, 0.2))
GUARD_L = _guard("Verge_Sword_Guard_L", (-0.12, 1.24, -0.3), (-0.4, 1.0, -0.1), (-1.0, 0.0, -0.1),
		(0.4, 0.0, 0.0), (0.4, 0.6, 0.0))
GUARD_UP = _guard("Verge_Sword_Guard_Up", (0.28, 1.86, -0.2), (-1.0, 0.15, -0.3), (0.0, 1.0, 0.0),
		(-0.05, 0.06, 0.0), (0.9, 1.6, 0.1))

# The parry: from the right guard, a short hard beat out and across that
# knocks the strike aside, and back.
PARRY = {
	"name": "Verge_Sword_Parry",
	"frames": 14,
	"marks": {"beat": 2, "ready": 14},
	"keys": {
		"hand": [
			(0, (0.36, 1.3, -0.3), (0.2, 1.0, -0.12), (1.0, 0.0, 0.1), "inout"),
			(2, (0.42, 1.38, -0.42), (0.75, 0.6, -0.3), (0.6, -0.75, 0.2), "out2"),
			(4, (0.43, 1.38, -0.42), (0.78, 0.56, -0.3), (0.55, -0.8, 0.2), "out"),
			(14, (0.36, 1.3, -0.3), (0.2, 1.0, -0.12), (1.0, 0.0, 0.1), "inout"),
		],
		"off": [(0, (-0.18, 1.28, -0.22), OFF_UP, OFF_KNUCKLES, "inout"),
				(2, (-0.24, 1.22, -0.14), OFF_UP, OFF_KNUCKLES, "out2"),
				(14, (-0.18, 1.28, -0.22), OFF_UP, OFF_KNUCKLES, "inout")],
		"elbow": [(0, (0.75, 0.7, 0.2), "inout"), (2, (0.9, 0.7, 0.1), "out2"), (14, (0.75, 0.7, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (-0.2, 0.0, 0.0), "inout"), (2, (-0.42, -0.04, 0.03), "out2"), (5, (-0.4, -0.04, 0.03), "out"),
				(14, (-0.2, 0.0, 0.0), "inout")],
		"hips": [(0, (0.0, -0.035, 0.02), "inout"), (2, (0.03, -0.04, -0.03), "out2"), (14, (0.0, -0.035, 0.02), "inout")],
	},
}


# -- joint-keyed clips -------------------------------------------------------
# Keyed the way an animator keys an arm: the upper arm's way from the
# shoulder, the forearm's way from the elbow, and the way the blade should
# point, all in the chest's frame (x right, y up, z back) so the arm rides
# the body's turn. The blade follows the arm; the wrist only tips it within
# a real wrist's range (`keyer._pose_arm`).

# The ready guard: the elbow down and in front of the hip, the forearm out
# ahead, the point up at the throat of whoever stands in front.
ARM_READY = ((0.15, -0.85, -0.45), (-0.12, 0.2, -0.97), (-0.1, 0.45, -0.89))


def _arm(frame: int, pose: tuple, ease: str = "inout") -> tuple:
	return (frame, pose[0], pose[1], pose[2], ease)


LIGHT_RIGHT["keys"].pop("hand")
LIGHT_RIGHT["keys"].pop("elbow")
LIGHT_RIGHT["keys"]["arm"] = [
	_arm(0, ARM_READY),
	# Out past the side on the way up: straight there, the elbow would pass
	# close by the shoulder and swing round it in a frame.
	_arm(3, ((0.75, -0.3, -0.5), (-0.1, 0.7, -0.65), (-0.2, 0.9, -0.2)), "in"),
	# Cocked over the right shoulder: the upper arm out and up, the forearm
	# up beside the head, the blade laid back over the shoulder.
	_arm(8, ((0.75, 0.45, 0.3), (0.05, 0.9, 0.3), (-0.2, 0.5, 0.85)), "out2"),
	# Thrown forward, the elbow leading and the blade coming over.
	_arm(10, ((0.6, 0.45, -0.65), (0.2, 0.55, -0.8), (-0.1, 0.9, -0.3)), "in"),
	# The hit: the arm long out ahead, a soft elbow, the blade across.
	_arm(12, ((0.25, 0.05, -0.97), (-0.25, -0.05, -0.97), (-0.6, 0.2, -0.75)), "in"),
	_arm(14, ((0.0, -0.35, -0.94), (-0.5, -0.3, -0.8), (-0.75, -0.4, -0.5)), "out"),
	# Carried through past the left hip, outside the body.
	_arm(17, ((-0.2, -0.7, -0.65), (-0.6, -0.5, -0.6), (-0.6, -0.7, 0.3)), "out2"),
	_arm(26, ARM_READY),
]
LIGHT_RIGHT["loose_fist"] = 0.75


LIGHT_LEFT["keys"]["arm"] = [
	_arm(0, ARM_READY),
	# Cocked by the left shoulder: the upper arm across the chest, the
	# forearm up beside the left ear, the blade back over that shoulder.
	_arm(8, ((-0.45, -0.5, -0.75), (-0.9, 0.15, -0.1), (-0.75, 0.45, 0.45)), "out2"),
	_arm(10, ((-0.3, -0.25, -0.92), (-0.25, 0.2, -0.95), (0.15, 0.6, -0.8)), "in"),
	# The hit: the arm long ahead, the cut running out to the right.
	_arm(12, ((0.1, 0.0, -1.0), (0.45, -0.05, -0.9), (0.6, 0.2, -0.75)), "in"),
	_arm(14, ((0.35, -0.3, -0.9), (0.75, -0.3, -0.6), (0.85, -0.2, -0.45)), "out"),
	# Carried through past the right hip.
	_arm(17, ((0.55, -0.6, -0.55), (0.8, -0.5, -0.3), (0.75, -0.45, 0.3)), "out2"),
	# Back with the elbow held out, clear of a heavy frame's side.
	_arm(22, ((0.52, -0.72, -0.46), (0.45, -0.1, -0.88), (0.45, 0.0, -0.9)), "inout"),
	_arm(26, ARM_READY),
]
OVERHEAD["keys"]["arm"] = [
	_arm(0, ARM_READY),
	# Out past the side on the way up, as the forehand's windup.
	_arm(4, ((0.85, 0.1, -0.5), (-0.25, 0.8, -0.35), (-0.1, 0.85, 0.3)), "in"),
	# The high guard: the upper arm up, the hand over the head, the blade
	# up and back.
	_arm(9, ((0.5, 0.85, 0.0), (-0.2, 0.2, 0.95), (0.05, 0.6, 0.8)), "out2"),
	# Over the top at an even pace: eased in to both of these keys the hand
	# stopped and started, and threw the wrist over in one frame.
	_arm(11, ((0.3, 0.75, -0.6), (0.05, 0.9, -0.4), (0.0, 0.85, -0.5)), "linear"),
	# Straight down the middle, the arm long at the hit.
	_arm(13, ((0.2, 0.1, -0.97), (-0.05, -0.05, -1.0), (0.0, 0.2, -0.98)), "linear"),
	_arm(15, ((0.12, -0.3, -0.95), (-0.05, -0.3, -0.95), (0.0, -0.1, -1.0)), "out"),
	_arm(18, ((0.1, -0.6, -0.8), (-0.05, -0.55, -0.83), (0.0, -0.45, -0.9)), "out2"),
	_arm(28, ARM_READY),
]
HEAVY["keys"]["arm"] = [
	_arm(0, ARM_READY),
	# Drawn back: the elbow back and out, the forearm and blade level along
	# the line of the thrust.
	_arm(14, ((0.5, -0.6, 0.6), (0.0, 0.25, -0.97), (-0.05, 0.05, -1.0)), "out2"),
	# Driven out along the line, the elbow soft.
	_arm(18, ((0.15, -0.1, -0.98), (-0.05, 0.05, -1.0), (-0.03, 0.05, -1.0)), "in2"),
	_arm(25, ((0.15, -0.1, -0.98), (-0.05, 0.05, -1.0), (-0.03, 0.05, -1.0)), "out"),
	_arm(31, ((0.2, -0.5, -0.85), (0.0, 0.2, -0.98), (-0.05, 0.35, -0.94)), "inout"),
	_arm(38, ARM_READY),
]


def _arm_guard(spec: dict, pose: tuple) -> None:
	spec["keys"].pop("hand")
	spec["keys"].pop("elbow")
	spec["keys"]["arm"] = [_arm(0, ARM_READY), _arm(6, pose, "out2"), _arm(12, pose)]


# The guards: the blade upright over the side it covers, or flat over the
# head, the hand where the forearm puts it.
_arm_guard(GUARD_R, ((0.45, -0.7, -0.55), (0.15, 0.6, -0.8), (0.15, 1.0, -0.1)))
_arm_guard(GUARD_L, ((-0.1, -0.6, -0.8), (-0.6, 0.5, -0.6), (-0.25, 1.0, -0.05)))
_arm_guard(GUARD_UP, ((0.5, 0.85, -0.2), (-0.65, 0.6, -0.45), (-1.0, 0.15, -0.2)))
_PARRY_SET = ((0.45, -0.7, -0.55), (0.15, 0.6, -0.8), (0.15, 1.0, -0.1))
_PARRY_BEAT = ((0.55, -0.5, -0.65), (0.55, 0.5, -0.65), (0.75, 0.6, -0.25))
PARRY["keys"].pop("hand")
PARRY["keys"].pop("elbow")
PARRY["keys"]["arm"] = [_arm(0, _PARRY_SET), _arm(2, _PARRY_BEAT, "out2"), _arm(4, _PARRY_BEAT, "out"),
		_arm(14, _PARRY_SET)]
for _clip in (LIGHT_LEFT, OVERHEAD, HEAVY):
	_clip["keys"].pop("hand")
	_clip["keys"].pop("elbow")


# Footwork and the collarbones. Every attack moves the legs: the weight
# rocks back onto the rear foot in the windup (the front heel light), the
# front foot steps in on the cut, the rear foot pivots on its ball and its
# heel lifts as the hips turn through, and the feet come back to the stance
# on the recovery. "shoulder" keys (forward, raise) reach the collarbone
# with the arm. Foot turns are (yaw left, heel up) in radians.
def _step(lead: int, hit: int, follow: int, ready: int, reach: tuple, pivot: float, heel: float) -> dict:
	back = (FOOT_R[0], FOOT_R[1], FOOT_R[2] - 0.05)
	return {
		"foot_L": [(0, FOOT_L, "inout"), (lead, FOOT_L, "inout"),
				(lead + (hit - lead) // 2, (FOOT_L[0] + reach[0] * 0.5, 0.06, FOOT_L[2] + reach[2] * 0.6), "out"),
				(hit, (FOOT_L[0] + reach[0], 0.0, FOOT_L[2] + reach[2]), "in"),
				(follow + 3, (FOOT_L[0] + reach[0], 0.0, FOOT_L[2] + reach[2]), "inout"),
				(ready - 3, FOOT_L, "inout"), (ready, FOOT_L, "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (lead, (0.0, -0.25, 0.0), "out2"),
				(hit, (0.0, 0.0, 0.0), "in"), (ready, (0.0, 0.0, 0.0), "inout")],
		"foot_R": [(0, FOOT_R, "inout"), (hit, FOOT_R, "inout"), (follow, back, "out"),
				(ready - 2, FOOT_R, "inout"), (ready, FOOT_R, "inout")],
		"foot_R_turn": [(0, (0.0, 0.0, 0.0), "inout"), (lead, (0.0, 0.0, 0.0), "inout"),
				(hit, (pivot, heel, 0.0), "in"), (follow, (pivot * 1.1, heel, 0.0), "out"),
				(ready - 2, (0.0, 0.0, 0.0), "inout"), (ready, (0.0, 0.0, 0.0), "inout")],
	}


LIGHT_RIGHT["keys"].update(_step(8, 12, 17, 26, (-0.04, 0.0, -0.16), 0.45, 0.35))
LIGHT_RIGHT["keys"]["hips"] = [(0, HIPS_SET, "inout"), (8, (0.04, -0.02, 0.07), "out2"), (12, (-0.03, -0.04, -0.12), "in"),
		(18, (-0.05, -0.05, -0.14), "out"), (23, (0.0, -0.03, -0.05), "inout"), (26, HIPS_SET, "inout")]
LIGHT_RIGHT["keys"]["shoulder"] = [(0, (0.0, 0.0, 0.0), "inout"), (8, (-0.2, 0.3, 0.0), "out2"), (12, (0.3, 0.05, 0.0), "in"),
		(17, (0.35, -0.1, 0.0), "out"), (26, (0.0, 0.0, 0.0), "inout")]
LIGHT_LEFT["keys"].update(_step(8, 12, 17, 26, (0.06, 0.0, -0.14), -0.4, 0.3))
LIGHT_LEFT["keys"]["hips"] = [(0, HIPS_SET, "inout"), (8, (-0.03, -0.02, 0.06), "out2"), (12, (0.03, -0.04, -0.11), "in"),
		(18, (0.05, -0.05, -0.13), "out"), (23, (0.0, -0.03, -0.05), "inout"), (26, HIPS_SET, "inout")]
LIGHT_LEFT["keys"]["shoulder"] = [(0, (0.0, 0.0, 0.0), "inout"), (8, (0.35, 0.1, 0.0), "out2"), (12, (0.15, 0.0, 0.0), "in"),
		(17, (-0.15, 0.15, 0.0), "out"), (26, (0.0, 0.0, 0.0), "inout")]
OVERHEAD["keys"].update(_step(9, 13, 18, 28, (0.0, 0.0, -0.2), 0.15, 0.45))
OVERHEAD["keys"]["hips"] = [(0, HIPS_SET, "inout"), (9, (0.0, -0.01, 0.07), "out2"), (13, (0.0, -0.05, -0.14), "in"),
		(19, (0.0, -0.06, -0.16), "out"), (24, (0.0, -0.03, -0.06), "inout"), (28, HIPS_SET, "inout")]
OVERHEAD["keys"]["shoulder"] = [(0, (0.0, 0.0, 0.0), "inout"), (9, (0.0, 0.35, 0.0), "out2"), (13, (0.15, 0.05, 0.0), "in"),
		(18, (0.1, -0.05, 0.0), "out"), (28, (0.0, 0.0, 0.0), "inout")]
HEAVY["keys"]["foot_R_turn"] = [(0, (0.0, 0.0, 0.0), "inout"), (14, (0.0, 0.0, 0.0), "inout"), (18, (0.35, 0.5, 0.0), "in2"),
		(26, (0.35, 0.45, 0.0), "inout"), (36, (0.0, 0.0, 0.0), "inout"), (38, (0.0, 0.0, 0.0), "inout")]
HEAVY["keys"]["foot_L_turn"] = [(0, (0.0, 0.0, 0.0), "inout"), (14, (0.0, -0.2, 0.0), "out2"), (18, (0.0, 0.0, 0.0), "in"),
		(38, (0.0, 0.0, 0.0), "inout")]
HEAVY["keys"]["shoulder"] = [(0, (0.0, 0.0, 0.0), "inout"), (14, (-0.3, 0.05, 0.0), "out2"), (18, (0.2, 0.05, 0.0), "in2"),
		(25, (0.2, 0.05, 0.0), "out"), (38, (0.0, 0.0, 0.0), "inout")]
PARRY["keys"]["shoulder"] = [(0, (0.0, 0.0, 0.0), "inout"), (2, (0.2, 0.1, 0.0), "out2"), (14, (0.0, 0.0, 0.0), "inout")]
PARRY["keys"]["foot_R_turn"] = [(0, (0.0, 0.0, 0.0), "inout"), (2, (-0.15, 0.2, 0.0), "out2"), (14, (0.0, 0.0, 0.0), "inout")]


# The two ways a string ends (`MeleeWeapon.ending`).
# The opener, after one cut: a hard backhand beat, up from the left hip where
# that cut ended and out to the right, the whole trunk unwinding behind it.
OPENER = {
	"name": "Verge_Sword_Opener",
	"frames": 32,
	"marks": {"windup_start": 0, "lead": 10, "hit": 14, "follow_end": 20, "ready": 32},
	"cut": (10, 20),
	"keys": {
		"arm": [
			_arm(0, ARM_READY),
			_arm(5, ((-0.1, -0.7, -0.7), (-0.75, -0.1, -0.65), (-0.7, 0.2, -0.65))),
			# Coiled at the left hip, the blade trailing low behind it.
			_arm(10, ((-0.35, -0.75, -0.55), (-0.85, -0.35, -0.35), (-0.8, -0.5, 0.2)), "out2"),
			_arm(12, ((-0.2, -0.5, -0.85), (-0.45, -0.1, -0.9), (-0.35, -0.1, -0.93)), "in"),
			# The hit: the arm long ahead, the blade across and rising.
			_arm(14, ((0.1, -0.1, -1.0), (0.3, 0.1, -0.95), (0.45, 0.35, -0.82)), "in"),
			_arm(16, ((0.35, 0.05, -0.93), (0.65, 0.3, -0.7), (0.75, 0.5, -0.43)), "out"),
			# Flung out high past the right shoulder.
			# (The point never behind the hand: from there the forearm had to
			# turn half round in one frame to bring it back to ready.)
			_arm(20, ((0.6, 0.1, -0.75), (0.75, 0.5, -0.4), (0.6, 0.75, -0.2)), "out2"),
			_arm(26, ((0.5, -0.55, -0.65), (0.35, 0.3, -0.88), (0.3, 0.55, -0.78))),
			_arm(32, ARM_READY),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(10, (-0.3, 1.16, 0.0), OFF_UP, OFF_KNUCKLES, "inout"),
			(16, (-0.34, 1.24, -0.22), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(32, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (10, (0.5, -0.12, -0.04), "out2"), (14, (-0.15, -0.06, 0.03), "in"),
				(17, (-0.55, 0.02, 0.05), "out"), (21, (-0.6, 0.03, 0.05), "out"), (32, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (10, (-0.04, -0.06, 0.05), "out2"), (14, (0.03, -0.045, -0.13), "in"),
				(21, (0.05, -0.03, -0.14), "out"), (28, (0.0, -0.03, -0.05), "inout"), (32, HIPS_SET, "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (10, (0.35, 0.0, 0.0), "out2"), (14, (0.15, 0.05, 0.0), "in"),
				(20, (-0.15, 0.2, 0.0), "out"), (32, (0.0, 0.0, 0.0), "inout")],
	},
}
OPENER["keys"].update(_step(10, 14, 20, 32, (0.05, 0.0, -0.18), -0.4, 0.3))

# The finish, after two cuts: the forehand made big, the blade laid right
# back over the shoulder, a long step and the whole body thrown behind it.
FINISH = {
	"name": "Verge_Sword_Finish",
	"frames": 42,
	"marks": {"windup_start": 0, "lead": 15, "hit": 20, "follow_end": 28, "ready": 42},
	"cut": (15, 28),
	"keys": {
		"arm": [
			_arm(0, ARM_READY),
			_arm(6, ((0.75, -0.3, -0.5), (-0.1, 0.7, -0.65), (-0.2, 0.9, -0.2)), "in"),
			_arm(15, ((0.75, 0.55, 0.35), (0.0, 0.8, 0.5), (-0.15, 0.3, 0.95)), "out2"),
			_arm(18, ((0.6, 0.5, -0.6), (0.2, 0.6, -0.75), (-0.05, 0.9, -0.35)), "in"),
			_arm(20, ((0.25, 0.08, -0.97), (-0.2, -0.05, -0.97), (-0.5, 0.2, -0.82)), "in"),
			_arm(23, ((0.0, -0.4, -0.92), (-0.5, -0.4, -0.75), (-0.72, -0.5, -0.45)), "out"),
			_arm(28, ((-0.2, -0.75, -0.6), (-0.6, -0.6, -0.5), (-0.55, -0.75, 0.35)), "out2"),
			_arm(42, ARM_READY),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(15, (-0.22, 1.34, -0.34), OFF_UP, OFF_KNUCKLES, "inout"),
			(23, (-0.3, 1.1, -0.16), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(42, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (15, (-0.7, 0.12, 0.06), "out2"), (20, (0.15, -0.16, -0.04), "in"),
				(25, (0.7, -0.3, -0.07), "out"), (29, (0.72, -0.3, -0.06), "out"), (42, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (15, (0.05, -0.02, 0.1), "out2"), (20, (-0.02, -0.07, -0.2), "in"),
				(29, (-0.04, -0.09, -0.24), "out"), (36, (0.0, -0.04, -0.09), "inout"), (42, HIPS_SET, "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (15, (-0.25, 0.3, 0.0), "out2"), (20, (0.3, 0.05, 0.0), "in"),
				(28, (0.35, -0.1, 0.0), "out"), (42, (0.0, 0.0, 0.0), "inout")],
	},
}
FINISH["keys"].update(_step(15, 20, 28, 42, (-0.04, 0.0, -0.32), 0.5, 0.45))


CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, GUARD_R, GUARD_L, GUARD_UP, PARRY]
for _clip in CLIPS:
	stance(_clip["keys"], _clip["frames"])
