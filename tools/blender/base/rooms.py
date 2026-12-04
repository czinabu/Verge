"""The home base rooms' kit: the armory's, gear hall's, garage's, stores',
ops room's and briefing room's furniture, each a model the game hangs over the room's greybox
(`Look.base_kit`).

	tools/blender/run.sh tools/blender/base/rooms.py -- --export assets/base
	tools/blender/run.sh tools/blender/base/rooms.py -- --render /tmp/rooms   # studio shots

Each piece is built at its size in the game, +Z up, its front toward -Y
(Godot's +Z, into the room). Where its origin is, and the measures it
follows in `HomeBase`, is said on each piece. What every piece is built with
is in `kit.py`.
"""

import math
import os
import sys

import bpy  # noqa: F401
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
from kit import Piece, build  # noqa: E402


def header():
	"""A section's sign board (`HomeBase._section_header`): 1 m wide, 0.3 m
	tall, hung flat on a wall, its origin at its middle on the wall's face.
	The game stretches it along X to the section and writes the name on it."""
	p = Piece("room_header")
	p.box((0, 0.03, 0), (1.0, 0.06, 0.3), "beam", bevel=0.012)
	p.box((0, -0.002, 0), (0.98, 0.01, 0.24), "kick")
	p.box((0, -0.006, -0.13), (0.96, 0.01, 0.012), "warm")
	p.box((0, -0.006, 0.13), (0.96, 0.01, 0.006), "accent")
	return p.finish()


def cradle(name: str, w: float, h: float):
	"""A weapon's backing panel on the armory wall (`HomeBase._build_mount`),
	`w` by `h`, its origin at the display's middle: a bevelled frame and a
	dark pegboard face set into it, with a cap along the top. The lit
	rarity strip is the game's own, on top of it. Two surfaces only: there
	are dozens of these in a stocked armory."""
	p = Piece(name)
	back = 0.12
	p.box((0, back + 0.02, 0), (w + 0.06, 0.04, h + 0.06), "beam", bevel=0.012)
	p.box((0, back - 0.005, 0), (w - 0.06, 0.01, h - 0.08), "kick")
	# Pegboard holes: rows of small dark studs on the face.
	cols = max(2, int((w - 0.2) / 0.1))
	rows = max(2, int((h - 0.2) / 0.1))
	for i in range(cols):
		for j in range(rows):
			x = -(cols - 1) * 0.05 + i * 0.1
			z = -(rows - 1) * 0.05 + j * 0.1
			p.box((x, back - 0.012, z), (0.018, 0.006, 0.018), "beam")
	p.box((0, back - 0.03, h / 2 + 0.005), (w + 0.06, 0.06, 0.02), "beam")
	return p.finish()


def runner():
	"""The rubber runner down a room's middle (`HomeBase._runner`): 2 m by
	1 m, its origin at its middle on the floor; the game stretches it along
	Y. Lit amber edges."""
	p = Piece("room_runner")
	p.box((0, 0, 0.006), (2.0, 1.0, 0.012), "rubber")
	for side in (-1, 1):
		p.box((side * 0.97, 0, 0.008), (0.04, 1.0, 0.016), "beam")
		p.box((side * 0.93, 0, 0.0125), (0.02, 1.0, 0.004), "warm")
	return p.finish()


def loadout_table():
	"""The armory's loadout table (`HomeBase.LOADOUT_TABLE`): 1.5 by 2.8, its
	top 0.95 up, its origin at its middle on the floor, the long side along
	Y. A recessed plinth, a dark glass top in a steel rim, a lit edge under
	the rim and a lit sign panel on its front end."""
	p = Piece("armory_loadout_table")
	w, d, top = 1.5, 2.8, 0.95
	p.box((0, 0, 0.06), (w - 0.2, d - 0.2, 0.12), "kick")
	p.box((0, 0, 0.5), (w - 0.1, d - 0.1, 0.76), "seal", bevel=0.02)
	for side in (-1, 1):
		p.box((side * (w / 2 - 0.04), 0, 0.5), (0.02, d - 0.4, 0.5), "rib")
	p.box((0, -(d / 2 - 0.04), 0.52), (w - 0.4, 0.02, 0.36), "kick")
	p.box((0, -(d / 2 - 0.05), 0.52), (w - 0.5, 0.01, 0.02), "accent")
	p.box((0, 0, top - 0.06), (w, d, 0.06), "beam", bevel=0.01)
	p.box((0, 0, top - 0.02), (w - 0.12, d - 0.12, 0.02), "glass")
	for side in (-1, 1):
		p.box((side * (w / 2 + 0.002), 0, top - 0.1), (0.01, d - 0.1, 0.012), "warm")
		p.box((0, side * (d / 2 + 0.002), top - 0.1), (w - 0.1, 0.01, 0.012), "warm")
	return p.finish()


