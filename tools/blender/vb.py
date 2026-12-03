"""Shared helpers for Verge's Blender tools (run headless through the `bpy` module).

Every tool here loads the game's own body (`assets/characters/humans/body_*.glb`),
so whatever is keyed or rendered fits the skeleton the game ships: the bones
named as the game names them (`Wrist.R`, `Chest`, ...), the clips under the
names `Look.HUMAN_ANIMS` asks for. Blender's frame of the body: it faces -Y,
its left is +X, up is +Z. Clips run at `FPS`.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FPS = 30
BODIES = {
	"m": "assets/characters/humans/body_m.glb",
	"f": "assets/characters/humans/body_f.glb",
	"rm": "assets/characters/humans/body_rm.glb",
	"rf": "assets/characters/humans/body_rf.glb",
}
## The hairstyle kept showing on each body (the files carry them all).
HAIR = {"m": "Hair_Buzzed", "f": "Hair_Buns", "rm": "Hair_Buzzed", "rf": "Hair_Buns"}
## Melee models as `Look.MELEE_MODELS` holds them: file, length in metres, and
## how far up from the pommel the hand grips it.
WEAPONS = {
	"sword": ("assets/weapons/Sword.glb", 1.0, 0.11),
	"katana": ("assets/weapons/Katana.glb", 1.2, 0.14),
	"axe": ("assets/weapons/Axe.glb", 0.85, 0.12),
	"hammer": ("assets/weapons/Hammer.glb", 1.15, 0.3),
	"knife": ("assets/weapons/Knife.glb", 0.5, 0.1),
}


def args() -> dict:
	"""The script's own arguments (after `--`) as a dict: `--key value` pairs,
	a bare `--flag` as True."""
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out: dict = {}
	i = 0
	while i < len(argv):
		key = argv[i].lstrip("-")
		if i + 1 < len(argv) and not argv[i + 1].startswith("--"):
			out[key] = argv[i + 1]
			i += 2
		else:
			out[key] = True
			i += 1
	return out


def fresh() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.scene.render.fps = FPS


def load_body(kind: str = "m") -> bpy.types.Object:
	"""Imports a game body with all its clips and returns its armature.
	Hair other than `HAIR[kind]` and stray helpers are hidden."""
	bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, BODIES[kind]))
	arm = None
	for o in list(bpy.data.objects):
		if o.type == "ARMATURE":
			arm = o
		elif o.type == "MESH" and (o.name.startswith("Hair_") and o.name != HAIR[kind] or o.parent is None):
			o.hide_render = True
			o.hide_viewport = True
	assert arm is not None, "no armature in " + BODIES[kind]
	if arm.animation_data is None:
		arm.animation_data_create()
	return arm


def play(arm: bpy.types.Object, clip: str) -> tuple:
	"""Puts `clip` on the armature and the scene's range on it; returns
	(first, last) frame."""
	action = bpy.data.actions[clip]
	arm.animation_data.action = action
	if hasattr(arm.animation_data, "action_slot") and action.slots:
		arm.animation_data.action_slot = action.slots[0]
	first, last = (int(round(f)) for f in action.frame_range)
	scene = bpy.context.scene
	scene.frame_start, scene.frame_end = first, last
	scene.frame_set(first)
	return first, last


def bone_world(arm: bpy.types.Object, bone: str) -> Matrix:
	return arm.matrix_world @ arm.pose.bones[bone].matrix


## Slices a weapon is measured in along its length, to find a blade's guard
## or a haft's head.
STATIONS = 20
## Weapons with a guard to close the fist under.
BLADES = ("sword", "katana", "knife")
## From the middle of a closed fist to the edge of the index finger along the
## grip (the fist is about 9 cm across the knuckles).
FIST_HALF = 0.05


def hold(arm: bpy.types.Object, weapon: str, hand: str = "R", as_game=None) -> bpy.types.Object:
	"""Puts a melee model in the hand: a blade's fist closed just under its
	guard (found from the model's shape), a haft's at `WEAPONS`' grip up from
	the butt, the blade out of
	the thumb side along the line from the little finger's knuckle to the
	index finger's. Placed from the pose of the current frame and then
	parented to the wrist, so it follows the hand from there.

	`as_game` (an entry of `tools/blender/game_grips.gd`'s file) holds a
	model exactly the way `Look._melee_model` does instead: placed about the
	handle's line as the game places it, the hand `grip` metres up it."""
	if as_game is not None:
		path, length, grip = as_game["glb"], as_game["length"], as_game["grip"]
	else:
		path, length, grip = WEAPONS[weapon]
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, path))
	parts = [o for o in bpy.data.objects if o not in before]
	meshes = [o for o in parts if o.type == "MESH"]
	bpy.context.view_layer.update()
	# The model's long axis and its two ends, in world space after import.
	pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
	spans = [max(p[a] for p in pts) - min(p[a] for p in pts) for a in range(3)]
	axis = 2 if as_game is not None else spans.index(max(spans))
	lo = min(p[axis] for p in pts)
	hi = max(p[axis] for p in pts)
	root = bpy.data.objects.new("Held_" + weapon, None)
	bpy.context.scene.collection.objects.link(root)
	for o in parts:
		if o.parent is None:
			o.parent = root
	if as_game is not None:
		# Written by the game already placed: its foot at the origin, the
		# handle up its line (Blender's import turns Godot's y up to z).
		return _hang(arm, root, Matrix.Identity(4), grip, hand, weapon)
	scale = length / (hi - lo)
	# The model's width along its length, in `STATIONS` slices from `lo`.
	others = [a for a in range(3) if a != axis]
	widths = []
	for i in range(STATIONS):
		a0 = lo + (hi - lo) * i / STATIONS
		a1 = lo + (hi - lo) * (i + 1) / STATIONS
		near = [p for p in pts if a0 <= p[axis] <= a1]
		widths.append(max(max(p[k] for p in near) - min(p[k] for p in near) for k in others) if near else 0.0)
	widest = widths.index(max(widths))
	if as_game is not None:
		pommel_hi = False
	elif weapon in BLADES:
		# A blade's widest slice is its guard, and the pommel is the end
		# nearer it; the fist closes just under the guard, its index finger
		# against it (Caleb saw the fist at the foot of the hilt).
		pommel_hi = widest >= STATIONS / 2
		from_pommel = list(reversed(widths)) if pommel_hi else widths
		guard = (STATIONS - 1 - widest) if pommel_hi else widest
		# Down to the guard's pommel side: the first slice still nearly as
		# wide as it.
		while guard > 0 and from_pommel[guard - 1] > from_pommel[guard] * 0.85:
			guard -= 1
		grip = guard * length / STATIONS - FIST_HALF
	else:
		# A hafted weapon's widest slice is its head, at the far end.
		pommel_hi = widest < STATIONS / 2
	pommel = hi if pommel_hi else lo
	# Turn the model so its length runs along +Z from the pommel at the origin.
	along = Vector([1.0 if a == axis else 0.0 for a in range(3)]) * (-1.0 if pommel_hi else 1.0)
	turn = along.rotation_difference(Vector((0, 0, 1))).to_matrix().to_4x4()
	offset = Matrix.Translation(-Vector([pommel if a == axis else 0.0 for a in range(3)]))
	if weapon in BLADES:
		# Turn the blade about its length so its width (the line from edge
		# to edge) runs along the fist's knuckle line (the grip frame's Y):
		# a cut then leads with the edge, never the flat (Caleb saw it hit
		# flat-on).
		placed = [turn @ offset @ p for p in pts]
		top = max(q.z for q in placed)
		blade = [q for q in placed if q.z > top * 0.45]
		mx = sum(q.x for q in blade) / len(blade)
		my = sum(q.y for q in blade) / len(blade)
		sxx = sum((q.x - mx) ** 2 for q in blade)
		syy = sum((q.y - my) ** 2 for q in blade)
		sxy = sum((q.x - mx) * (q.y - my) for q in blade)
		wide = 0.5 * math.atan2(2.0 * sxy, sxx - syy)
		turn = Matrix.Rotation(math.pi * 0.5 - wide, 4, "Z") @ turn
	root.matrix_world = Matrix.Scale(scale, 4) @ turn @ offset
	bpy.context.view_layer.update()
	return _hang(arm, root, Matrix.Scale(scale, 4) @ turn @ offset, grip, hand, weapon)


