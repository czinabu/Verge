"""Measures how a closed fist sits on each melee weapon's handle: how deep
the finger skin sinks into the handle and how far the fingers stand off it.

  tools/blender/run.sh tools/blender/grip_check.py -- [--weapons sword,axe] [--body m] [--clip Sword_Idle]
"""
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import vb  # noqa: E402

FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")


def handle_radius(held, grip_axis: Vector, grip_at: Vector) -> float:
	"""The handle's radius where the fist closes: the model's points within
	3 cm of the fist along the handle, their farthest from its line."""
	best = 0.0
	for o in held.children_recursive:
		if o.type != "MESH":
			continue
		for v in o.data.vertices:
			p = o.matrix_world @ v.co
			along = (p - grip_at).dot(grip_axis)
			if abs(along) < 0.025:
				best = max(best, ((p - grip_at) - grip_axis * along).length)
	return best


def finger_skin(arm, hand: str) -> dict:
	"""Finger -> world points of the posed skin weighted mostly to it."""
	deps = bpy.context.evaluated_depsgraph_get()
	out = {f: [] for f in FINGERS}
	for o in arm.children:
		if o.type != "MESH" or o.hide_render:
			continue
		groups = {g.index: g.name for g in o.vertex_groups}
		ev = o.evaluated_get(deps)
		mesh = ev.to_mesh()
		for v_src, v in zip(o.data.vertices, mesh.vertices):
			if not v_src.groups:
				continue
			g = max(v_src.groups, key=lambda x: x.weight)
			name = groups.get(g.group, "")
			if name.endswith("." + hand) and name.startswith(FINGERS) and g.weight > 0.5:
				out[name.split(".")[0].rstrip("1234")].append(ev.matrix_world @ v.co)
		ev.to_mesh_clear()
	return out


def measure(arm, held_holder, weapon: str, hand: str = "R") -> dict:
	grip = held_holder.matrix_world
	axis = (grip.to_3x3() @ Vector((0, 0, 1))).normalized()
	at = grip.translation + axis * float(held_holder["grip"])
	held = [c for c in held_holder.children if c.name.startswith("Held_")][0]
	r = handle_radius(held, axis, at)
	skin = finger_skin(arm, hand)
	report = {"handle_radius_cm": round(r * 100, 1)}
	for f, pts in skin.items():
		near = [p for p in pts if abs((p - at).dot(axis)) < 0.06]
		if not near:
			report[f] = None
			continue
		dists = [((p - at) - axis * (p - at).dot(axis)).length for p in near]
		sink = max(0.0, r - min(dists))
		gap = min(dists) - r
		report[f] = {"sinks_cm": round(sink * 100, 1), "nearest_gap_cm": round(gap * 100, 1)}
	return report


if __name__ == "__main__":
	a = vb.args()
	for weapon in str(a.get("weapons", "sword,katana,axe,hammer,knife")).split(","):
		vb.fresh()
		arm = vb.load_body(str(a.get("body", "m")))
		vb.play(arm, str(a.get("clip", "Sword_Idle")))
		holder = vb.hold(arm, weapon)
		bpy.context.view_layer.update()
		print("grip", weapon, measure(arm, holder, weapon))


# -- fitting the fingers to a handle -----------------------------------------

## Skin left between a finger and the handle it closes on (metres), so the
## fingers rest on it rather than in it.
SKIN_GAP = 0.002


def _finger_bones(arm, finger: str, hand: str) -> list:
	return [b for b in arm.pose.bones if b.name.startswith(finger) and b.name.endswith("." + hand)
			and b.name[len(finger):len(finger) + 1].isdigit()]


def _finger_points(arm, finger: str, hand: str) -> list:
	return finger_skin(arm, hand).get(finger, [])


