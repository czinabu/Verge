"""Makes `assets/textures/gear/gun_detail.png`, the fine grain every gun of
ours shares (`assets/shaders/gun_surface.gdshader`): four squares side by
side that tile, each about `gun_surface`'s `tile` metres across.

  python3 tools/materials/gun_detail.py [out.png]

The squares, in the shader's order: brushed metal, stippled polymer, smooth
paint, pitted scrap. Red and green are the surface's lean (a normal map's X
and Y, OpenGL), blue its shade (0.5 on average, dark in a pit or scratch),
alpha the noise that decides where a finish has worn through (spread evenly
from 0 to 1, so a threshold of 0.3 takes three tenths of it).
"""

import os
import sys

import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(7)
fy = np.fft.fftfreq(N)[:, None] * N
fx = np.fft.fftfreq(N)[None, :] * N


def noise(low: float, high: float, stretch: float = 1.0) -> np.ndarray:
	"""Noise that tiles, of waves between `low` and `high` to a square;
	`stretch` over 1 draws it out along U."""
	r = np.sqrt((fx * stretch) ** 2 + fy ** 2)
	band = np.exp(-(r / high) ** 2) * (1.0 - np.exp(-(r / low) ** 2))
	out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * band).real
	return out / out.std()


def even(v: np.ndarray) -> np.ndarray:
	"""The same picture with every shade as common as the next, 0 to 1."""
	rank = np.empty(N * N)
	rank[np.argsort(v, axis=None)] = np.arange(N * N)
	return (rank / (N * N - 1)).reshape(N, N)


def scratches(count: int, long: tuple, lean: float) -> np.ndarray:
	"""Fine scratches, mostly along U, that carry on over the edges. 0 to 1."""
	out = np.zeros((N, N))
	for _ in range(count):
		x, y = rng.random(2) * N
		turn = rng.normal(0.0, lean)
		size = rng.uniform(*long) * N
		t = np.arange(0.0, size, 0.5)
		bow = rng.normal(0.0, 0.05)
		px, py = x + np.cos(turn) * t, y + np.sin(turn) * t + bow * t * t / size
		deep = rng.uniform(0.35, 1.0) * np.sin(np.pi * t / size) ** 0.5
		ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
		f = py - iy
		np.maximum.at(out, (iy % N, ix % N), deep * (1 - f))
		np.maximum.at(out, ((iy + 1) % N, ix % N), deep * f)
	return out


def square(height: np.ndarray, bump: float, shade: np.ndarray, worn: np.ndarray) -> np.ndarray:
	gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * bump
	gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * bump
	up = 1.0 / np.sqrt(gx ** 2 + gy ** 2 + 1.0)
	shade = np.clip(shade - shade.mean() + 0.5, 0, 1)
	return np.stack([0.5 - 0.5 * gx * up, 0.5 + 0.5 * gy * up, shade, even(worn)], -1)


def main() -> None:
	path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)),
			"../../assets/textures/gear/gun_detail.png")
	chips = noise(3, 60) + 0.55 * noise(40, 170)
	brushed = noise(20, 230, 14.0)
	cut = scratches(70, (0.06, 0.5), 0.35)
	metal = square(brushed * 0.35 - cut * 2.0, 0.10, 0.5 + brushed * 0.075 + noise(2, 9) * 0.05 + cut * 0.25,
			chips + brushed * 0.35)
	grain = noise(60, 125)
	bumps = np.clip(grain, -0.6, 1.6)
	polymer = square(bumps, 0.22, 0.5 + bumps * 0.08 + noise(2, 5) * 0.02, chips + grain * 0.3)
	cut = scratches(38, (0.04, 0.28), 0.9)
	peel = noise(18, 45)
	paint = square(peel * 0.5 - cut * 1.6, 0.06, 0.5 + noise(2, 5) * 0.022 + noise(60, 200) * 0.03 - cut * 0.25, chips)
	rough = noise(12, 160) + 0.7 * noise(4, 26)
	pits = np.minimum(rough + 0.6, 0.0)
	scrap = square(pits + rough * 0.18, 0.30, 0.5 + rough * 0.085 + noise(2, 7) * 0.07, chips * 0.6 + rough)
	sheet = np.concatenate([metal, polymer, paint, scrap], 1)
	Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path)


if __name__ == "__main__":
	main()