## How far the handle leans across the palm toward the fingers (degrees):
## a real grip runs the handle diagonally from the index finger's knuckle
## to the heel of the hand, so the blade leaves the fist angled forward of
## the forearm rather than square to it, and a straight wrist already
## points it out ahead (Caleb saw wrists bent 90 degrees to aim the blade).
GRIP_TILT = 40.0


def grip_frame(arm: bpy.types.Object, hand: str = "R") -> Matrix:
	"""The closed fist's grip frame (world): Z the handle's line out of the
	thumb side, Y the knuckles' way (where the edge faces), at the grip
	point in the fist."""
	s = "." + hand
	idx = bone_world(arm, "Index1" + s).translation
	pin = bone_world(arm, "Pinky1" + s).translation
	mid = bone_world(arm, "Middle2" + s).translation
	wrist = bone_world(arm, "Wrist" + s).translation
	across = (idx - pin).normalized()
	palm = (mid - wrist).normalized()
	side = palm.cross(across).normalized()
	knuckles = across.cross(side).normalized()
	t = math.radians(GRIP_TILT)
	up = (across * math.cos(t) + knuckles * math.sin(t)).normalized()
	fwd = up.cross(side).normalized()
	frame = Matrix((side, fwd, up)).transposed().to_4x4()
	frame.translation = ((idx + pin) * 0.5).lerp(mid, 0.6)
	return frame