def plinth():
	"""An armor stand's round plinth (`HomeBase.PLINTH_HIGH`): 0.55 round,
	0.25 tall, its origin at its middle on the floor. A dark base, a lit ring
	under the lip and a stepped top; three surfaces."""
	p = Piece("gear_plinth")
	p.cyl((0, 0, 0.05), 0.5, 0.1, "beam", 40)
	p.cyl((0, 0, 0.15), 0.55, 0.1, "seal", 40)
	p.cyl((0, 0, 0.105), 0.56, 0.012, "warm", 40)
	p.cyl((0, 0, 0.21), 0.53, 0.02, "beam", 40)
	p.cyl((0, 0, 0.235), 0.46, 0.03, "seal", 40)
	return p.finish()


def cubbies():
	"""The gear hall's helmet wall (`HomeBase.CUBBY`): three cells across
	and two high, each 1.2 wide and 1.0 tall, over a 0.8 m plinth, 0.6 deep
	from the wall. Its origin on the floor at the middle of its back, which
	stands on the wall. Each cell lit along its top and floored in steel."""
	p = Piece("gear_cubbies")
	cols, rows, cw, ch, base, deep = 3, 2, 1.2, 1.0, 0.8, 0.6
	wide = cols * cw + 0.1
	y = -deep / 2
	p.box((0, y, base / 2), (wide, deep, base), "seal", bevel=0.015)
	p.box((0, -deep + 0.01, 0.06), (wide - 0.1, 0.02, 0.12), "kick")
	p.box((0, -0.03, base + rows * ch / 2), (wide, 0.06, rows * ch), "kick")
	for j in range(rows + 1):
		p.box((0, y, base + j * ch), (wide, deep, 0.05), "beam", bevel=0.008)
	for i in range(cols + 1):
		x = -cols * cw / 2 + i * cw
		p.box((x, y, base + rows * ch / 2), (0.05, deep, rows * ch), "beam", bevel=0.008)
	for i in range(cols):
		for j in range(rows):
			x = -cols * cw / 2 + (i + 0.5) * cw
			z = base + j * ch
			p.box((x, y, z + ch - 0.04), (cw - 0.12, 0.3, 0.012), "warm")
			p.box((x, -deep + 0.02, z + 0.035), (cw - 0.1, 0.02, 0.01), "accent")
	return p.finish()


def chip_case():
	"""The gear hall's chip counter (`HomeBase.CHIP_CASE`): 1.6 by 4.4, its
	top 1.0 up, its origin at its middle on the floor, the long side along Y.
	The game sets the glass over it."""
	p = Piece("gear_chip_case")
	w, d, top = 1.6, 4.4, 1.0
	p.box((0, 0, 0.06), (w - 0.2, d - 0.2, 0.12), "kick")
	p.box((0, 0, 0.53), (w - 0.1, d - 0.1, 0.82), "seal", bevel=0.02)
	p.box((0, 0, top - 0.04), (w, d, 0.08), "beam", bevel=0.01)
	p.box((0, 0, top + 0.002), (w - 0.14, d - 0.14, 0.01), "kick")
	for side in (-1, 1):
		p.box((side * (w / 2 + 0.002), 0, top - 0.1), (0.01, d - 0.1, 0.012), "accent")
		p.box((0, side * (d / 2 + 0.002), top - 0.1), (w - 0.1, 0.01, 0.012), "accent")
	# The glass hood's frame: posts at the corners and a lit cap.
	hood = 0.75
	for sx in (-1, 1):
		for sy in (-1, 1):
			p.box((sx * (w / 2 - 0.04), sy * (d / 2 - 0.04), top + hood / 2), (0.05, 0.05, hood), "beam")
	p.box((0, 0, top + hood), (w, d, 0.05), "beam", bevel=0.008)
	p.box((0, 0, top + hood - 0.03), (w - 0.2, d - 0.2, 0.01), "glow")
	return p.finish()


