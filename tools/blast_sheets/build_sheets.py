#!/usr/bin/env python3
"""The game's explosion and smoke pictures, simulated and drawn from code.

    pip install numpy scipy numba pillow
    python3 tools/blast_sheets/build_sheets.py [--only burst,shell,dirt,puff]
        [--grid 160] [--out assets/textures/fx]

Each explosion is a small gas simulation (a hot, expanding charge that
burns to smoke, rises and rolls over itself), filmed from the side into a
sheet of frames that `blast_book.gdshaderinc` plays on a card. Nothing here
comes from anyone else's footage. The sheets:

    burst.png   8 x 8 frames: a fireball rolling up into dark smoke
    shell.png   8 x 8 frames: a heavy shell, a taller, dirtier eruption
    dirt.png    8 x 4 frames: earth thrown up in spikes and falling back
    puff.png    4 x 4 stills: billows of smoke, all different

A texel is not a colour but what the shader needs to light it:
    R  how much light reaches it from above
    G  how much light reaches it from the right
    B  how hot it is (0 smoke, 1 white hot)
    A  how much it hides
"""
import argparse
import os

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import fft as sfft
from scipy.ndimage import gaussian_filter, zoom

CELL = 256
CPUS = os.cpu_count() or 4


# ---------------------------------------------------------- the simulation
# Arrays are [x, y, z], z up, on a box one unit wide with a floor at z = 0.
# Velocities sit on the cells' faces, everything else in their middles.

@njit(parallel=True, fastmath=True, cache=True)
def _carry(f, u, v, w, dt, ox, oy, oz):
    """`f` carried back along the flow for `dt` (in cells a second)."""
    nx, ny, nz = f.shape
    out = np.empty_like(f)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                i1, j1, k1 = min(i + 1, nx - 1), min(j + 1, ny - 1), min(k + 1, nz - 1)
                i0, j0, k0 = max(i - 1, 0), max(j - 1, 0), max(k - 1, 0)
                if ox:
                    a = u[i, j, k]
                    b = 0.25 * (v[i, j, k] + v[i, j1, k] + v[i0, j, k] + v[i0, j1, k])
                    c = 0.25 * (w[i, j, k] + w[i, j, k1] + w[i0, j, k] + w[i0, j, k1])
                elif oy:
                    a = 0.25 * (u[i, j, k] + u[i1, j, k] + u[i, j0, k] + u[i1, j0, k])
                    b = v[i, j, k]
                    c = 0.25 * (w[i, j, k] + w[i, j, k1] + w[i, j0, k] + w[i, j0, k1])
                elif oz:
                    a = 0.25 * (u[i, j, k] + u[i1, j, k] + u[i, j, k0] + u[i1, j, k0])
                    b = 0.25 * (v[i, j, k] + v[i, j1, k] + v[i, j, k0] + v[i, j1, k0])
                    c = w[i, j, k]
                else:
                    a = 0.5 * (u[i, j, k] + u[i1, j, k])
                    b = 0.5 * (v[i, j, k] + v[i, j1, k])
                    c = 0.5 * (w[i, j, k] + w[i, j, k1])
                x = min(max(i - a * dt, 0.0), nx - 1.001)
                y = min(max(j - b * dt, 0.0), ny - 1.001)
                z = min(max(k - c * dt, 0.0), nz - 1.001)
                p, q, r = int(x), int(y), int(z)
                fx, fy, fz = x - p, y - q, z - r
                lo = (f[p, q, r] * (1 - fx) + f[p + 1, q, r] * fx) * (1 - fy) + (f[p, q + 1, r] * (1 - fx) + f[p + 1, q + 1, r] * fx) * fy
                hi = (f[p, q, r + 1] * (1 - fx) + f[p + 1, q, r + 1] * fx) * (1 - fy) + (f[p, q + 1, r + 1] * (1 - fx) + f[p + 1, q + 1, r + 1] * fx) * fy
                out[i, j, k] = lo * (1 - fz) + hi * fz
    return out


@njit(parallel=True, fastmath=True, cache=True)
def _sharpen(f, back, once):
    """MacCormack's correction, held to what the flow could have brought."""
    out = np.empty_like(f)
    nx, ny, nz = f.shape
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                want = once[i, j, k] + 0.5 * (f[i, j, k] - back[i, j, k])
                lo = hi = once[i, j, k]
                for a, b, c in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
                    p, q, r = i + a, j + b, k + c
                    if 0 <= p < nx and 0 <= q < ny and 0 <= r < nz:
                        s = once[p, q, r]
                        lo = min(lo, s)
                        hi = max(hi, s)
                out[i, j, k] = min(max(want, lo), hi)
    return out


