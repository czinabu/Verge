#!/usr/bin/env python3
"""Makes the stains `SurfaceDetail` lays on floors and walls as decals:
scorch, oil, rust and soot runs, and skid marks. Everything is drawn from
code with a fixed seed, so the pictures are the project's own (CC0).

Each picture is a colour with its strength in alpha; the oil's gloss has a
second one (`oil_orm`: shading, roughness and metal in red, green and blue).

    python3 tools/stains/make_stains.py [out_dir]

Needs numpy and Pillow. Godot must import the folder afterwards."""

import os
import sys

import numpy as np
from PIL import Image

SIZE = 512


def noise(rng, cells_x, cells_y, octaves=5):
    """Smooth noise, 0 to 1, that starts at `cells` lumps across."""
    total = np.zeros((SIZE, SIZE))
    weight = 1.0
    for _ in range(octaves):
        grid = (rng.random((max(cells_y, 2), max(cells_x, 2))) * 255).astype(np.uint8)
        layer = Image.fromarray(grid).resize((SIZE, SIZE), Image.BICUBIC)
        total += np.asarray(layer, dtype=float) / 255.0 * weight
        weight *= 0.55
        cells_x = min(cells_x * 2, SIZE)
        cells_y = min(cells_y * 2, SIZE)
    low, high = np.percentile(total, [1, 99])
    return np.clip((total - low) / (high - low), 0, 1)


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def frame():
    """Fades the picture out before its border, so no decal shows its box."""
    axis = np.abs(np.linspace(-1, 1, SIZE))
    edge = 1 - step(0.84, 0.99, axis)
    return edge[None, :] * edge[:, None]


def save(out, name, colour, alpha):
    alpha = np.clip(alpha, 0, 1) * frame()
    picture = np.dstack([np.broadcast_to(c, alpha.shape) for c in colour] + [alpha])
    Image.fromarray((np.clip(picture, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(out, name + ".png"))


def polar():
    axis = np.linspace(-1, 1, SIZE)
    x, y = np.meshgrid(axis, axis)
    return np.hypot(x, y), np.arctan2(y, x)


def scorch(out, rng):
    """A blast's burn: black in the middle, thrown out in uneven tongues."""
    radius, angle = polar()
    turn = ((angle / (2 * np.pi) + 0.5) * SIZE).astype(int) % SIZE
    spokes = np.interp(np.arange(SIZE), np.linspace(0, SIZE, 47), np.append(p := rng.random(46), p[0]))
    fine = np.interp(np.arange(SIZE), np.linspace(0, SIZE, 131), np.append(q := rng.random(130), q[0]))
    reach = 0.6 + 0.2 * spokes[turn] + 0.08 * fine[turn]
    grit = noise(rng, 7, 7)
    burn = 1 - step(0.2, 1.0, radius / reach + (grit - 0.5) * 0.75)
    core = 1 - step(0.0, 0.5, radius + (grit - 0.5) * 0.2)
    grey = 0.018 + 0.05 * grit * (1 - core)
    # The very middle is burnt clean: paler, scoured grit.
    grey = grey + 0.07 * (1 - step(0.02, 0.16, radius)) * grit
    save(out, "scorch", (grey * 1.1, grey, grey * 0.94), burn * (0.72 + 0.28 * grit))


def oil(out, rng):
    """A dark leak on a floor: a pool, smaller drips round it, a dull halo."""
    lumps = noise(rng, 4, 4)
    radius, _ = polar()
    pool = step(0.02, 0.1, 0.46 - radius + (lumps - 0.5) * 0.55)
    halo = step(0.0, 0.42, 0.62 - radius + (lumps - 0.5) * 0.5)
    drips = np.zeros((SIZE, SIZE))
    axis = np.linspace(-1, 1, SIZE)
    x, y = np.meshgrid(axis, axis)
    for _ in range(26):
        away = rng.uniform(0.35, 0.8)
        way = rng.uniform(0, 2 * np.pi)
        size = rng.uniform(0.008, 0.045)
        far = np.hypot(x - np.cos(way) * away, y - np.sin(way) * away)
        drips = np.maximum(drips, 1 - step(size * 0.7, size, far))
    wet = np.maximum(pool, drips)
    grey = 0.02 + 0.02 * lumps
    save(out, "oil", (grey * 1.15, grey, grey * 0.85), np.maximum(wet * 0.9, halo * 0.42))
    rough = 0.72 - 0.58 * wet + 0.08 * lumps
    orm = np.dstack([np.ones_like(rough), rough, np.zeros_like(rough)])
    Image.fromarray((np.clip(orm, 0, 1) * 255).astype(np.uint8), "RGB").save(os.path.join(out, "oil_orm.png"))


def runs(rng, count):
    """Streaks running down from the top edge, each its own length."""
    total = np.zeros((SIZE, SIZE))
    down = np.linspace(0, 1, SIZE)[:, None]
    across = np.linspace(0, 1, SIZE)[None, :]
    sway = (noise(rng, 3, 6, 3) - 0.5) * 0.025
    for _ in range(count):
        at = rng.uniform(0.1, 0.9)
        wide = rng.uniform(0.006, 0.035)
        long = rng.uniform(0.35, 1.0)
        strong = rng.uniform(0.35, 1.0)
        body = np.exp(-(((across + sway - at) / (wide * (1 - 0.45 * down))) ** 2))
        total = np.maximum(total, body * strong * (1 - step(long * 0.45, long, down)))
    return total


def leak(out, rng, name, dark, light):
    """What rain and leaks wash down a wall from a ledge, a pipe or a bolt."""
    grit = noise(rng, 24, 8)
    streaks = runs(rng, 34)
    down = np.linspace(0, 1, SIZE)[:, None]
    band = (1 - step(0.0, 0.3, down + (grit - 0.5) * 0.25)) * 0.65
    alpha = np.maximum(streaks, band) * (0.6 + 0.4 * grit)
    colour = [d + (l - d) * grit for d, l in zip(dark, light)]
    save(out, name, colour, alpha * 0.85)


def skid(out, rng):
    """Two tyre tracks across a hard floor, worn through in places."""
    across = np.linspace(-1, 1, SIZE)[None, :]
    down = np.linspace(-1, 1, SIZE)[:, None]
    bend = 0.1 * down ** 2
    worn = noise(rng, 20, 5)
    alpha = np.zeros((SIZE, SIZE))
    for middle in (-0.52, 0.42):
        off = np.abs(across - middle - bend)
        tread = 1 - step(0.1, 0.135, off)
        groove = 1 - 0.5 * (np.abs(np.sin(off * 95)) < 0.3)
        alpha = np.maximum(alpha, tread * groove)
    alpha *= step(0.18, 0.62, worn) * (1 - step(0.55, 1.0, np.abs(down)))
    save(out, "skid", (0.03, 0.028, 0.026), alpha * 0.8)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "../../assets/textures/stains")
    os.makedirs(out, exist_ok=True)
    scorch(out, np.random.default_rng(11))
    oil(out, np.random.default_rng(12))
    leak(out, np.random.default_rng(13), "rust", (0.13, 0.045, 0.015), (0.3, 0.12, 0.045))
    leak(out, np.random.default_rng(14), "soot", (0.012, 0.011, 0.01), (0.05, 0.045, 0.04))
    skid(out, np.random.default_rng(15))


if __name__ == "__main__":
    main()
