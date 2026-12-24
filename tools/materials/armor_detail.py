"""Makes `assets/textures/gear/armor_detail.png`, the fine grain all worn
gear shares (`assets/shaders/armor_surface.gdshaderinc`): five squares side
by side that tile, read as a texture array.

  python3 tools/materials/armor_detail.py [out.png]

The squares, in the shader's order: painted plate, bare metal, woven nylon,
strap webbing, rubber. The first two are made here with the guns' own tools
(`gun_detail.py`), the rest from the finishes' maps
(`assets/textures/gear/<finish>/`). Red and green are the surface's lean (a
normal map's X and Y, OpenGL), blue its shade (0.5 on average), alpha the
noise that decides where a finish has worn through (spread evenly from 0 to
1, so a threshold of 0.3 takes three tenths of it).
"""

import os
import sys

import numpy as np
from PIL import Image

import gun_detail as gun

HERE = os.path.dirname(os.path.abspath(__file__))
GEAR = os.path.join(HERE, "../../assets/textures/gear")
N = gun.N


def paint() -> np.ndarray:
	"""A sprayed coat: faint orange peel, soft dents, a few hairline scratches."""
	cut = gun.scratches(26, (0.05, 0.3), 1.2)
	deep = gun.scratches(5, (0.08, 0.25), 0.7)
	peel = gun.noise(22, 55)
	dents = np.minimum(gun.noise(3, 11) + 1.3, 0.0)
	chips = gun.noise(4, 60) + 0.5 * gun.noise(40, 160)
	return gun.square(peel * 0.35 - cut * 1.2 - deep * 2.4 + dents * 2.0, 0.07,
			0.5 + gun.noise(2, 6) * 0.03 + gun.noise(60, 200) * 0.02 + cut * 0.13 + deep * 0.2, chips)


def metal() -> np.ndarray:
	"""Steel rubbed bright: brushed one way, scratched the others."""
	brushed = gun.noise(20, 230, 12.0)
	cut = gun.scratches(60, (0.06, 0.4), 0.7)
	return gun.square(brushed * 0.3 - cut * 1.6, 0.09, 0.5 + brushed * 0.06 + gun.noise(2, 9) * 0.05 + cut * 0.2,
			gun.noise(3, 60) + brushed * 0.3)


def cloth(finish: str, contrast: float) -> np.ndarray:
	"""A woven or moulded finish's own maps, its worn places soft."""
	def read(name: str) -> np.ndarray:
		image = Image.open(os.path.join(GEAR, finish, name)).convert("RGB")
		return np.asarray(image.resize((N, N), Image.LANCZOS), np.float64) / 255.0
	shade = read("Color.png").mean(-1)
	lean = read("NormalGL.png")
	worn = gun.even(gun.noise(2, 16) + 0.5 * gun.noise(30, 120))
	shade = np.clip(0.5 + (shade / shade.mean() - 1.0) * contrast, 0, 1)
	return np.stack([lean[..., 0], lean[..., 1], shade, worn], -1)


def main() -> None:
	path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(GEAR, "armor_detail.png")
	sheet = np.concatenate([paint(), metal(), cloth("fabric", 0.5), cloth("webbing", 0.5), cloth("rubber", 0.5)], 1)
	Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path)


if __name__ == "__main__":
	main()
