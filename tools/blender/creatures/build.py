"""Builds the wildlife the game draws: each beast sculpted (`stalker.py`,
`shellback.py`, ...), its hide thinned to what the game can afford and baked
from the sculpt (colour, relief, roughness and the lit freckles), its hard
parts (teeth, claws, spines, eyes) joined on, and written as one skinned
mesh on the walking skeleton.

  tools/blender/run.sh tools/blender/creatures/build.py -- --kinds stalker,feral --export assets/characters/creatures [--render /tmp/c]

Each `<look>.glb` holds the skeleton (`Leela.glb`'s, as it is) and one mesh
skinned to it with a surface a material: "Hide" (baked maps), "Bone",
"Glow" (lit in the world's glow), and the kind's own ("Shell", "Soft",
"Moss", "Cap", "Fin", "Ice"). The game hangs that mesh on the skeleton of
the skin it already plays (`ActorSkin._wear_creature_model`), so every clip
it drives the body with is the one it had.
"""
import importlib
import math
import os
import sys
import time

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ckit  # noqa: E402
from draft import KINDS, materials  # noqa: E402

## look (the skin's name in Look.SKINS) -> kind, triangles of the hide,
## texture size.
LOOKS = {
	"marsh_stalker": ("stalker", 7000, 1024),
	"broodling": ("broodling", 3500, 512),
	"feral": ("feral", 7000, 1024),
	"shellback": ("shellback", 9000, 1024),
	"bloater": ("bloater", 7000, 1024),
	"lurker": ("lurker", 7000, 1024),
	"brood_keeper": ("keeper", 9000, 1024),
	"brood_mother": ("brood_mother", 12000, 2048),
	"shellback_elder": ("elder", 12000, 2048),
	"grey_matriarch": ("matriarch", 12000, 2048),
	"drowned_lurker": ("drowned", 10000, 2048),
}
## look -> degrees a texture island may bend through, where the usual 60
## folds one over itself (a pale patch in the bake).
UNWRAP = {"grey_matriarch": 45}


def _select(objs, active):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = active


def thin(high, tris: int):
	"""A copy of the sculpt cut down to about `tris` triangles, weights kept."""
	low = high.copy()
	low.data = high.data.copy()
	low.name = high.name + "_low"
	bpy.context.scene.collection.objects.link(low)
	have = len(low.data.polygons)
	dec = low.modifiers.new("thin", "DECIMATE")
	dec.ratio = min(1.0, tris / max(have, 1))
	_select([low], low)
	bpy.ops.object.modifier_apply(modifier="thin")
	return low


def unwrap(obj, bend=60, margin=0.004):
	_select([obj], obj)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(bend), island_margin=margin)
	bpy.ops.uv.pack_islands(rotate=True, margin=margin)
	bpy.ops.object.mode_set(mode="OBJECT")


def bake(high, low, size: int, out_dir: str, name: str) -> dict:
	"""Bakes the sculpt's hide onto the thinned copy; returns pass -> image."""
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 4
	bake_set = scene.render.bake
	bake_set.use_selected_to_active = True
	bake_set.cage_extrusion = 0.015
	bake_set.max_ray_distance = 0.04
	bake_set.margin = 8
	mat = bpy.data.materials.new(name + "_baked")
	mat.use_nodes = True
	low.data.materials.clear()
	low.data.materials.append(mat)
	nt = mat.node_tree
	node = nt.nodes.new("ShaderNodeTexImage")
	nt.nodes.active = node
	images = {}
	for kind, colorspace in (("DIFFUSE", "sRGB"), ("NORMAL", "Non-Color"), ("ROUGHNESS", "Non-Color"), ("EMIT", "sRGB")):
		img = bpy.data.images.new("%s_%s" % (name, kind.lower()), size, size, alpha=False)
		img.colorspace_settings.name = colorspace
		node.image = img
		_select([high, low], low)
		if kind == "DIFFUSE":
			bake_set.use_pass_direct = False
			bake_set.use_pass_indirect = False
			bake_set.use_pass_color = True
		bpy.ops.object.bake(type=kind)
		images[kind] = img
		if out_dir and os.environ.get("VERGE_KEEP_BAKES"):
			img.filepath_raw = os.path.join(out_dir, img.name + ".png")
			img.file_format = "PNG"
			img.save()
	nt.nodes.remove(node)
	return images


def hide_material(name: str, images: dict):
	"""The baked hide as glTF carries it: colour, normal, roughness (green)
	and emission."""
	mat = bpy.data.materials.new("Hide")
	mat.use_nodes = True
	nt = mat.node_tree
	b = nt.nodes["Principled BSDF"]
	def tex(img, at):
		n = nt.nodes.new("ShaderNodeTexImage")
		n.image = img
		n.location = at
		return n
	nt.links.new(tex(images["DIFFUSE"], (-600, 300)).outputs[0], b.inputs["Base Color"])
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(tex(images["NORMAL"], (-600, -300)).outputs[0], nm.inputs["Color"])
	nt.links.new(nm.outputs[0], b.inputs["Normal"])
	# glTF reads roughness from green and metal from blue of one image.
	sep = nt.nodes.new("ShaderNodeSeparateColor")
	nt.links.new(tex(images["ROUGHNESS"], (-900, 0)).outputs[0], sep.inputs[0])
	nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
	b.inputs["Metallic"].default_value = 0.0
	nt.links.new(tex(images["EMIT"], (-600, -700)).outputs[0], b.inputs["Emission Color"])
	b.inputs["Emission Strength"].default_value = 1.0
	return mat