def rig_wall():
	"""The gear hall's back wall for the rigs (`HomeBase.RIG_WALL`): a
	recessed bay behind each of four stands 2 m apart from x -3.4 (clear of
	the armor down the right wall), a rail over them with a lamp over each.
	Its origin on the floor at the room's middle, on the wall."""
	p = Piece("gear_rig_wall")
	for i in range(4):
		x = -3.4 + 2.0 * i
		p.box((x, -0.02, 1.4), (1.5, 0.04, 2.6), "kick")
		p.box((x, -0.045, 2.68), (1.4, 0.01, 0.012), "warm")
		for side in (-1, 1):
			p.box((x + side * 0.78, -0.06, 1.4), (0.06, 0.12, 2.7), "beam", bevel=0.01)
			p.box((x + side * 0.74, -0.125, 1.4), (0.01, 0.01, 2.4), "accent")
		# The lamp over the bay, on the rail.
		p.box((x, -0.35, 3.25), (0.3, 0.22, 0.14), "beam", bevel=0.01)
		p.box((x, -0.35, 3.175), (0.22, 0.14, 0.01), "glow")
	p.box((-0.4, -0.18, 3.4), (7.8, 0.08, 0.08), "rib")
	for x in (-4.3, -0.4, 3.5):
		p.box((x, -0.09, 3.4), (0.06, 0.18, 0.06), "beam")
	return p.finish()


def turntable():
	"""The garage's turntable under its first bay (`HomeBase.TURNTABLE`):
	1.65 round, its lit top `TURNTABLE_HIGH` (0.08) up, its origin at its
	middle on the floor. A dark rim, a lit ring under its lip and a lit top
	the vehicle stands on."""
	p = Piece("garage_turntable")
	p.cyl((0, 0, 0.025), 1.65, 0.05, "beam", 64)
	p.cyl((0, 0, 0.055), 1.62, 0.014, "warm", 64)
	p.cyl((0, 0, 0.0625), 1.56, 0.025, "beam", 64)
	p.cyl((0, 0, 0.0755), 1.48, 0.009, "glow", 64)
	return p.finish()


def lift():
	"""The garage's lift bay (`HomeBase.LIFT_BAY_HIGH`): a deck 2.4 by 3.6,
	its top 0.9 up, on a post at each corner that stands on past it, its
	origin at its middle on the floor, the long side along Y."""
	p = Piece("garage_lift")
	w, d, top = 2.4, 3.6, 0.9
	p.box((0, 0, top - 0.06), (w, d, 0.12), "beam", bevel=0.01)
	p.box((0, 0, top - 0.005), (w - 0.1, d - 0.1, 0.01), "seal")
	for side in (-1, 1):
		p.box((side * 0.7, 0, top - 0.2), (0.25, d - 0.3, 0.16), "beam")
		p.box((side * (w / 2 + 0.003), 0, top - 0.1), (0.008, d - 0.2, 0.012), "warm")
	for sx in (-1, 1):
		for sy in (-1, 1):
			p.box((sx * (w / 2 + 0.05), sy * (d / 2 - 0.15), 0.75), (0.14, 0.14, 1.5), "hazard", bevel=0.01)
			p.box((sx * (w / 2 + 0.05), sy * (d / 2 - 0.15), 0.015), (0.3, 0.3, 0.03), "beam")
	return p.finish()