def _hang(arm, root, placed: Matrix, grip: float, hand: str, weapon: str) -> bpy.types.Object:
	"""Puts the holder (its +Z the handle, the pommel at its origin, `root`
	at `placed` in it) at the fist, `grip` metres up the handle."""
	# Where it goes: the fist's grip point and the thumb-side axis.
	frame = grip_frame(arm, hand)
	up = frame.col[2].to_3d()
	frame.translation = frame.translation - up * (grip * 1.0)
	holder = bpy.data.objects.new("Grip_" + weapon, None)
	holder["grip"] = grip
	bpy.context.scene.collection.objects.link(holder)
	holder.matrix_world = frame
	root.parent = holder
	root.matrix_parent_inverse = Matrix.Identity(4)
	root.matrix_basis = placed
	# Hang the holder on the wrist bone, keeping where it is now.
	world = holder.matrix_world.copy()
	holder.parent = arm
	holder.parent_type = "BONE"
	holder.parent_bone = "Wrist." + hand
	bpy.context.view_layer.update()
	holder.matrix_world = world
	return holder


def stage(ground: bool = True) -> None:
	"""A plain grey studio: sky light, a key sun, a fill and a ground plane."""
	scene = bpy.context.scene
	world = bpy.data.worlds.new("World")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.45, 0.5, 1)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
	scene.world = world
	for name, energy, rot in (("Key", 3.5, (0.75, 0.15, -0.6)), ("Fill", 1.0, (1.1, -0.2, 2.4))):
		light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
		light.data.energy = energy
		light.rotation_euler = rot
		scene.collection.objects.link(light)
	if ground:
		bpy.ops.mesh.primitive_plane_add(size=40)
		plane = bpy.context.active_object
		mat = bpy.data.materials.new("Ground")
		mat.diffuse_color = (0.3, 0.3, 0.32, 1)
		mat.use_nodes = True
		mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.25, 0.26, 0.28, 1)
		plane.data.materials.append(mat)
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 12
	scene.cycles.use_denoising = True
	scene.render.film_transparent = False
	scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"


def camera(name: str = "Cam", lens: float = 50.0) -> bpy.types.Object:
	cam = bpy.data.objects.new(name, bpy.data.cameras.new(name))
	cam.data.lens = lens
	cam.data.clip_start = 0.03
	bpy.context.scene.collection.objects.link(cam)
	bpy.context.scene.camera = cam
	return cam


def aim(cam: bpy.types.Object, at: Vector, target: Vector) -> None:
	cam.location = at
	cam.rotation_euler = (target - at).to_track_quat("-Z", "Y").to_euler()


