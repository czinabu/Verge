"""The wildlife's attacks, keyed on the walking skeleton every beast wears:
what the beast does with its body when it strikes, so a player can read it
coming and parry it (CLAUDE.md: every melee attack keeps a visible windup).

  tools/blender/run.sh tools/blender/creatures/attacks.py -- --export assets/characters/creatures/creature_attacks.glb
  tools/blender/run.sh tools/blender/creatures/attacks.py -- --render /tmp/attacks --only Stalker_Claw

Every clip starts from the beast's idle and keeps its marks as the people's
melee clips do (frames at 30 a second, `<file>.marks.json`): "lead" ends the
windup (the coil the player reads), "hit" is the blow, "follow_end" the end
of the follow-through, "ready" back at rest. The game lays the windup over
the melee's own windup and the strike over its swing
(`ActorSkin._show_creature_attack`), so the blow lands on the hit mark
whatever the beast's timing.

A pose is written as turns of the trunk's bones about their own joints, in
the beast's frame (-Y ahead, +X its left, +Z up), and the body moved: the
feet stay planted by IK on the clip's own foot marks, so a lunge stretches
the legs and a rear-up folds them.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ckit  # noqa: E402

FPS = 30
## The pitches below are written large and taken at this share: each bone
## turns on the one before, so they add up down the neck, and the skull
## sits a metre ahead of the head's joint.
TURN = 0.45
TRUNK = ["Body", "Torso", "Chest", "Neck", "Head"]

## clip -> (kind shown in its renders, marks, keys). A key is
## (frame, {"move": (x, y, z) metres for a beast 1.6 m tall, bone: pitch
## degrees (+ drops the nose), "<bone>_roll": degrees, "step": metres the
## front foot steps ahead}).
CLIPS = {
	# The stalkers rear back with their claws up and the jaw high, then
	# lunge and rake down.
	"Stalker_Claw": ("stalker", {"lead": 12, "hit": 16, "follow_end": 22, "ready": 34}, [
		(0, {}),
		(12, {"move": (0, 0.14, -0.06), "Torso": -22, "Chest": -14, "Neck": -8, "Head": -14}),
		(16, {"move": (0, -0.34, -0.1), "Torso": 16, "Chest": 20, "Neck": 6, "Head": 16, "step": 0.18}),
		(22, {"move": (0, -0.3, -0.08), "Torso": 10, "Chest": 12, "Head": 8, "step": 0.18}),
		(34, {}),
	]),
	# The shellback drops its head and backs up under its shell, then rams.
	"Shellback_Ram": ("shellback", {"lead": 14, "hit": 18, "follow_end": 25, "ready": 38}, [
		(0, {}),
		(14, {"move": (0, 0.18, -0.1), "Torso": 10, "Neck": 14, "Head": 10}),
		(18, {"move": (0, -0.38, -0.04), "Torso": -4, "Neck": -6, "Head": -10, "step": 0.2}),
		(25, {"move": (0, -0.32, -0.02), "Torso": -2, "Head": -4, "step": 0.2}),
		(38, {}),
	]),
	# The lurker draws its head back low and to one side, then snaps up
	# and forward, its jaws gaping.
	"Lurker_Snap": ("lurker", {"lead": 10, "hit": 13, "follow_end": 19, "ready": 30}, [
		(0, {}),
		(10, {"move": (0, 0.22, -0.06), "Torso": 6, "Neck": -12, "Head": -18, "Neck_roll": 10}),
		(13, {"move": (0, -0.46, 0.04), "Torso": -6, "Neck": 8, "Head": 12, "step": 0.22}),
		(19, {"move": (0, -0.4, 0.0), "Neck": 4, "Head": 8, "step": 0.22}),
		(30, {}),
	]),
	# The bloater swells up and leans back, then throws its sac forward and
	# down.
	"Bloater_Slap": ("bloater", {"lead": 16, "hit": 20, "follow_end": 27, "ready": 40}, [
		(0, {}),
		(16, {"move": (0, 0.12, 0.1), "Torso": -12, "Chest": -16, "Head": -10}),
		(20, {"move": (0, -0.3, -0.14), "Torso": 14, "Chest": 24, "Head": 14, "step": 0.15}),
		(27, {"move": (0, -0.26, -0.1), "Torso": 8, "Chest": 14, "Head": 6, "step": 0.15}),
		(40, {}),
	]),
	# The keeper rears up tall, both hooks high, and brings them down.
	"Keeper_Hooks": ("stalker", {"lead": 15, "hit": 19, "follow_end": 26, "ready": 40}, [
		(0, {}),
		(15, {"move": (0, 0.16, 0.04), "Torso": -30, "Chest": -20, "Neck": -6, "Head": -10}),
		(19, {"move": (0, -0.3, -0.12), "Torso": 18, "Chest": 26, "Neck": 6, "Head": 12, "step": 0.16}),
		(26, {"move": (0, -0.26, -0.1), "Torso": 12, "Chest": 16, "Head": 6, "step": 0.16}),
		(40, {}),
	]),
}


def _turn(arm, pb, pitch: float, roll: float = 0.0) -> None:
	"""Turns a bone about its own joint: pitch about the beast's across
	axis (+ drops the nose), roll about its up axis."""
	head = pb.head.copy()  # armature space
	spin = Matrix.Rotation(math.radians(pitch), 4, "X") @ Matrix.Rotation(math.radians(roll), 4, "Z")
	pb.matrix = Matrix.Translation(head) @ spin @ Matrix.Translation(-head) @ pb.matrix
	bpy.context.view_layer.update()


def build_clip(arm, idle: dict, name: str, keys: list, scale: float, feet: dict) -> bpy.types.Action:
	action = bpy.data.actions.new(name)
	arm.animation_data.action = action
	for frame, pose in keys:
		for pb in arm.pose.bones:
			pb.matrix_basis = idle[pb.name]
		bpy.context.view_layer.update()
		move = Vector(pose.get("move", (0, 0, 0))) / scale
		body = arm.pose.bones["Body"]
		# Moved in the armature's own frame: the beast's frame scaled.
		m = body.matrix.copy()
		m.translation += move * 1.0
		body.matrix = m
		bpy.context.view_layer.update()
		for bone in TRUNK:
			if bone in pose or bone + "_roll" in pose:
				_turn(arm, arm.pose.bones[bone], pose.get(bone, 0.0) * TURN, pose.get(bone + "_roll", 0.0) * TURN)
		for pb in arm.pose.bones:
			pb.keyframe_insert("location", frame=frame)
			pb.keyframe_insert("rotation_quaternion", frame=frame)
		# The feet: planted, the left one stepping ahead with the blow.
		step = pose.get("step", 0.0)
		for side, (target, rest) in feet.items():
			target.location = rest + (Vector((0, -step, 0)) if side == "L" else Vector())
			target.keyframe_insert("location", frame=frame)
	return action


def setup_ik(arm) -> dict:
	"""IK on each leg (the shank and foot bones to the hip) at an empty set
	where the idle has the foot; returns side -> (empty, rest place) in the
	armature's frame."""
	feet = {}
	for side in ("L", "R"):
		pb = arm.pose.bones["LowerLeg." + side]
		target = bpy.data.objects.new("Foot" + side, None)
		bpy.context.scene.collection.objects.link(target)
		target.parent = arm
		rest = pb.tail.copy()
		target.location = rest
		pole = bpy.data.objects.new("Pole" + side, None)
		bpy.context.scene.collection.objects.link(pole)
		pole.parent = arm
		pole.location = arm.pose.bones["PoleTarget." + side].head.copy()
		c = pb.constraints.new("IK")
		c.target = target
		c.pole_target = pole
		c.pole_angle = math.radians(-90)
		c.chain_count = 3
		feet[side] = (target, rest)
	return feet


