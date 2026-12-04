"""The bare hands' clips from motion capture (`retarget.py`): a boxer's
jab, cross, lead hook and rear hook (the heavy) out of the CMU database's
boxing takes (subject 14, fetched by `retarget.fetch`), retargeted onto the game's
body, put in place, the fists shut, and eased in from and out to one shared
guard so every blow starts and ends in the same stance and the game chains
them. Same clip names and marks as the hand-keyed set (`clips/fists.py`),
so `MeleeClips` plays either.

Each clip: the take, its window (`from`, `to`, take frames at 120 a
second), the frame the blow lands (`hit`), the fist that lands it
(`aim`) and where its wrist is bent to land (`reach_to`). Each blow is
retimed for snap (`retarget._snap`, Caleb's combat-feel spec): thrown
from the guard in 4 frames, the hit held 3, then the follow-through and
back; a combo cancels the rest (`MeleeWeapon.light_cancel`) and blends
pose to pose. The lights step 20 cm (`step`, the game's
`MeleeWeapon.strike_step` carrying the body; the rear foot is drawn up
after the hit).
"""

MOCAP = True
WEAPON = ""
TAKE = "%s"

# The guard every clip eases in from and out to: subject 14 squared up
# between punches, fists by the cheekbones.
HOME = (TAKE % "14_03", 150, ["LeftHand", "RightHand"])
# The guard raised to the chin and cheekbones (Caleb: in both views, the
# fists in the lower third of the first-person view), the lead (left)
# fist a little out, the collarbones up a touch.
GUARD_AT = {"L": (-0.08, 1.56, -0.34), "R": (0.13, 1.56, -0.2)}
COLLAR_LIFT = 0.12
# Where each blow's wrist lands (actor frame: x right, y up, z back): the
# foe the game steps you in to (`MeleeWeapon.light_close`, about 0.95 m)
# is struck on the chin, straight down the middle.
STRAIGHT_AT = (0.0, 1.5, -0.74)


def _blow(name: str, take: str, hit: int, aim: str, before: int = 40, after: int = 52, **more) -> dict:
	spec = {"name": name, "take": TAKE % take, "from": hit - before, "to": hit + after, "hit": hit, "aim": aim,
			"home": HOME, "guard_at": GUARD_AT, "collar_lift": COLLAR_LIFT,
			"ease_in": 2, "ease_out": 6, "snap": {}, "step": 0.2, "guard_hold": 0.85}
	spec.update(more)
	return spec


JAB = _blow("Verge_Fists_Jab", "14_02", 269, "LeftHand", reach_to=(-0.04, 1.52, -0.72))
CROSS = _blow("Verge_Fists_Cross", "14_01", 3531, "RightHand", reach_to=STRAIGHT_AT)
HOOK = _blow("Verge_Fists_Hook", "14_01", 2915, "LeftHand", reach_to=(0.02, 1.54, -0.6))
HAYMAKER = _blow("Verge_Fists_Haymaker", "14_03", 3039, "RightHand", before=64, after=60,
		reach_to=(0.0, 1.5, -0.72), hips_keep=0.8, legs_home=0.4, step=0.0,
		snap={"startup": 9, "reach": 12, "hold": 4, "follow": 8, "follow_out": 6, "settle": 10})
# The guard: the home stance itself, held (the game also stands in its
# first frame between blows, `MeleeClips.SETS`).
GUARD = {"name": "Verge_Fists_Guard", "take": HOME[0], "from": HOME[1], "to": HOME[1] + 48, "hit": HOME[1],
		"aim": HOME[2], "home": HOME, "guard_at": GUARD_AT, "collar_lift": COLLAR_LIFT, "hold": True, "frames": 12,
		"marks": {"up": 6}}
# The parry: a short catch, the lead hand's start of a hook, and home.
PARRY = {"name": "Verge_Fists_Parry", "take": TAKE % "14_01", "from": 2915 - 30, "to": 2915 + 26, "hit": 2915,
		"aim": "LeftHand", "home": HOME, "guard_at": GUARD_AT, "collar_lift": COLLAR_LIFT, "ease_in": 2, "ease_out": 8,
		"marks": {"beat": 4, "ready": 14}}

CLIPS = [JAB, CROSS, HOOK, HAYMAKER, GUARD, PARRY]
