"""Draft renders of the sculpted wildlife (before any of it goes in the game).

  tools/blender/run.sh tools/blender/creatures/draft.py -- --kind stalker --style scaled --out /tmp/c
"""
import importlib
import os
import sys
import time

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ckit  # noqa: E402

MARSH = (0.5, 1.0, 0.65)
FROST = (0.45, 0.85, 1.0)
## kind: module, height (the skin's in Look.SKINS), glow, back, belly
KINDS = {
	"stalker": ("stalker", 1.6, MARSH, (0.045, 0.04, 0.025), (0.3, 0.26, 0.17)),
	"broodling": ("stalker", 0.9, MARSH, (0.08, 0.07, 0.05), (0.4, 0.36, 0.26)),
	"feral": ("stalker", 1.6, FROST, (0.32, 0.33, 0.35), (0.78, 0.78, 0.76)),
	"shellback": ("shellback", 1.6, MARSH, (0.06, 0.055, 0.04), (0.28, 0.24, 0.18)),
	"bloater": ("bloater", 2.1, MARSH, (0.07, 0.08, 0.04), (0.3, 0.27, 0.16)),
	"lurker": ("lurker", 1.4, MARSH, (0.03, 0.04, 0.03), (0.22, 0.21, 0.15)),
	"keeper": ("keeper", 2.4, MARSH, (0.05, 0.045, 0.04), (0.32, 0.27, 0.22)),
	"brood_mother": ("keeper", 3.4, MARSH, (0.06, 0.045, 0.045), (0.34, 0.27, 0.24)),
	"elder": ("shellback", 3.2, MARSH, (0.05, 0.05, 0.035), (0.26, 0.23, 0.17)),
	"matriarch": ("matriarch", 2.9, MARSH, (0.05, 0.058, 0.055), (0.2, 0.21, 0.19)),
	"drowned": ("lurker", 2.6, MARSH, (0.025, 0.035, 0.03), (0.2, 0.2, 0.15)),
}
def materials(kind, style, glow, back, belly) -> dict:
	hide_style = "wet" if kind == "bloater" else ("fur" if kind == "feral" else style)
	return {
	"hide": ckit.hide(kind + "_hide", back, belly, hide_style, glow, 0.04, veins=0.5 if kind == "bloater" else 0.0),
	"bone": ckit.bone_mat(),
	"glow": ckit.solid("Eye", glow, 0.05, 6.0),
	"glow_soft": ckit.solid("SoftGlow", tuple(0.6 * g for g in glow), 0.3, 1.0, 0.5),
	"weak": ckit.solid("Weak", tuple(0.6 * g for g in glow), 0.3, 1.0, 0.5),
	"soft": ckit.solid("SoftRear", (0.95, 0.66, 0.55), 0.4, 0.6, 0.6),
	"plate": ckit.hide(kind + "_plate", (0.035, 0.032, 0.025), (0.09, 0.08, 0.06), "plate", glow, 0.0, 0.35),
	"moss": ckit.hide("Moss", (0.06, 0.08, 0.03), (0.08, 0.1, 0.04), "fur", glow, 0.0, 2.0),
	"cap": ckit.solid("Cap", (0.2, 0.12, 0.14), 0.5),
	"fan": ckit.solid("Fin", (0.08, 0.07, 0.06), 0.45),
	"ice": ckit.solid("Ice", (0.55, 0.85, 1.0), 0.1, 1.5, 0.3),
	"fur": ckit.solid("Fur", tuple(b * 0.4 + f * 0.6 for b, f in zip(back, belly)), 0.9),
	"shell_bits": ckit.solid("ShellBits", (0.8, 0.82, 0.7), 0.35),
}


def main():
	a = ckit.args()
	kind = a.get("kind", "stalker")
	style = a.get("style", "scaled")
	out = a.get("out", "/tmp/creature")
	os.makedirs(out, exist_ok=True)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	mod, height, glow, back, belly = KINDS[kind]
	arm, j = ckit.skeleton(height)
	t0 = time.time()
	mats = materials(kind, style, glow, back, belly)
	module = importlib.import_module(mod)
	at = getattr(module, "SCULPT_AT", 1.6)
	parts = module.build(ckit.at_scale(j, height, at), kind, mats)
	ckit.grow(parts, height, at)
	for p in parts:
		ckit.bind(p, arm)
	print("built", kind, round(time.time() - t0, 1), "tris", sum(len(p.data.polygons) for p in parts), flush=True)
	ckit.studio(samples=int(a.get("samples", 32)))
	mid, size = ckit.frame_on(parts)
	k = max(size / 2.8, 0.9 * height / 1.6)
	tag = "%s_%s" % (kind, style)
	ckit.shoot(os.path.join(out, tag + "_front.png"), (-2.2 * k, mid.y - 3.4 * k, mid.z + 0.9 * k), (mid.x, mid.y - 0.2 * k, mid.z), 45)
	ckit.shoot(os.path.join(out, tag + "_side.png"), (-4.2 * k, mid.y, mid.z + 0.3 * k), (mid.x, mid.y, mid.z), 40)
	ckit.pose(arm, "Run", int(a.get("frame", 6)))
	ckit.shoot(os.path.join(out, tag + "_run.png"), (-3.0 * k, mid.y - 3.0 * k, mid.z + 0.7 * k), (mid.x, mid.y - 0.2 * k, mid.z), 40)


if __name__ == "__main__":
	main()