def game_material(name, mat):
	"""A hard part's material renamed for the surface the game dresses."""
	mat.name = name
	return mat


def build(look: str, out: str, render: str) -> None:
	kind, tris, size = LOOKS[look]
	mod, height, glow, back, belly = KINDS[kind]
	bpy.ops.wm.read_factory_settings(use_empty=True)
	arm, j = ckit.skeleton(height)
	arm_world = arm.matrix_world.copy()
	t0 = time.time()
	mats = materials(kind, "scaled", glow, back, belly)
	# The sculpt, full detail, and its hard parts built low.
	ckit.LOW = True
	module = importlib.import_module(mod)
	at = getattr(module, "SCULPT_AT", 1.6)
	parts = module.build(ckit.at_scale(j, height, at), kind, mats)
	ckit.grow(parts, height, at)
	# The sculpted skins are baked; fur locks, however many, stay a surface.
	skins = [p for p in parts if len(p.data.vertices) > 5000 and not p.data.materials[0].name.startswith("Fur")]
	hard = [p for p in parts if p not in skins]
	print(look, "sculpted", round(time.time() - t0, 1), flush=True)
	lows = []
	for high in skins:
		share = len(high.data.polygons) / sum(len(s.data.polygons) for s in skins)
		low = thin(high, int(tris * share))
		unwrap(low, UNWRAP.get(look, 60))
		images = bake(high, low, size, render, look + "_" + high.name)
		src = high.data.materials[0]
		low.data.materials.clear()
		low.data.materials.append(hide_material(src.name, images))
		low.data.materials[0].name = "Hide" if high is skins[0] else "Shell"
		lows.append(low)
		print(look, "baked", high.name, len(low.data.polygons), "tris", round(time.time() - t0, 1), flush=True)
	for high in skins:
		bpy.data.objects.remove(high)
	# Hard parts keep plain materials, one a surface the game dresses.
	surfaces = {"Bone": "Bone", "Eye": "Glow", "SoftGlow": "Glow", "SoftRear": "Soft", "Moss": "Moss", "Cap": "Cap",
			"Fin": "Fin", "Ice": "Ice", "Fur": "Fur", "ShellBits": "Bone", "Weak": "Weak", kind + "_hide": "Fin"}
	game = {}
	# Every part's surface first, by its draft material's name, before any
	# draft material is renamed out of the way below.
	bases = [p.data.materials[0].name.split(".")[0] for p in hard]
	for p, base in zip(hard, bases):
		surface = surfaces.get(base, "Bone")
		if surface not in game:
			# The draft's own material may hold the name: move it aside so
			# the surface is named exactly what the game looks up.
			taken = bpy.data.materials.get(surface)
			if taken is not None:
				taken.name = surface + "_draft"
			game[surface] = p.data.materials[0].copy()
			game[surface].name = surface
		p.data.materials[0] = game[surface]
	# One mesh: the hide first, then the hard parts.
	body = lows[0]
	_select(lows + hard, body)
	bpy.ops.object.join()
	body.name = look
	body.data.name = look
	# Put the mesh into the skeleton's own frame and the skeleton back as
	# Leela.glb has it, so the game hangs the mesh on its skeleton as it is.
	body.data.transform(arm_world.inverted() @ body.matrix_world)
	shipped = arm["as_shipped"]
	from mathutils import Matrix
	arm.matrix_world = Matrix([shipped[0:4], shipped[4:8], shipped[8:12], shipped[12:16]])
	bpy.context.view_layer.update()
	body.parent = arm
	body.matrix_parent_inverse.identity()
	body.matrix_basis.identity()
	mo = body.modifiers.new("Armature", "ARMATURE")
	mo.object = arm
	print(look, "triangles", sum(len(p.vertices) - 2 for p in body.data.polygons), "surfaces", len(body.data.materials), flush=True)
	if out:
		os.makedirs(out, exist_ok=True)
		_select([arm, body], body)
		bpy.ops.export_scene.gltf(filepath=os.path.join(out, look + ".glb"), export_format="GLB", use_selection=True,
				export_animations=False, export_skins=True, export_image_format="WEBP", export_image_quality=88,
				export_yup=True, export_apply=False, export_morph=False)
	if render:
		os.makedirs(render, exist_ok=True)
		bpy.context.view_layer.update()
		ckit.studio(samples=24)
		mid, size_ = ckit.frame_on([body])
		k = max(size_ / 2.8, 0.9 * height / 1.6)
		ckit.shoot(os.path.join(render, look + "_game.png"), (mid.x - 2.2 * k, mid.y - 3.4 * k, mid.z + 0.9 * k), tuple(mid), 45)


def main():
	a = ckit.args()
	looks = a.get("kinds", ",".join(LOOKS)).split(",")
	for look in looks:
		build(look, a.get("export", ""), a.get("render", ""))


if __name__ == "__main__":
	main()