def roll_door():
	"""The garage's roll-up door on its back wall (`HomeBase._furnish_garage`):
	4.0 wide and 3.6 tall, in a hazard frame under a lit bar, its origin on
	the floor at its middle, on the wall. A dummy: it never opens."""
	p = Piece("garage_door")
	w, h = 4.0, 3.6
	p.box((0, -0.03, h / 2), (w, 0.04, h), "seal")
	n = int(h / 0.24)
	for i in range(1, n):
		p.box((0, -0.055, i * h / n), (w - 0.04, 0.012, 0.018), "beam")
	p.box((0, -0.07, 0.04), (w, 0.04, 0.08), "kick")
	for side in (-1, 1):
		p.box((side * (w / 2 + 0.14), -0.08, h / 2 + 0.15), (0.28, 0.16, h + 0.3), "hazard", bevel=0.01)
	p.box((0, -0.08, h + 0.2), (w + 0.56, 0.16, 0.3), "hazard", bevel=0.01)
	p.box((0, -0.25, h + 0.42), (w + 0.4, 0.5, 0.16), "beam", bevel=0.01)
	p.box((0, -0.45, h + 0.335), (w + 0.2, 0.06, 0.012), "warm")
	return p.finish()


def tool_wall():
	"""The garage's tool wall (`HomeBase.TOOL_WALL`): a pegboard 2.6 wide
	hung with tools over a red tool chest 1.2 wide, its origin on the floor
	at its middle, on the wall, under a lit bar."""
	p = Piece("garage_tool_wall")
	p.box((0, -0.03, 1.8), (2.6, 0.04, 1.3), "kick")
	p.box((0, -0.04, 2.47), (2.7, 0.08, 0.06), "beam")
	p.box((0, -0.04, 1.13), (2.7, 0.08, 0.06), "beam")
	p.box((0, -0.12, 2.56), (2.4, 0.16, 0.08), "beam", bevel=0.01)
	p.box((0, -0.18, 2.515), (2.3, 0.04, 0.01), "warm")
	# Tools: spanners, a hammer, screwdrivers, a coil.
	for i, (wide, tall) in enumerate([(0.05, 0.32), (0.05, 0.28), (0.05, 0.24), (0.04, 0.2)]):
		p.box((-1.05 + i * 0.13, -0.06, 2.0), (wide, 0.02, tall), "rib")
	p.box((-0.35, -0.06, 2.0), (0.04, 0.02, 0.4), "beam")
	p.box((-0.35, -0.07, 2.18), (0.18, 0.04, 0.07), "rib")
	for i in range(5):
		p.box((0.05 + i * 0.09, -0.06, 1.95), (0.025, 0.02, 0.22), "red" if i % 2 else "rib")
	p.cyl((0.85, -0.08, 1.85), 0.18, 0.06, "rib", 20)
	p.box((0.85, -0.08, 1.85), (0.2, 0.08, 0.2), "kick")
	# The chest: drawers in a red body on a dark plinth.
	p.box((0.2, -0.3, 0.05), (1.15, 0.5, 0.1), "kick")
	p.box((0.2, -0.3, 0.52), (1.2, 0.55, 0.84), "red", bevel=0.015)
	p.box((0.2, -0.3, 0.96), (1.24, 0.58, 0.04), "beam", bevel=0.005)
	for j in range(4):
		p.box((0.2, -0.58, 0.22 + j * 0.2), (1.0, 0.02, 0.025), "beam")
	return p.finish()


def tires():
	"""A tire stack in the garage (`HomeBase.TIRES`): four on one pile and
	two on the next, each 0.36 round, its origin on the floor between them."""
	p = Piece("garage_tires")
	for x, count in ((-0.4, 4), (0.4, 2)):
		for i in range(count):
			z = 0.12 + i * 0.245
			p.cyl((x, 0, z), 0.36, 0.24, "rubber", 24)
			p.cyl((x, 0, z), 0.2, 0.245, "beam", 16)
	return p.finish()


def bay_plate():
	"""The lit plate at the foot of a garage bay that names the vehicle in
	it (`HomeBase._bay_plate`): a slanted face 0.8 by 0.4 on a post, its
	origin on the floor under the post, its face toward -Y."""
	p = Piece("garage_bay_plate")
	p.box((0, 0, 0.3), (0.1, 0.1, 0.6), "beam")
	p.box((0, 0, 0.01), (0.3, 0.2, 0.02), "beam")
	tilt = Matrix.Rotation(math.radians(-35), 3, "X")
	p.box((0, 0.0, 0.68), (0.84, 0.05, 0.44), "beam", rot=tilt, bevel=0.01)
	p.box((0, -0.028, 0.68), (0.78, 0.01, 0.38), "kick", rot=tilt)
	p.box((0, -0.12, 0.5), (0.8, 0.01, 0.012), "warm", rot=tilt)
	return p.finish()


