"""Shared parts for the power weapons (`rail_lance.py`, `helion.py`,
`arc_mortar.py`, `storm_cannon.py`): the house pistol grip with its guard
and trigger, coil rings and the markers every one carries.

Power weapons keep the hand places the game was tuned on with their old
box models (`Look._power_model`), so the poses, reach and recoil read the
same: each module's numbers are those stations, drawn in Blender space
(x toward the muzzle, z up, y to the left). The game loads them through
`Look._own_power_model`, which turns them to point along -Z and lights
every "Glow" part in the weapon's own colour (`Gun.tracer_color`)."""

import math

import gunkit as k

RAKE = 16.0       # the pistol grip's lean back from square to the bore
GRIP_LEN = 0.105  # how far the grip hangs below the trigger's height


def grip(name: str, grip_x: float, trigger_x: float, top_z: float, trigger_z: float, width: float = 0.032,
		mat: str = "Rubber") -> None:
	"""A raked pistol grip whose axis passes `grip_x` at `trigger_z`, hung
	from `top_z`, with a palm swell, a finger ridge and a flared base; a
	trigger guard and blade ahead of it at `trigger_x`; and the "Grip" and
	"Trigger" markers."""
	r = math.radians(RAKE)
	d = (-math.sin(r), -math.cos(r))
	f = (math.cos(r), -math.sin(r))
	gz = top_z
	gx = grip_x + math.sin(r) * (gz - trigger_z) / math.cos(r)
	front, back = [], []
	steps = 10
	for i in range(steps + 1):
		u = i / steps
		t = (GRIP_LEN + (trigger_z - top_z) * -1.0) * u
		swell = 0.004 * math.sin(math.pi * min(u / 0.8, 1.0))
		ridge = 0.0022 * math.sin(math.pi * u * 3.0) if 0.2 < u < 0.85 else 0.0
		fo = 0.0235 + ridge * 0.5
		bo = 0.026 + swell
		if u > 0.9:
			fo += 0.003
			bo += 0.004
		cx, cz = gx + d[0] * t, gz + d[1] * t
		front.append((cx + f[0] * fo, cz + f[1] * fo))
		back.append((cx - f[0] * bo, cz - f[1] * bo))
	top_back = (back[0][0] - 0.014, gz + 0.004)
	k.side(name + "Grip", [top_back, (front[0][0] + 0.004, gz + 0.004)] + front + list(reversed(back)), width, mat,
			bevel=0.009, segments=4, angle=30.0)
	# The guard: a loop from the grip's front to under the trigger and up.
	g0 = grip_x + 0.01
	low = trigger_z - 0.022
	k.side(name + "Guard", [(g0, top_z), (trigger_x + 0.03, top_z), (trigger_x + 0.03, trigger_z + 0.006),
			(trigger_x + 0.018, low), (g0 + 0.004, low)], 0.011, "Metal", bevel=0.0015,
			holes=[[(grip_x + 0.03, top_z - 0.004), (trigger_x + 0.02, top_z - 0.004), (trigger_x + 0.02, trigger_z + 0.002),
				(trigger_x + 0.012, low + 0.005), (grip_x + 0.03, low + 0.005)]])
	k.side(name + "Trigger", [(trigger_x - 0.008, top_z - 0.002), (trigger_x - 0.003, top_z - 0.002),
			(trigger_x, trigger_z + 0.002), (trigger_x - 0.0015, trigger_z - 0.008), (trigger_x - 0.0055, trigger_z - 0.008),
			(trigger_x - 0.0045, trigger_z + 0.002)], 0.006, "Steel", bevel=0.0008)
	k.marker("Grip", (grip_x, 0.0, trigger_z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (trigger_x, 0.0, trigger_z))
	k.marker("TriggerRest", (trigger_x + 0.022, -0.02, top_z - 0.004))


def ring(name: str, x: float, radius: float, length: float, mat: str, z: float = 0.0, inner: float = 0.0,
		sides: int = 24) -> None:
	"""A band round something lying along X, `length` long, centred on `x`."""
	k.tube(name, radius, x - length / 2, x + length / 2, mat, sides=sides, z=z, inner=inner)


def frame(name: str, x: float, half_y: float, z0: float, z1: float, thick: float, length: float, mat: str) -> None:
	"""A square ring standing across X (a coil round a pair of rails)."""
	obj = k.box(name, (x - length / 2, -half_y, z0), (x + length / 2, half_y, z1), mat, bevel=0.002)
	k.cut_box(obj, (x - length, -half_y + thick, z0 + thick), (x + length, half_y - thick, z1 - thick))