def radius_profile(held, axis: Vector, at: Vector, span: float = 0.08, bin_m: float = 0.005) -> dict:
	"""The handle's radius along its length about the fist (bin -> metres)."""
	prof: dict = {}
	for o in held.children_recursive:
		if o.type != "MESH":
			continue
		for v in o.data.vertices:
			p = o.matrix_world @ v.co
			along = (p - at).dot(axis)
			if abs(along) <= span:
				k = int(round(along / bin_m))
				prof[k] = max(prof.get(k, 0.0), ((p - at) - axis * along).length)
	return prof


def _sink(points: list, axis: Vector, at: Vector, prof: dict, bin_m: float = 0.005) -> float:
	"""How deep the deepest point lies inside the handle (0 when none)."""
	worst = 0.0
	for p in points:
		along = (p - at).dot(axis)
		k = int(round(along / bin_m))
		r = max(prof.get(k - 1, 0.0), prof.get(k, 0.0), prof.get(k + 1, 0.0))
		if r <= 0.0:
			continue
		d = ((p - at) - axis * along).length
		worst = max(worst, r + SKIN_GAP - d)
	return worst


def _skin_by_bone(arm, hand: str) -> dict:
	"""Bone name -> world points of the posed skin weighted mostly to it."""
	deps = bpy.context.evaluated_depsgraph_get()
	out: dict = {}
	for o in arm.children:
		if o.type != "MESH" or o.hide_render:
			continue
		groups = {g.index: g.name for g in o.vertex_groups}
		ev = o.evaluated_get(deps)
		mesh = ev.to_mesh()
		for v_src, v in zip(o.data.vertices, mesh.vertices):
			if not v_src.groups:
				continue
			g = max(v_src.groups, key=lambda x: x.weight)
			name = groups.get(g.group, "")
			if name.endswith("." + hand) and name.startswith(FINGERS):
				out.setdefault(name, []).append(ev.matrix_world @ v.co)
		ev.to_mesh_clear()
	return out


def fit_fingers(arm, holder, hand: str = "R", open_pose: dict = None, closed_pose: dict = None) -> dict:
	"""Wraps each finger round the handle the way a hand closes: the joint
	nearest the palm turns (from `open_pose` toward and past `closed_pose`)
	until its part of the finger meets the handle, then the next joint, then
	the tip, each stopping where it would sink in. Returns bone -> share."""
	from mathutils import Quaternion
	grip = holder.matrix_world
	axis = (grip.to_3x3() @ Vector((0, 0, 1))).normalized()
	at = grip.translation + axis * float(holder["grip"])
	held = [c for c in holder.children if c.name.startswith("Held_")][0]
	prof = radius_profile(held, axis, at)
	shares = {}

	def set_share(b, t: float) -> None:
		a = open_pose[b.name].to_quaternion()
		c = closed_pose[b.name].to_quaternion()
		if a.dot(c) < 0.0:
			c.negate()
		step = a.rotation_difference(c)
		q = a if step.angle < 1e-5 else Quaternion(step.axis, step.angle * t) @ a
		b.rotation_mode = "QUATERNION"
		b.rotation_quaternion = q

	for finger in FINGERS:
		bones = sorted(_finger_bones(arm, finger, hand), key=lambda b: b.name)
		bones = [b for b in bones if not b.name[len(finger)] == "4"]
		for b in bones:
			set_share(b, 0.0)
		bpy.context.view_layer.update()
		for k, b in enumerate(bones):
			later = [x.name for x in bones[k:]] + [finger + "4." + hand]
			lo, hi = 0.0, 1.8
			for _ in range(8):
				mid = (lo + hi) * 0.5
				set_share(b, mid)
				bpy.context.view_layer.update()
				skin = _skin_by_bone(arm, hand)
				pts = [p for n in later for p in skin.get(n, [])]
				if _sink(pts, axis, at, prof) > 0.0:
					hi = mid
				else:
					lo = mid
			set_share(b, lo)
			bpy.context.view_layer.update()
			shares[b.name] = round(lo, 3)
	return shares


