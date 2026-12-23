"""How the skin of a person's limbs follows the skeleton's helper bones.

The clips turn one bone a limb segment. Skin bound straight to those bones
caves in where a limb bends far (the elbow, the knee, the hip) and wrings
like a towel where it turns about its length (the shoulder, the forearm). So
the skin follows helper bones instead, which no clip knows about and
`JointLimits.apply_helper_bones` places after every pose:

- a "Half" bone at each joint, bent half as far as the joint: skin shared by
  the two sides of a joint goes half way round on it, not straight across;
- "Twist" bones down each segment, so the turn about its length is spread
  along it: none of it at the shoulder or hip, all of it at the elbow or
  knee; none of a forearm's at the elbow, all of it (and most of the hand's)
  at the wrist.

`spread` moves one point's weights onto them. It first gathers whatever is on
helper bones already back to the two bones of each joint, so running it again
gives the same weights, on a body, a suit or a modelled garment alike.
"""

from __future__ import annotations

SIDES = (".L", ".R")

# Helper bone -> (parent, the bone it sits on: same place and rest turn).
# A helper that sits on its parent rests at identity. New ones are added at
# the end of a skeleton, in this order.
HELPERS: dict[str, tuple[str, str]] = {}
for _s in SIDES:
    HELPERS["UpperArmTwist" + _s] = ("UpperArm" + _s, "UpperArm" + _s)
for _s in SIDES:
    HELPERS["LowerArmTwist" + _s] = ("LowerArm" + _s, "LowerArm" + _s)
for _s in SIDES:
    HELPERS["UpperLegTwist" + _s] = ("UpperLeg" + _s, "UpperLeg" + _s)
for _s in SIDES:
    HELPERS["UpperArmHalf" + _s] = ("Shoulder" + _s, "UpperArm" + _s)
    HELPERS["UpperArmTwistMid" + _s] = ("UpperArm" + _s, "UpperArm" + _s)
    HELPERS["LowerArmHalf" + _s] = ("UpperArm" + _s, "LowerArm" + _s)
    HELPERS["LowerArmTwistA" + _s] = ("LowerArm" + _s, "LowerArm" + _s)
    HELPERS["LowerArmTwistB" + _s] = ("LowerArm" + _s, "LowerArm" + _s)
    HELPERS["LowerArmTwistC" + _s] = ("LowerArm" + _s, "LowerArm" + _s)
    HELPERS["UpperLegHalf" + _s] = ("Hips", "UpperLeg" + _s)
    HELPERS["LowerLegHalf" + _s] = ("UpperLeg" + _s, "LowerLeg" + _s)
    HELPERS["LowerLegTwist" + _s] = ("LowerLeg" + _s, "LowerLeg" + _s)

# Each segment: the bone, the bone at its far end, the bones its skin follows
# from the near end to the far one, where along it (0..1) the turn starts and
# ends, and whether it eases in and out.
SEGMENTS = [
    ("UpperArm", "LowerArm", ("UpperArmTwist", "UpperArmTwistMid", "UpperArm"), 0.0, 0.85, True),
    ("LowerArm", "Wrist", ("LowerArmTwistA", "LowerArmTwistB", "LowerArmTwistC", "LowerArmTwist"), 0.05, 0.95, False),
    ("UpperLeg", "LowerLeg", ("UpperLegTwist", "UpperLeg"), 0.0, 0.85, True),
    ("LowerLeg", "Foot", ("LowerLegTwist", "LowerLeg"), 0.05, 0.95, False),
]
# Each joint: its half bone, the bone below it, and those above it that share
# skin with it ("" for no side).
JOINTS = [
    ("UpperArmHalf", "UpperArm", ("Shoulder", "Chest")),
    ("LowerArmHalf", "LowerArm", ("UpperArm",)),
    ("UpperLegHalf", "UpperLeg", ("Hips",)),
    ("LowerLegHalf", "LowerLeg", ("UpperLeg",)),
]
MIDDLE = ("Chest", "Hips")
# Bones a point may follow (the game's meshes hold four).
MOST = 4


def _sided(bone: str, side: str) -> str:
    return bone if bone in MIDDLE else bone + side


def gather(weights: dict[str, float], side: str) -> None:
    """Puts what helper bones hold back on the bones the clips turn."""
    for bone, _end, chain, _lo, _hi, _ease in SEGMENTS:
        held = sum(weights.pop(link + side, 0.0) for link in {bone, *chain})
        if held > 0.0:
            weights[bone + side] = held
    for half, below, above in JOINTS:
        held = weights.pop(half + side, 0.0)
        if held > 0.0:
            for bone in (below + side, _sided(above[0], side)):
                weights[bone] = weights.get(bone, 0.0) + held * 0.5


def spread(point: tuple[float, float, float], weights: dict[str, float], places: dict[str, tuple[float, float, float]]) -> dict[str, float]:
    """`weights` (bone name -> share) of a point at rest, moved onto the
    helper bones. `places` is where each bone is at rest."""
    out = dict(weights)
    for side in SIDES:
        gather(out, side)
        for half, below, above in JOINTS:
            for bone in above:
                bone = _sided(bone, side)
                shared = min(out.get(bone, 0.0), out.get(below + side, 0.0))
                if shared <= 0.0:
                    continue
                out[bone] -= shared
                out[below + side] -= shared
                out[half + side] = out.get(half + side, 0.0) + 2.0 * shared
        for bone, end, chain, lo, hi, ease in SEGMENTS:
            held = out.pop(bone + side, 0.0)
            if held <= 0.0:
                continue
            a, b = places[bone + side], places[end + side]
            line = [b[i] - a[i] for i in range(3)]
            along = sum((point[i] - a[i]) * line[i] for i in range(3)) / sum(v * v for v in line)
            along = max(0.0, min(1.0, (along - lo) / (hi - lo)))
            if ease:
                along = along * along * (3.0 - 2.0 * along)
            at = along * (len(chain) - 1)
            for i, link in enumerate(chain):
                share = held * max(0.0, 1.0 - abs(at - i))
                if share > 0.0:
                    out[link + side] = out.get(link + side, 0.0) + share
    kept = sorted(((w, n) for n, w in out.items() if w > 1e-4), reverse=True)[:MOST]
    total = sum(w for w, _n in kept)
    return {n: w / total for w, n in kept} if total > 0.0 else dict(weights)