## Views: where the camera stands for each, against the body standing at the
## origin facing -Y. "eyes" is placed every frame where the game's
## first-person camera is (`ActorSkin.eye_point`): `EYE_UP` over the head
## bone and `EYE_AHEAD` in front of it along the aim, looking straight ahead,
## with the game's view (`PlayerController.base_fov`, 80 degrees tall).
VIEWS = {
	"side": (Vector((-3.6, -0.6, 1.1)), Vector((0, -0.3, 1.0)), 50.0),
	"front": (Vector((0.5, -3.8, 1.3)), Vector((0, -0.3, 1.0)), 50.0),
	"back": (Vector((0.9, 3.0, 1.75)), Vector((0, -0.6, 1.25)), 40.0),
	# Close on the weapon hand from ahead and to its side, to judge a blade's
	# turn in the hand.
	"close": (Vector((-1.2, -1.9, 1.6)), Vector((-0.05, -0.3, 1.35)), 35.0),
	"eyes": (None, None, 20.0),
}


## Meshes the first-person view hides, as the game does (the head and hair
## would fill the camera).
FIRST_PERSON_HIDDEN = ("PartHead", "Hair_")


EYE_UP = 0.08
EYE_AHEAD = 0.12
EYE_FOV = 80.0


def eye_point(arm: bpy.types.Object) -> Vector:
	return bone_world(arm, "Head").translation + Vector((0, -EYE_AHEAD, EYE_UP))


def place_view(cam: bpy.types.Object, view: str, arm: bpy.types.Object) -> None:
	at, target, lens = VIEWS[view]
	for o in arm.children:
		if o.type == "MESH" and o.name.startswith(FIRST_PERSON_HIDDEN):
			o.hide_render = view == "eyes" or (o.name.startswith("Hair_") and o.hide_viewport)
	cam.data.sensor_fit = "AUTO"
	cam.data.lens = lens
	if view == "eyes":
		cam.data.sensor_fit = "VERTICAL"
		cam.data.angle = math.radians(EYE_FOV)
		eye = eye_point(arm)
		aim(cam, eye, eye + Vector((0, -1, 0)))
	else:
		aim(cam, at, target)


def render_frames(arm: bpy.types.Object, views: list, out_dir: str, step: int = 2, size: int = 360, first=None, last=None) -> dict:
	"""Renders the current clip every `step` frames from each view; returns
	view -> list of image paths."""
	os.makedirs(out_dir, exist_ok=True)
	scene = bpy.context.scene
	scene.render.resolution_x = size
	scene.render.resolution_y = size
	cam = scene.camera or camera()
	first = scene.frame_start if first is None else first
	last = scene.frame_end if last is None else last
	shots: dict = {v: [] for v in views}
	for frame in range(first, last + 1, step):
		scene.frame_set(frame)
		for view in views:
			place_view(cam, view, arm)
			path = os.path.join(out_dir, "%s_%04d.png" % (view, frame))
			scene.render.filepath = path
			bpy.ops.render.render(write_still=True)
			shots[view].append(path)
	return shots


def sheet_and_gif(shots: dict, out_base: str, label: str, fps: float) -> None:
	"""Packs each view's frames side by side into one GIF (views across), and
	a contact sheet of every frame (views down, time across)."""
	from PIL import Image, ImageDraw
	views = list(shots.keys())
	frames = len(shots[views[0]])
	tile = Image.open(shots[views[0]][0]).size
	gif = []
	for i in range(frames):
		row = Image.new("RGB", (tile[0] * len(views), tile[1] + 18), (20, 20, 22))
		for j, v in enumerate(views):
			row.paste(Image.open(shots[v][i]).convert("RGB"), (j * tile[0], 18))
		ImageDraw.Draw(row).text((6, 3), "%s  %s  frame %d/%d" % (label, "  ".join(views), i + 1, frames), fill=(230, 230, 230))
		gif.append(row)
	gif[0].save(out_base + ".gif", save_all=True, append_images=gif[1:], duration=int(1000 / fps), loop=0)
	cols = min(frames, 12)
	small = (tile[0] // 2, tile[1] // 2)
	rows_per_view = (frames + cols - 1) // cols
	sheet = Image.new("RGB", (small[0] * cols, small[1] * rows_per_view * len(views) + 18), (20, 20, 22))
	for j, v in enumerate(views):
		for i, p in enumerate(shots[v]):
			im = Image.open(p).convert("RGB").resize(small)
			sheet.paste(im, ((i % cols) * small[0], 18 + (j * rows_per_view + i // cols) * small[1]))
	ImageDraw.Draw(sheet).text((6, 3), label, fill=(230, 230, 230))
	sheet.save(out_base + "_sheet.png")