def hand_skin(arm, hand: str) -> list:
	"""World points of the posed skin weighted mostly to the hand (the wrist
	and every finger bone)."""
	deps = bpy.context.evaluated_depsgraph_get()
	out = []
	for o in arm.children:
		if o.type != "MESH" or o.hide_render:
			continue
		groups = {g.index: g.name for g in o.vertex_groups}
		ev = o.evaluated_get(deps)
		mesh = ev.to_mesh()
		for v_src, v in zip(o.data.vertices, mesh.vertices):
			if not v_src.groups:
				continue
			g = max(v_src.groups, key=lambda x: x.weight)
			name = groups.get(g.group, "")
			if name.endswith("." + hand) and (name.startswith(FINGERS) or name.startswith("Wrist")) and g.weight > 0.4:
				out.append(ev.matrix_world @ v.co)
		ev.to_mesh_clear()
	return out


def seat_handle(arm, holder, hand: str = "R") -> Vector:
	"""Moves the handle across its own length to rest in the open hand:
	against the palm with none of the hand's skin inside it, as near as that
	allows to where it was. Returns the move (world)."""
	grip = holder.matrix_world
	axis = (grip.to_3x3() @ Vector((0, 0, 1))).normalized()
	x = (grip.to_3x3() @ Vector((1, 0, 0))).normalized()
	y = (grip.to_3x3() @ Vector((0, 1, 0))).normalized()
	at = grip.translation + axis * float(holder["grip"])
	held = [c for c in holder.children if c.name.startswith("Held_")][0]
	r = handle_radius(held, axis, at) + SKIN_GAP
	pts = [p for p in hand_skin(arm, hand) if abs((p - at).dot(axis)) < 0.06]
	flat = [((p - at) - axis * (p - at).dot(axis)) for p in pts]
	best = None
	step = 0.0025
	for i in range(-24, 25):
		for j in range(-24, 25):
			off = x * (i * step) + y * (j * step)
			near = min((f - off).length for f in flat)
			if near < r:
				continue
			score = (near - r) * 4.0 + off.length
			if best is None or score < best[0]:
				best = (score, off)
	if best is None:
		return Vector()
	world = holder.matrix_world.copy()
	world.translation += best[1]
	holder.matrix_world = world
	bpy.context.view_layer.update()
	return best[1]


GRIP_FINGERS = ("Index", "Middle", "Ring", "Pinky")


def _pose_fingers(arm, hand: str, fingers, open_pose: dict, closed_pose: dict, t: float) -> None:
	for b in arm.pose.bones:
		if b.name.endswith("." + hand) and b.name.startswith(tuple(fingers)):
			a = open_pose[b.name].to_quaternion()
			c = closed_pose[b.name].to_quaternion()
			if a.dot(c) < 0.0:
				c.negate()
			b.rotation_mode = "QUATERNION"
			b.rotation_quaternion = a.slerp(c, t)
	bpy.context.view_layer.update()


def _ring(flat: list, step: float = 0.002, span: int = 30) -> tuple:
	"""The largest circle that fits inside a ring of 2D points (vectors in
	the handle's cross-section): (radius, centre). A centre counts only
	where points stand round it on at least 7 of 8 sides, so the circle
	cannot slip out of the open side of the hand."""
	import math
	best = (0.0, Vector())
	for i in range(-span, span + 1):
		for j in range(-span, span + 1):
			c = Vector((i * step, j * step, 0.0))
			near = 1e9
			sides = set()
			for f in flat:
				d = f - c
				dist = d.length
				near = min(near, dist)
			if near <= best[0]:
				continue
			for f in flat:
				d = f - c
				if d.length < near + 0.02:
					sides.add(int((math.atan2(d.y, d.x) + math.pi) / (2 * math.pi) * 8) % 8)
			if len(sides) >= 7:
				best = (near, c)
	return best


