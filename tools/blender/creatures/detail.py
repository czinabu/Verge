"""The tiling detail the game lays over a baked hide up close
(`creature_baked.gdshader`): a normal map of pebbled scales, too fine for
the bake to carry.

  tools/blender/run.sh tools/blender/creatures/detail.py -- --out assets/characters/creatures/scales_normal.png
  tools/blender/run.sh tools/blender/creatures/detail.py -- --fur --out assets/characters/creatures/fur_normal.png
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def scales(size=512, cells=16, seed=7) -> np.ndarray:
	"""A tiling height field of rounded scales: one jittered point a cell,
	each pixel's height how far it is from the edge between its two nearest
	points, rounded over."""
	rng = np.random.default_rng(seed)
	pts = (np.arange(cells)[:, None, None] * 0 + rng.random((cells, cells, 2)) * 0.8 + 0.1)
	ys, xs = np.mgrid[0:size, 0:size] / size * cells
	cx = np.floor(xs).astype(int)
	cy = np.floor(ys).astype(int)
	d1 = np.full(xs.shape, 9.0)
	d2 = np.full(xs.shape, 9.0)
	for oy in (-1, 0, 1):
		for ox in (-1, 0, 1):
			nx = cx + ox
			ny = cy + oy
			p = pts[ny % cells, nx % cells]
			dx = nx + p[..., 0] - xs
			dy = ny + p[..., 1] - ys
			d = np.sqrt(dx * dx + dy * dy)
			d2 = np.where(d < d1, d1, np.minimum(d2, d))
			d1 = np.minimum(d1, d)
	edge = d2 - d1
	h = np.clip(edge / 0.7, 0.0, 1.0)
	return np.sin(h * np.pi * 0.5) ** 0.8


def strands(size=512, seed=11) -> np.ndarray:
	"""A tiling height field of fine hair lying one way: noise stretched
	long along the texture's V, so it reads as strands."""
	rng = np.random.default_rng(seed)
	out = np.zeros((size, size))
	for across, along, weight in ((128, 16, 0.6), (256, 32, 0.4)):
		g = rng.random((along, across))
		big = np.kron(g, np.ones((size // along, size // across)))
		# Soften along each strand so it fades in and out.
		big = (big + np.roll(big, size // along // 2, axis=0)) * 0.5
		out += weight * np.roll(big, int(rng.integers(0, size)), axis=0)
	return out


def to_normal(h: np.ndarray, strength: float) -> np.ndarray:
	gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
	gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
	n = np.stack([-gx, gy, np.ones_like(h)], axis=-1)
	n /= np.linalg.norm(n, axis=-1, keepdims=True)
	return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


if __name__ == "__main__":
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--out") + 1] if "--out" in argv else "/tmp/scales_normal.png"
	os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
	field = strands() if "--fur" in argv else scales()
	Image.fromarray(to_normal(field, 6.0 if "--fur" in argv else 10.0)).save(out)
	print("wrote", out)