def carry(f, u, v, w, dt, face=(0, 0, 0), sharp=False):
    once = _carry(f, u, v, w, dt, *face)
    if not sharp:
        return once
    return _sharpen(f, _carry(once, u, v, w, -dt, *face), once)


@njit(parallel=True, fastmath=True, cache=True)
def _swirl(u, v, w, eps, dt):
    """Gives back the small eddies the grid smears away (vorticity confinement)."""
    nx, ny, nz = u.shape
    ox, oy, oz = np.zeros_like(u), np.zeros_like(u), np.zeros_like(u)
    m = np.zeros_like(u)
    for i in prange(1, nx - 1):
        for j in range(1, ny - 1):
            for k in range(1, nz - 1):
                ox[i, j, k] = 0.5 * ((w[i, j + 1, k] - w[i, j - 1, k]) - (v[i, j, k + 1] - v[i, j, k - 1]))
                oy[i, j, k] = 0.5 * ((u[i, j, k + 1] - u[i, j, k - 1]) - (w[i + 1, j, k] - w[i - 1, j, k]))
                oz[i, j, k] = 0.5 * ((v[i + 1, j, k] - v[i - 1, j, k]) - (u[i, j + 1, k] - u[i, j - 1, k]))
                m[i, j, k] = np.sqrt(ox[i, j, k] ** 2 + oy[i, j, k] ** 2 + oz[i, j, k] ** 2)
    for i in prange(2, nx - 2):
        for j in range(2, ny - 2):
            for k in range(2, nz - 2):
                a = m[i + 1, j, k] - m[i - 1, j, k]
                b = m[i, j + 1, k] - m[i, j - 1, k]
                c = m[i, j, k + 1] - m[i, j, k - 1]
                n = np.sqrt(a * a + b * b + c * c) + 1e-4
                a, b, c = a / n, b / n, c / n
                u[i, j, k] += dt * eps * (b * oz[i, j, k] - c * oy[i, j, k])
                v[i, j, k] += dt * eps * (c * ox[i, j, k] - a * oz[i, j, k])
                w[i, j, k] += dt * eps * (a * oy[i, j, k] - b * ox[i, j, k])


class Gas:
    def __init__(self, n, tall):
        self.n, self.nz = n, int(n * tall)
        s = (n, n, self.nz)
        self.u, self.v, self.w = (np.zeros(s, np.float32) for _ in range(3))
        self.smoke, self.heat = np.zeros(s, np.float32), np.zeros(s, np.float32)
        kx = 2 - 2 * np.cos(2 * np.pi * np.fft.fftfreq(n))
        ky = 2 - 2 * np.cos(2 * np.pi * np.fft.rfftfreq(n))
        kz = 2 - 2 * np.cos(np.pi * np.arange(self.nz) / self.nz)
        lap = kx[:, None, None] + ky[None, :, None] + kz[None, None, :]
        lap[0, 0, 0] = 1.0
        self.inv = (1.0 / lap).astype(np.float32)

    def project(self, swell):
        """Makes the flow swell by `swell` (a cell's share a second) and no more."""
        u, v, w = self.u, self.v, self.w
        w[:, :, 0] = 0.0
        div = np.roll(u, -1, 0) - u + np.roll(v, -1, 1) - v
        div[:, :, :-1] += w[:, :, 1:] - w[:, :, :-1]
        div[:, :, -1] -= w[:, :, -1]
        div -= swell
        h = sfft.dct(div, 2, axis=2, workers=CPUS)
        h = sfft.rfftn(h, axes=(0, 1), workers=CPUS)
        p = sfft.irfftn(-h * self.inv, s=(self.n, self.n), axes=(0, 1), workers=CPUS)
        p = sfft.idct(p, 2, axis=2, workers=CPUS).astype(np.float32)
        u -= p - np.roll(p, 1, 0)
        v -= p - np.roll(p, 1, 1)
        w[:, :, 1:] -= p[:, :, 1:] - p[:, :, :-1]

    def step(self, dt, lift, cool, soot, swell, eddies, drag, fade):
        n = self.n
        u, v, w = self.u, self.v, self.w
        self.u = carry(u, u, v, w, dt, (1, 0, 0), True)
        self.v = carry(v, u, v, w, dt, (0, 1, 0), True)
        self.w = carry(w, u, v, w, dt, (0, 0, 1), True)
        self.smoke = carry(self.smoke, u, v, w, dt, sharp=True)
        self.heat = carry(self.heat, u, v, w, dt, sharp=True)
        # It burns down to smoke, fastest where it is hottest, and rises.
        lost = np.minimum(self.heat, cool * dt * (0.25 + self.heat ** 2))
        self.heat -= lost
        self.smoke += lost * soot
        self.smoke *= 1.0 - fade * dt
        self.w[:, :, 1:] += dt * lift * n * 0.5 * (self.heat[:, :, 1:] + self.heat[:, :, :-1])
        _swirl(self.u, self.v, self.w, eddies, dt)
        for f in (self.u, self.v, self.w):
            f *= 1.0 - drag * dt
        self.project(swell * np.minimum(self.heat, 1.5))