def bake(arm, action: bpy.types.Action, last: int) -> bpy.types.Action:
	arm.animation_data.action = action
	bpy.context.view_layer.objects.active = arm
	arm.select_set(True)
	bpy.ops.object.mode_set(mode="POSE")
	bpy.ops.pose.select_all(action="SELECT")
	bpy.ops.nla.bake(frame_start=0, frame_end=last, only_selected=False, visual_keying=True,
			clear_constraints=False, use_current_action=True, bake_types={"POSE"})
	bpy.ops.object.mode_set(mode="OBJECT")
	return arm.animation_data.action


def main():
	a = ckit.args()
	only = [c for c in a.get("only", ",".join(CLIPS)).split(",") if c]
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.scene.render.fps = FPS
	arm, j = ckit.skeleton(1.6)
	scale = arm.scale.x
	arm.animation_data_create()
	arm.animation_data.action = bpy.data.actions["Idle"]
	bpy.context.scene.frame_set(0)
	idle = {pb.name: pb.matrix_basis.copy() for pb in arm.pose.bones}
	feet = setup_ik(arm)
	made = {}
	marks = {}
	for name in only:
		kind, m, keys = CLIPS[name]
		action = build_clip(arm, idle, name, keys, scale, feet)
		baked = bake(arm, action, m["ready"])
		baked.name = name
		made[name] = baked
		marks[name] = m
		print("keyed", name, flush=True)
	for side in ("L", "R"):
		pb = arm.pose.bones["LowerLeg." + side]
		for c in list(pb.constraints):
			pb.constraints.remove(c)
	for o in [o for o in bpy.data.objects if o.type == "EMPTY"]:
		bpy.data.objects.remove(o)
	if a.get("render"):
		render(arm, j, made, marks, a["render"])
	if a.get("export"):
		export(arm, made, marks, a["export"])