def fit_grip(arm, holder, hand: str, open_pose: dict, closed_pose: dict) -> dict:
	"""Fits the hand to the handle: the four fingers close together (one
	share of the way from open to the closed fist) as far as they can with
	the handle filling the ring they make, and the handle is moved across its
	length to the ring's middle. Then the thumb closes over it until it
	touches. Returns {"close": share, "move": world move}."""
	grip = holder.matrix_world
	axis = (grip.to_3x3() @ Vector((0, 0, 1))).normalized()
	ex = (grip.to_3x3() @ Vector((1, 0, 0))).normalized()
	ey = (grip.to_3x3() @ Vector((0, 1, 0))).normalized()
	at = grip.translation + axis * float(holder["grip"])
	held = [c for c in holder.children if c.name.startswith("Held_")][0]
	prof = radius_profile(held, axis, at)
	r = max(v for k, v in prof.items() if abs(k) <= 4) + SKIN_GAP

	def ring_at(t: float) -> tuple:
		_pose_fingers(arm, hand, GRIP_FINGERS, open_pose, closed_pose, t)
		pts = [p for p in hand_skin(arm, hand) if abs((p - at).dot(axis)) < 0.045]
		flat = [Vector(((p - at).dot(ex), (p - at).dot(ey), 0.0)) for p in pts]
		return _ring(flat)

	lo, hi = 0.0, 1.0
	found = None
	for _ in range(7):
		mid = (lo + hi) * 0.5
		rad, c = ring_at(mid)
		if rad >= r:
			lo, found = mid, c
		else:
			hi = mid
	if found is None:
		lo = 0.0
		found = ring_at(0.0)[1]
	_pose_fingers(arm, hand, GRIP_FINGERS, open_pose, closed_pose, lo)
	move = ex * found.x + ey * found.y
	world = holder.matrix_world.copy()
	world.translation += move
	holder.matrix_world = world
	bpy.context.view_layer.update()
	# The thumb closes over the handle until it touches.
	at = at + move
	thumb = sorted([b for b in arm.pose.bones if b.name.startswith("Thumb") and b.name.endswith("." + hand) and b.name[5] != "4"], key=lambda b: b.name)
	tlo, thi = 0.0, 1.6
	for _ in range(8):
		mid = (tlo + thi) * 0.5
		_pose_fingers(arm, hand, ["Thumb"], open_pose, closed_pose, mid)
		skin = _skin_by_bone(arm, hand)
		pts = [p for n in [b.name for b in thumb] + ["Thumb4." + hand] for p in skin.get(n, [])]
		if _sink(pts, axis, at, prof) > 0.0:
			thi = mid
		else:
			tlo = mid
	_pose_fingers(arm, hand, ["Thumb"], open_pose, closed_pose, min(tlo, 1.0))
	return {"close": round(lo, 3), "thumb": round(tlo, 3), "move_cm": [round(v * 100, 1) for v in move]}


## How far a finger's bone line stays off a handle's surface: about half a
## finger's thickness, so the skin rests on the handle.
FINGER_HALF = 0.008
## How far the knuckles' bone line sits behind the palm's skin.
PALM_DEPTH = 0.014


def _chain_points(arm, bones: list) -> list:
	"""Points along a finger from its first joint to its tip (world)."""
	pts = []
	for b in bones:
		m = arm.matrix_world @ b.matrix
		head = m.translation
		tail = arm.matrix_world @ b.tail
		for i in range(1, 5):
			pts.append(head.lerp(tail, i / 4.0))
	return pts


def _turn_toward(b, closed_q, open_q, t: float) -> None:
	from mathutils import Quaternion
	if open_q.dot(closed_q) < 0.0:
		closed_q = closed_q.copy()
		closed_q.negate()
	step = open_q.rotation_difference(closed_q)
	q = open_q if step.angle < 1e-5 else Quaternion(step.axis, step.angle * t) @ open_q
	b.rotation_mode = "QUATERNION"
	b.rotation_quaternion = q