def lumps(rng, shape, count, spread, size, squash=1.0, high=0.0):
    """A charge: a heap of uneven balls round the middle of the floor."""
    n, _, nz = shape
    x, y, z = np.meshgrid((np.arange(n) + 0.5) / n - 0.5, (np.arange(n) + 0.5) / n - 0.5, (np.arange(nz) + 0.5) / n, indexing="ij", sparse=True)
    out = np.zeros(shape, np.float32)
    for i in range(count):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        d *= spread * rng.random() ** 0.5
        r = size * rng.uniform(0.6, 1.25)
        q = (x - d[0]) ** 2 + (y - d[1]) ** 2 + ((z - high - abs(d[2]) * squash) / 1.0) ** 2
        out = np.maximum(out, np.clip(1.6 - q / (r * r) * 1.6, 0, 1).astype(np.float32))
    return out


def ball(rng, shape, count, spread, size, high):
    """A charge that hangs in the air at `high`, heaped the same all round."""
    n, _, nz = shape
    x, y, z = np.meshgrid((np.arange(n) + 0.5) / n - 0.5, (np.arange(n) + 0.5) / n - 0.5, (np.arange(nz) + 0.5) / n - high, indexing="ij", sparse=True)
    out = np.zeros(shape, np.float32)
    for i in range(count):
        d = rng.normal(size=3)
        d *= spread * rng.random() ** 0.4 / np.linalg.norm(d)
        r = size * rng.uniform(0.6, 1.25)
        q = (x - d[0]) ** 2 + (y - d[1]) ** 2 + (z - d[2]) ** 2
        out = np.maximum(out, np.clip(1.6 - q / (r * r) * 1.6, 0, 1).astype(np.float32))
    return out


def grain(rng, shape, scales):
    out = np.zeros(shape, np.float32)
    for s, a in scales:
        f = gaussian_filter(rng.normal(size=shape).astype(np.float32), s, mode="wrap")
        out += a * f / f.std()
    return out


# ------------------------------------------------------------- the filming

@njit(parallel=True, fastmath=True, cache=True)
def _film(smoke, heat, thick, glow_thick, shade):
    """Seen from -y: (light from above, light from +x, heat, cover)."""
    nx, ny, nz = smoke.shape
    top = np.empty_like(smoke)
    side = np.empty_like(smoke)
    for j in prange(ny):
        for i in range(nx):
            s = 0.0
            for k in range(nz - 1, -1, -1):
                s += (smoke[i, j, k] + 0.3 * heat[i, j, k]) * shade
                top[i, j, k] = np.exp(-s)
        for k in range(nz):
            s = 0.0
            for i in range(nx - 1, -1, -1):
                s += (smoke[i, j, k] + 0.3 * heat[i, j, k]) * shade
                side[i, j, k] = np.exp(-s)
    out = np.zeros((nx, nz, 4), np.float32)
    for i in prange(nx):
        for k in range(nz):
            left = 1.0
            r = g = b = 0.0
            for j in range(ny):
                d = smoke[i, j, k] * thick + heat[i, j, k] * glow_thick
                if d < 1e-5:
                    continue
                a = left * (1.0 - np.exp(-d))
                r += a * top[i, j, k]
                g += a * side[i, j, k]
                b += a * min(heat[i, j, k], 1.0)
                left -= a
                if left < 0.004:
                    break
            c = 1.0 - left
            out[i, k, 3] = c
            if c > 1e-4:
                out[i, k, 0], out[i, k, 1], out[i, k, 2] = r / c, g / c, b / c
    return out