def render(arm, j, made, marks, out):
	"""Each clip on its beast's sculpt: a GIF from the side and three
	quarters, and a sheet of the marks."""
	import importlib
	from PIL import Image, ImageDraw
	from draft import KINDS, materials
	os.makedirs(out, exist_ok=True)
	ckit.studio(samples=12)
	for name, action in made.items():
		kind = CLIPS[name][0]
		mod, height, glow, back, belly = KINDS[kind]
		for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Plane"]:
			bpy.data.objects.remove(o)
		mats = materials(kind, "scaled", glow, back, belly)
		parts = importlib.import_module(mod).build(j, kind, mats)  # the clips are keyed at 1.6 m
		for p in parts:
			ckit.bind(p, arm)
		arm.animation_data.action = action
		m = marks[name]
		frames = []
		for f in range(0, m["ready"] + 1, 2):
			bpy.context.scene.frame_set(f)
			row = []
			for view, at in (("side", (-4.2, -0.6, 1.2)), ("quarter", (-2.8, -3.4, 1.6))):
				path = os.path.join(out, "%s_%s_%03d.png" % (name, view, f))
				ckit.shoot(path, at, (0, -0.6, 0.8), 40, (480, 300))
				row.append(Image.open(path).convert("RGB"))
			img = Image.new("RGB", (960, 300))
			img.paste(row[0], (0, 0))
			img.paste(row[1], (480, 0))
			d = ImageDraw.Draw(img)
			phase = "windup" if f < m["lead"] else ("strike" if f <= m["hit"] else ("follow" if f <= m["follow_end"] else "recover"))
			d.text((10, 10), "%s  frame %d  %s" % (name, f, phase), fill=(255, 255, 255))
			frames.append(img)
		frames[0].save(os.path.join(out, name + ".gif"), save_all=True, append_images=frames[1:], duration=66, loop=0)
		print("rendered", name, flush=True)


def export(arm, made, marks, path):
	"""The clips alone on the skeleton (no mesh), the skeleton put back as
	Leela.glb has it, and the marks beside them."""
	shipped = arm["as_shipped"]
	arm.matrix_world = Matrix([shipped[0:4], shipped[4:8], shipped[8:12], shipped[12:16]])
	for action in list(bpy.data.actions):
		if action.name not in made:
			bpy.data.actions.remove(action)
	arm.animation_data.action = None
	for track in list(arm.animation_data.nla_tracks):
		arm.animation_data.nla_tracks.remove(track)
	for name, action in made.items():
		track = arm.animation_data.nla_tracks.new()
		track.name = name
		track.strips.new(name, 0, action)
	os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
	bpy.ops.object.select_all(action="DESELECT")
	arm.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
			export_animation_mode="NLA_TRACKS", export_skins=True, export_morph=False)
	with open(os.path.splitext(path)[0] + ".marks.json", "w") as f:
		json.dump({"fps": FPS, "clips": marks}, f, indent="\t")
	print("wrote", path, flush=True)


if __name__ == "__main__":
	main()