RACK_BAY, RACK_BAYS, RACK_DEEP = 1.7, 4, 0.9
RACK_LEVELS = (0.15, 1.05, 1.95, 2.85)
CRATE_LOOKS = ("crate", "crate_blue", "paint", "crate")


def _crates(p: Piece, x: float, y: float, z: float, seed: int) -> None:
	"""Two crates standing side by side on a shelf, `z` the shelf's top, in
	the cell's colours (the seed picks them), each with a lit tag."""
	for k, (dx, wide, tall) in enumerate(((-0.38, 0.66, 0.5), (0.36, 0.6, 0.42))):
		look = CRATE_LOOKS[(seed + k) % len(CRATE_LOOKS)]
		p.box((x + dx, y, z + tall / 2), (wide, 0.62, tall), look, bevel=0.01)
		p.box((x + dx, y - 0.312, z + tall * 0.62), (0.16, 0.006, 0.06), "glow")


def rack():
	"""A pallet rack down one of the stores' side walls (`HomeBase.RACK`):
	four bays 1.7 wide, four levels (`RACK_LEVELS`, each its board's top),
	0.9 deep, its origin on the floor at the middle of its back, which
	stands on the wall, its length along X. Crates fill its bottom and top
	levels; what is on show stands on the two between."""
	p = Piece("stores_rack")
	length = RACK_BAY * RACK_BAYS
	y = -RACK_DEEP / 2
	for i in range(RACK_BAYS + 1):
		x = -length / 2 + i * RACK_BAY
		for dy in (-0.06, -RACK_DEEP + 0.06):
			p.box((x, dy, 1.6), (0.09, 0.07, 3.2), "hazard", bevel=0.008)
		for z in (0.4, 1.5, 2.6):
			p.box((x, y, z), (0.04, RACK_DEEP - 0.12, 0.04), "beam")
	for level in RACK_LEVELS:
		p.box((0, y, level - 0.025), (length + 0.08, RACK_DEEP - 0.04, 0.05), "beam")
		p.box((0, -RACK_DEEP + 0.03, level - 0.06), (length + 0.08, 0.04, 0.1), "hazard")
	for i in range(RACK_BAYS):
		x = -length / 2 + (i + 0.5) * RACK_BAY
		_crates(p, x, y, RACK_LEVELS[0], i)
		_crates(p, x, y, RACK_LEVELS[3], i + 2)
	return p.finish()


def rack_crates():
	"""Crates for a rack cell with nothing on show (`HomeBase._furnish_stores`):
	two, its origin on the shelf's top in the cell's middle."""
	p = Piece("stores_rack_crates")
	_crates(p, 0, 0, 0, 1)
	return p.finish()


def fabricator():
	"""The stores' glass-front fabricator (`HomeBase.FAB_BOOTH`): a booth 2.8
	wide, 1.0 deep and 3.0 tall against the back wall, its origin on the
	floor at the middle of its back. A dark window over its bed, a lit bar
	over the window, a status panel beside it and a plate for its name. The
	console you use stands in front of it."""
	p = Piece("stores_fabricator")
	w, d, h = 2.8, 1.0, 3.0
	p.box((0, -d / 2, h / 2), (w, d, h), "beam", bevel=0.02)
	p.box((0, -d - 0.005, 1.75), (2.2, 0.01, 1.4), "glass")
	for z in (1.03, 2.47):
		p.box((0, -d - 0.02, z), (2.3, 0.04, 0.06), "kick")
	for side in (-1, 1):
		p.box((side * 1.13, -d - 0.02, 1.75), (0.06, 0.04, 1.5), "kick")
	p.box((0, -d - 0.03, 2.62), (2.1, 0.02, 0.03), "accent")
	p.box((0, -d - 0.008, 2.82), (1.6, 0.012, 0.24), "kick")
	p.box((1.25, -d - 0.008, 1.6), (0.16, 0.012, 0.3), "glow")
	p.box((0, -d - 0.02, 0.06), (w - 0.1, 0.04, 0.12), "kick")
	return p.finish()