def still(gas, thick, glow_thick, shade, foot=0.0):
    """One frame, `CELL` square, its edges faded so no card shows its border."""
    k = 128.0 / gas.n
    f = _film(gas.smoke, gas.heat, thick * k, glow_thick * k, shade * k)
    f = f.transpose(1, 0, 2)[::-1]
    f = fit(f)
    if foot > 0.0:
        # One that hangs in the air has nothing to stand on: its tail thins out.
        f[..., 3] *= np.clip(np.linspace(1, 0, CELL) / foot, 0, 1)[:, None] ** 1.5
    return f


def fit(f):
    h, w = f.shape[:2]
    pre = f.copy()
    pre[..., :3] *= pre[..., 3:]
    big = np.stack([zoom(pre[..., c], (CELL / h, CELL / w), order=3) for c in range(4)], -1)
    a = np.clip(big[..., 3:], 0, 1)
    big[..., :3] = np.where(a > 0.004, big[..., :3] / np.maximum(a, 0.004), 0.5 * (a > 1))
    x = np.linspace(-1, 1, CELL)[None, :]
    y = np.linspace(-1, 1, CELL)[:, None]
    edge = np.clip((1 - np.abs(x)) / 0.12, 0, 1) * np.clip((1 + y) / 0.12, 0, 1)
    big[..., 3] = a[..., 0] * edge * edge * (3 - 2 * edge)
    return np.clip(big, 0, 1)