def wrap_grip(arm, holder, hand: str, closed_pose: dict) -> dict:
	"""Seats the handle in the palm and wraps the fingers round it.

	The handle keeps its direction (along the knuckles, out of the thumb
	side) and is moved to rest against the palm: its middle the handle's
	radius plus the palm's depth in from the middle knuckle, toward where the
	closed fist's fingers ring. Then each finger, joint by joint from the
	palm, turns (along the way the fist closes it, from straight) until the
	rest of the finger would come within `FINGER_HALF` of the handle's
	surface; the thumb likewise. Returns the shares and the move."""
	from mathutils import Quaternion
	grip = holder.matrix_world
	axis = (grip.to_3x3() @ Vector((0, 0, 1))).normalized()
	at = grip.translation + axis * float(holder["grip"])
	held = [c for c in holder.children if c.name.startswith("Held_")][0]
	prof = radius_profile(held, axis, at)
	r = max(v for k, v in prof.items() if abs(k) <= 4)
	fingers = {f: sorted([b for b in arm.pose.bones if b.name.startswith(f) and b.name.endswith("." + hand)
			and b.name[len(f)] in "123"], key=lambda b: b.name) for f in FINGERS}
	# Where the closed fist rings, to know which way the palm faces.
	for f, bones in fingers.items():
		for b in bones:
			b.rotation_mode = "QUATERNION"
			b.rotation_quaternion = closed_pose[b.name].to_quaternion()
	bpy.context.view_layer.update()
	knuckle = (arm.matrix_world @ arm.pose.bones["Middle1." + hand].matrix).translation
	ring = Vector()
	for f in GRIP_FINGERS:
		ring += (arm.matrix_world @ arm.pose.bones[f + "2." + hand].matrix).translation
	ring /= 4.0
	toward = (ring - knuckle)
	toward = (toward - axis * toward.dot(axis)).normalized()
	centre = knuckle + toward * (r + PALM_DEPTH)
	# Keep the fist where it was along the handle; move it across.
	move = (centre - at) - axis * (centre - at).dot(axis)
	world = holder.matrix_world.copy()
	world.translation += move
	holder.matrix_world = world
	bpy.context.view_layer.update()
	at = at + move
	keep = r + FINGER_HALF
	shares = {}
	identity = Quaternion()
	for f, bones in fingers.items():
		if f == "Thumb":
			continue
		for b in bones:
			b.rotation_quaternion = identity
		bpy.context.view_layer.update()
		for k, b in enumerate(bones):
			closed_q = closed_pose[b.name].to_quaternion()
			rest = bones[k:]
			lo, hi = 0.0, 2.0
			for _ in range(10):
				mid = (lo + hi) * 0.5
				_turn_toward(b, closed_q, identity, mid)
				bpy.context.view_layer.update()
				pts = _chain_points(arm, rest)
				near = min(((p - at) - axis * (p - at).dot(axis)).length for p in pts)
				if near < keep:
					hi = mid
				else:
					lo = mid
			_turn_toward(b, closed_q, identity, lo)
			bpy.context.view_layer.update()
			shares[b.name] = round(lo, 2)
	# The thumb closes as the fist closes it, over the fingers, only as far
	# as the handle lets its two outer joints come (its root lies in the
	# palm, beside the handle, so it is not measured).
	thumb = fingers["Thumb"]
	lo, hi = 0.0, 1.0
	for _ in range(10):
		mid = (lo + hi) * 0.5
		for b in thumb:
			_turn_toward(b, closed_pose[b.name].to_quaternion(), identity, mid)
		bpy.context.view_layer.update()
		pts = _chain_points(arm, thumb[1:])
		near = min(((p - at) - axis * (p - at).dot(axis)).length for p in pts)
		if near < keep:
			hi = mid
		else:
			lo = mid
	if hi == 1.0 and lo > 0.99:
		lo = 1.0
	for b in thumb:
		_turn_toward(b, closed_pose[b.name].to_quaternion(), identity, lo)
		shares[b.name] = round(lo, 2)
	bpy.context.view_layer.update()
	return {"handle_radius_cm": round(r * 100, 1), "move_cm": [round(v * 100, 1) for v in move], "shares": shares}