def trader():
	"""The ops room's trader (`HomeBase.TRADER_COUNTER`): a counter 4.0 wide,
	0.8 deep and 1.1 high, 0.5 off the back wall (`TRADER_BACK`), under an
	amber lip and colour-tagged crates; behind it a bezel for the wide
	screen (`TRADER_SCREEN`, 3.6 by 0.9, its middle 1.8 up; the lit face is
	the game's) under a half-up roll shutter. Its origin on the floor at the
	middle of its back, which stands on the wall."""
	p = Piece("ops_trader")
	w, back, deep, high = 4.0, 0.5, 0.8, 1.1
	y = -(back + deep / 2)
	p.box((0, y, (high - 0.05) / 2), (w, deep, high - 0.05), "beam", bevel=0.01)
	p.box((0, y, high - 0.025), (w + 0.1, deep + 0.1, 0.05), "seal", bevel=0.005)
	p.box((0, -(back + deep) - 0.01, high - 0.1), (w, 0.02, 0.04), "warm")
	for i, look in enumerate(("crate", "crate_blue", "seal", "beam", "crate")):
		p.box((-1.6 + i * 0.8, y, high + 0.11), (0.3, 0.3, 0.22), look, bevel=0.01)
	# The screen's bezel on the wall.
	sw, sh, sz = 3.6, 0.9, 1.8
	for dz in (-1, 1):
		p.box((0, -0.08, sz + dz * (sh / 2 + 0.03)), (sw + 0.12, 0.16, 0.06), "beam")
	for dx in (-1, 1):
		p.box((dx * (sw / 2 + 0.03), -0.08, sz), (0.06, 0.16, sh), "beam")
	# The shutter, half up, over the counter's back edge, on two posts.
	top = sz + sh / 2
	p.box((0, -back, top + 0.75), (w, 0.1, 1.5), "seal")
	for i in range(6):
		p.box((0, -back - 0.055, top + 0.12 + i * 0.25), (w - 0.02, 0.02, 0.03), "beam")
	p.box((0, -back + 0.05, top + 1.6), (w + 0.2, 0.3, 0.2), "beam", bevel=0.01)
	for dx in (-1, 1):
		p.box((dx * (w / 2 + 0.05), -back, (high + top + 1.7) / 2), (0.08, 0.08, top + 1.7 - high), "beam")
	return p.finish()


def wardrobe_booth():
	"""The ops room's mirror booth (`HomeBase.WARDROBE_BOOTH`): 2.6 along
	the left-hand wall, 1.2 out from it and 3.0 high, a dark panel on its
	face for the standing mirror (the game's) to stand against, lit edges
	and a board for its name 2.7 up; and the lit plinth before the glass,
	0.5 round, its middle 2.0 out from the wall. Its origin on the floor at
	the middle of its back, on the wall."""
	p = Piece("ops_wardrobe_booth")
	w, deep, high = 2.6, 1.2, 3.0
	p.box((0, -deep / 2, high / 2), (w, deep, high), "beam", bevel=0.02)
	p.box((0, -deep - 0.005, 1.3), (1.6, 0.01, 2.3), "kick")
	p.box((0, -deep - 0.005, 2.7), (1.9, 0.01, 0.32), "kick")
	for dx in (-1, 1):
		p.box((dx * 0.92, -deep - 0.012, 1.3), (0.03, 0.02, 2.3), "glow")
	p.box((0, -deep - 0.012, high - 0.06), (w - 0.1, 0.02, 0.03), "glow")
	plinth = -(deep + 0.05 + 0.75)
	p.cyl((0, plinth, 0.012), 0.5, 0.024, "beam", 48)
	p.cyl((0, plinth, 0.026), 0.49, 0.006, "glow", 48)
	p.cyl((0, plinth, 0.03), 0.45, 0.012, "beam", 48)
	return p.finish()