def sheet(frames, across, path):
    down = len(frames) // across
    out = np.zeros((down * CELL, across * CELL, 4), np.float32)
    for i, f in enumerate(frames):
        # What a clear texel holds still bleeds into its neighbours: fill it
        # with the frame's own light rather than black.
        c = f.copy()
        solid = c[..., 3] > 0.02
        if solid.any():
            for ch in range(2):
                c[..., ch][~solid] = c[..., ch][solid].mean()
        y, x = (i // across) * CELL, (i % across) * CELL
        out[y:y + CELL, x:x + CELL] = c
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(path)
    print("saved", path, out.shape, round(os.path.getsize(path) / 1e6, 2), "MB", flush=True)


# -------------------------------------------------------------- the sheets

def stir(gas, rng, how, scales):
    """Sets the gas churning, so it breaks into billows rather than one smooth ball."""
    for f in (gas.u, gas.v, gas.w):
        f += grain(rng, f.shape, scales) * how * gas.n
    gas.project(0.0)


def burst(n, rng):
    gas = Gas(n, 1.0)
    charge = ball(rng, gas.smoke.shape, 34, 0.092, 0.041, 0.36)
    rough = grain(rng, gas.smoke.shape, [(n / 30, 1.0), (n / 70, 0.8)])
    gas.heat = np.clip(charge * (1.15 + 0.4 * rough), 0, 1.8)
    gas.smoke = charge * np.clip(0.7 - 0.6 * rough, 0.1, 2.0)
    stir(gas, rng, 0.22, [(n / 22, 1.0), (n / 50, 0.6)])
    frames, t, dt = [], 0.0, 1 / 80
    for frame in range(64):
        for _ in range(2):
            push = 37.0 * np.exp(-t * 15.0)
            gas.step(dt, 1.5, 1.35, 2.2, push, 9.5, 1.2, 0.05 + 0.5 * max(0, t - 0.9))
            t += dt
        frames.append(still(gas, 0.30, 0.30, 0.09, 0.22))
    return frames


def shell(n, rng):
    gas = Gas(n, 1.0)
    shape = gas.smoke.shape
    charge = lumps(rng, shape, 30, 0.095, 0.042, 1.5, 0.03)
    rough = grain(rng, shape, [(n / 30, 1.0), (n / 70, 0.8)])
    gas.heat = np.clip(charge * (1.2 + 0.4 * rough), 0, 1.8)
    # The dirt it stands in goes up with it.
    gas.smoke = np.clip(lumps(rng, shape, 40, 0.15, 0.04, 0.5, 0.0) * (1.0 + 0.5 * rough), 0, 1.8)
    stir(gas, rng, 0.2, [(n / 22, 1.0), (n / 50, 0.6)])
    gas.w += charge * n * 1.5
    frames, t, dt = [], 0.0, 1 / 80
    for frame in range(64):
        for _ in range(2):
            push = 47.0 * np.exp(-t * 16.0)
            gas.step(dt, 2.3, 1.7, 2.6, push, 9.5, 1.2, 0.03 + 0.3 * max(0, t - 0.9))
            t += dt
        frames.append(still(gas, 0.32, 0.26, 0.09))
    return frames


def puff(n, rng):
    """Sixteen billows, each a thick warm cloud left to roll over itself."""
    frames = []
    n = max(64, int(n * 0.75))
    for i in range(16):
        gas = Gas(n, 1.0)
        shape = gas.smoke.shape
        body = ball(rng, shape, 30, 0.2, 0.085, 0.42)
        rough = grain(rng, shape, [(n / 20, 1.0), (n / 45, 0.7)])
        gas.smoke = np.clip(body * (1.0 + 0.4 * rough), 0, 1.8)
        gas.heat = gas.smoke * 0.55
        stir(gas, rng, 0.17, [(n / 20, 1.0), (n / 45, 0.6)])
        for _ in range(26):
            gas.step(1 / 60, 1.3, 0.3, 0.4, 2.2, 10.0, 0.8, 0.0)
        gas.heat[:] = 0.0
        # Framed on its own middle.
        weight = gas.smoke.sum((0, 1))
        mid = (weight * np.arange(shape[2])).sum() / weight.sum()
        gas.smoke = np.roll(gas.smoke, int(shape[2] / 2 - mid), 2)
        f = still(gas, 0.17, 0.0, 0.11)
        x = np.linspace(-1, 1, CELL)
        r = np.hypot(x[None, :], x[:, None])
        f[..., 3] *= np.clip((1 - r) / 0.2, 0, 1)
        frames.append(f)
    return frames


def dirt(n, rng):
    """Earth in spikes: clods and grit on their own arcs, dragged by the air."""
    count = 260000
    jets = 46
    way = rng.normal(size=(jets, 3))
    way[:, 2] = np.abs(way[:, 2]) * 1.6 + 1.3
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    power = rng.uniform(0.55, 1.15, jets)
    j = rng.integers(0, jets, count)
    speed = power[j] * rng.random(count) ** 0.55
    vel = (way[j] + rng.normal(size=(count, 3)) * 0.05 * (1.25 - speed[:, None] * 0.6)) * speed[:, None] * 2.15
    pos = rng.normal(size=(count, 3)) * 0.012
    pos[:, 2] = np.abs(pos[:, 2])
    grit = rng.random(count)
    drag = 1.0 + 3.0 * grit ** 2
    frames = []
    dt = 1 / 60
    foot = np.clip((CELL * 2 - 1 - np.arange(CELL * 2)) / 44.0, 0, 1)[:, None] ** 0.7
    for frame in range(32):
        for _ in range(3):
            vel *= (1 - drag * dt)[:, None]
            vel[:, 2] -= 2.3 * dt
            pos += vel * dt
        up = pos[:, 2] > -0.01
        x = (pos[:, 0] * 0.95 + 0.5) * CELL * 2
        y = (1 - pos[:, 2] * 0.95 - 0.03) * CELL * 2
        ok = up & (x > 1) & (x < CELL * 2 - 2) & (y > 1) & (y < CELL * 2 - 2)
        heavy = grit < 0.012
        fine, _, _ = np.histogram2d(y[ok], x[ok], bins=CELL * 2, range=[[0, CELL * 2]] * 2)
        clod, _, _ = np.histogram2d(y[ok & heavy], x[ok & heavy], bins=CELL * 2, range=[[0, CELL * 2]] * 2)
        age = frame / 31
        mist = gaussian_filter(fine, 1.2 + 5.0 * age) * 0.55 + gaussian_filter(fine, 0.7) * 0.25
        cover = 1 - np.exp(-(mist * 0.75 + gaussian_filter(clod, 1.3) * 9.0))
        wide = gaussian_filter(mist, 5.0)
        light = 0.35 + 0.65 * np.exp(-np.cumsum(wide, 0) * 0.006)
        right = np.exp(-np.cumsum(wide[:, ::-1], 1)[:, ::-1] * 0.006)
        f = np.stack([light, right, np.zeros_like(light), cover * foot * (1 - max(0, age - 0.55) / 0.45) ** 1.2], -1).astype(np.float32)
        frames.append(fit(f))
    return frames


SHEETS = {"burst": (burst, 8, 3), "shell": (shell, 8, 5), "dirt": (dirt, 8, 7), "puff": (puff, 4, 9)}

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--only", default=",".join(SHEETS))
    ap.add_argument("--grid", type=int, default=160)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "../../assets/textures/fx"))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for name in args.only.split(","):
        make, across, seed = SHEETS[name]
        sheet(make(args.grid, np.random.default_rng(seed)), across, os.path.join(args.out, name + ".png"))
