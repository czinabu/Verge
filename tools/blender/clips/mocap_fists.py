"""The bare hands' clips from motion capture (`retarget.py`): a boxer's
jab, cross, lead hook and rear hook (the heavy) out of the CMU database's
boxing takes (subject 14, fetched by `retarget.fetch`), retargeted onto the game's
body, put in place, the fists shut, and eased in from and out to one shared
guard so every blow starts and ends in the same stance and the game chains
them. Same clip names and marks as the hand-keyed set (`clips/fists.py`),
so `MeleeClips` plays either.

Each clip: the take, its window (`from`, `to`, take frames at 120 a
second), the frame the blow lands (`hit`) and the fist that lands it
(`aim`, pointed straight ahead there). Marks come from `hit`: the lead
4 frames before it, the follow-through 5 after, ready at the end.
"""

MOCAP = True
WEAPON = ""
TAKE = "%s"

# The guard every clip eases in from and out to: subject 14 squared up
# between punches, fists by the cheekbones.
HOME = (TAKE % "14_02", 209, ["LeftHand", "RightHand"])


def _blow(name: str, take: str, hit: int, aim: str, before: int = 40, after: int = 52, **more) -> dict:
	spec = {"name": name, "take": TAKE % take, "from": hit - before, "to": hit + after, "hit": hit, "aim": aim,
			"home": HOME, "ease_in": 4, "ease_out": 6}
	spec.update(more)
	return spec


JAB = _blow("Verge_Fists_Jab", "14_02", 269, "LeftHand")
CROSS = _blow("Verge_Fists_Cross", "14_01", 3531, "RightHand")
HOOK = _blow("Verge_Fists_Hook", "14_01", 2915, "LeftHand")
HAYMAKER = _blow("Verge_Fists_Haymaker", "14_03", 3039, "RightHand", before=64, after=60, lead=6)
# The guard: the home stance raised over 6 frames and held.
GUARD = {"name": "Verge_Fists_Guard", "take": HOME[0], "from": HOME[1], "to": HOME[1] + 48, "hit": HOME[1],
		"aim": HOME[2], "home": HOME, "ease_in": 0, "ease_out": 0, "frames": 12, "marks": {"up": 6}}
# The parry: a short catch, the lead hand's start of a hook, and home.
PARRY = {"name": "Verge_Fists_Parry", "take": TAKE % "14_01", "from": 2915 - 30, "to": 2915 + 26, "hit": 2915,
		"aim": "LeftHand", "home": HOME, "ease_in": 2, "ease_out": 8, "marks": {"beat": 4, "ready": 14}}

CLIPS = [JAB, CROSS, HOOK, HAYMAKER, GUARD, PARRY]