def records_wall():
	"""The ops room's trophy wall (`HomeBase.RECORDS_WALL`): three shelves
	2.4 long and 0.4 deep (`RECORDS_SHELVES`, each its top) on a dark back
	panel, four trophies on each, some lit, a warm strip under each shelf,
	and the bezel for its screen 3.4 up (`RECORDS_SCREEN_Y`; the lit face is
	the game's). Its origin on the floor at the middle of its back, on the
	wall."""
	p = Piece("ops_records_wall")
	w, deep = 2.4, 0.4
	p.box((0, -0.01, 1.75), (w + 0.1, 0.02, 2.2), "kick")
	for r, z in enumerate((1.0, 1.75, 2.5)):
		p.box((0, -deep / 2, z - 0.025), (w, deep, 0.05), "beam", bevel=0.005)
		p.box((0, -deep + 0.02, z - 0.06), (w - 0.1, 0.01, 0.012), "warm")
		for c in range(4):
			x = -0.9 + c * 0.6
			lit = (r + c) % 3 == 0
			p.box((x, -deep / 2, z + 0.02), (0.2, 0.2, 0.04), "beam")
			if (r + c) % 2:
				p.box((x, -deep / 2, z + 0.17), (0.15, 0.15, 0.26), "glow" if lit else "rib", bevel=0.01)
			else:
				p.cyl((x, -deep / 2, z + 0.16), 0.08, 0.24, "glow" if lit else "rib", 16)
	sz, sh = 3.4, 0.9
	for dz in (-1, 1):
		p.box((0, -0.08, sz + dz * (sh / 2 + 0.03)), (w + 0.12, 0.16, 0.06), "beam")
	for dx in (-1, 1):
		p.box((dx * (w / 2 + 0.03), -0.08, sz), (0.06, 0.16, sh), "beam")
	return p.finish()


def mastery_column():
	"""The ops room's mastery column (`HomeBase.MASTERY_COLUMN`): a column
	of light 4.3 tall on a base 0.8 round, a ring round it for each tier,
	the first four lit, between posts, under a cap. Its origin on the floor
	at its middle."""
	p = Piece("ops_mastery_column")
	high = 4.3
	p.cyl((0, 0, 0.14), 0.8, 0.28, "beam", 48)
	p.cyl((0, 0, 0.285), 0.78, 0.012, "warm", 48)
	p.cyl((0, 0, 0.3), 0.7, 0.02, "beam", 48)
	p.cyl((0, 0, (0.3 + high - 0.12) / 2), 0.3, high - 0.42, "glow", 32)
	for i in range(4):
		a = math.pi / 4 + i * math.pi / 2
		p.box((0.42 * math.cos(a), 0.42 * math.sin(a), (0.3 + high - 0.12) / 2), (0.04, 0.04, high - 0.42), "rib")
	for i in range(6):
		p.cyl((0, 0, 0.6 + 0.6 * i), 0.55, 0.04, "warm" if i < 4 else "rib", 48)
	p.cyl((0, 0, high - 0.06), 0.5, 0.12, "beam", 48)
	return p.finish()


def board_screen():
	"""One of the briefing room's world screens (`HomeBase.BOARD_SCREEN`):
	a frame 1.9 wide and 2.5 tall, 0.1 deep, a lit cap along its top and
	holo bars low down on its face (the lit face, the world's name and news
	and its status bar are the game's). Its origin at the middle of its
	face."""
	p = Piece("briefing_screen")
	w, h = 1.9, 2.5
	p.box((0, 0.05, 0), (w, 0.1, h), "beam", bevel=0.015)
	p.box((0, -0.005, h / 2 - 0.06), (w - 0.3, 0.01, 0.012), "glow")
	for k in range(4):
		tall = 0.15 + (k % 3) * 0.12
		p.box((-0.55 + k * 0.37, -0.02, -0.9 + tall / 2), (0.24, 0.006, tall), "accent")
	return p.finish()


