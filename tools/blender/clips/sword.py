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

LIGHT_RIGHT = {
	"name": "Verge_Sword_Light_R",
	"frames": 26,
	"marks": {"windup_start": 0, "lead": 8, "hit": 12, "follow_end": 17, "ready": 26},
	# The blade sweeps through one plane from the end of the windup to the
	# end of the follow-through, its edge leading.
	"cut": (8, 17),
	"keys": {
		"hand": [
			(0, READY, READY_BLADE, READY_EDGE, "inout"),
			(8, (0.44, 1.66, 0.0), (0.3, 0.6, 0.75), (-0.5, -0.3, -0.8), "out2"),
			(10, (0.3, 1.48, -0.3), (0.15, 0.55, -0.8), (-0.9, -0.3, -0.1), "in"),
			(12, (0.05, 1.3, -0.36), (-0.6, 0.15, -0.78), (-0.6, -0.6, 0.4), "in"),
			(14, (-0.1, 1.15, -0.32), (-0.8, -0.35, -0.3), (-0.2, -0.9, 0.3), "out"),
			(17, (-0.08, 1.08, -0.2), (-0.75, -0.5, 0.35), (-0.2, -0.9, 0.0), "out2"),
			(26, READY, READY_BLADE, READY_EDGE, "inout"),
		],
		"off": [
			(0, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
			(8, (-0.2, 1.32, -0.3), OFF_UP, OFF_KNUCKLES, "inout"),
			(13, (-0.2, 1.22, -0.1), (0.1, 1.0, 0.1), OFF_KNUCKLES, "inout"),
			(26, OFF_GUARD, OFF_UP, OFF_KNUCKLES, "inout"),
		],
		"elbow": [(0, (0.6, 0.9, 0.2), "inout"), (8, (0.9, 1.8, 0.3), "inout"), (12, (0.6, 0.9, 0.1), "in"),
				(17, (0.5, 0.6, 0.2), "out"), (26, (0.6, 0.9, 0.2), "inout")],
		"off_elbow": [(0, (-0.6, 0.8, 0.1), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (8, (-0.7, 0.05, 0.05), "out2"), (12, (0.25, -0.1, -0.04), "in"),
				(17, (0.6, -0.16, -0.06), "out"), (26, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, (0.0, 0.0, 0.0), "inout"), (8, (0.03, -0.02, 0.04), "out2"), (13, (-0.03, -0.07, -0.07), "in"),
				(18, (-0.02, -0.06, -0.05), "out"),
				(26, (0.0, 0.0, 0.0), "inout")],
	},
}

CLIPS = [LIGHT_RIGHT]