def war_table():
	"""The briefing room's round war table (`HomeBase.WAR_TABLE_RADIUS`):
	1.6 round, its top 0.95 up (`WAR_TABLE_TOP`) with a lit map grid and
	rim, on a pedestal, and a wireframe globe 0.7 round over a holo base in
	its middle. Its origin on the floor at its middle."""
	p = Piece("briefing_war_table")
	r, top = 1.6, 0.95
	p.cyl((0, 0, 0.02), 1.0, 0.04, "kick", 48)
	p.cyl((0, 0, (top - 0.1) / 2), 0.9, top - 0.1, "beam", 48)
	p.cyl((0, 0, top - 0.05), r, 0.1, "seal", 64)
	p.cyl((0, 0, top - 0.11), r + 0.02, 0.02, "accent", 64)
	for k in range(-3, 4):
		x = k * 0.4
		span = 2 * math.sqrt(max(0.0, (r - 0.1) ** 2 - x * x))
		p.box((x, 0, top + 0.002), (0.012, span, 0.004), "accent")
		p.box((0, x, top + 0.002), (span, 0.012, 0.004), "accent")
	p.cyl((0, 0, top + 0.03), 0.5, 0.06, "kick", 32)
	p.cyl((0, 0, top + 0.18), 0.42, 0.24, "accent", 32)
	# The globe: meridians and parallels, each of straight members.
	gz, gr, seg, t = top + 1.0, 0.7, 24, 0.012
	for m in range(6):
		a = m * math.pi / 6
		for i in range(seg):
			b0, b1 = i * 2 * math.pi / seg, (i + 1) * 2 * math.pi / seg
			pt = lambda b: (gr * math.cos(b) * math.cos(a), gr * math.cos(b) * math.sin(a), gz + gr * math.sin(b))
			p.beam(pt(b0), pt(b1), (t, t), "accent")
	for j in range(1, 6):
		lat = -math.pi / 2 + j * math.pi / 6
		rr, zz = gr * math.cos(lat), gz + gr * math.sin(lat)
		for i in range(seg):
			b0, b1 = i * 2 * math.pi / seg, (i + 1) * 2 * math.pi / seg
			p.beam((rr * math.cos(b0), rr * math.sin(b0), zz), (rr * math.cos(b1), rr * math.sin(b1), zz), (t, t), "accent")
	return p.finish()


def brief_bench():
	"""A tiered bench down one of the briefing room's side walls
	(`HomeBase.BRIEF_BENCH`): 5.0 long, a seat 0.9 high against the wall and
	one 0.45 high before it, each 0.6 deep with a pad on top and a lit
	front edge. Its origin on the floor at the middle of its back, on the
	wall, its length along X."""
	p = Piece("briefing_bench")
	run, deep = 5.0, 0.6
	for tier, high in enumerate((0.9, 0.45)):
		y = -deep * (tier + 0.5)
		p.box((0, y, high / 2), (run, deep, high), "seal", bevel=0.01)
		p.box((0, y + 0.02, high + 0.015), (run - 0.1, deep - 0.08, 0.03), "beam", bevel=0.008)
		p.box((0, y - deep / 2 - 0.005, high - 0.03), (run, 0.01, 0.02), "accent")
		p.box((0, y - deep / 2 - 0.005, 0.04), (run, 0.01, 0.08), "kick")
	return p.finish()


def holo_ring():
	"""The ring of light in the briefing room's ceiling over the war table
	(`HomeBase.HOLO_RING_RADIUS`): a dark disc 2.5 round under the ceiling
	with a lit ring 2.6 round at its edge. Its origin at its middle on the
	ceiling, hanging down from it."""
	p = Piece("briefing_holo_ring")
	r, seg = 2.6, 64
	p.cyl((0, 0, -0.03), r - 0.1, 0.05, "beam", seg)
	for i in range(seg):
		a0, a1 = i * 2 * math.pi / seg, (i + 1) * 2 * math.pi / seg
		p.beam((r * math.cos(a0), r * math.sin(a0), -0.06), (r * math.cos(a1), r * math.sin(a1), -0.06), (0.08, 0.03), "glow")
	return p.finish()


OPS_BRIEFING = [trader, wardrobe_booth, records_wall, mastery_column, board_screen, war_table, brief_bench, holo_ring]


if __name__ == "__main__":
	build(OPS_BRIEFING + [turntable, lift, roll_door, tool_wall, tires, bay_plate, rack, rack_crates, fabricator, header, lambda: cradle("armory_cradle_long", 1.82, 1.05), lambda: cradle("armory_cradle_short", 1.0, 0.62),
			lambda: cradle("armory_cradle_tall", 0.8, 2.3), runner, loadout_table, plinth, cubbies, chip_case, rig_wall])
