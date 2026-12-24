#!/usr/bin/env python3
"""Clouds for `assets/shaders/city_sky.gdshader`, out of a photographed sky.

    python3 tools/sky_clouds/make_clouds.py <sky_4k.hdr> <out.jpg>

Takes an all-round .hdr of nothing but sky (Poly Haven's "puresky" ones are
CC0) and keeps the half over the horizon with its colour and its sun taken
out: red is how much cloud stands there (cloud is grey where clear sky is
blue), green how light it is against what is round it. The shader lights them.
Needs numpy and Pillow.
"""
import sys

import numpy as np
from PIL import Image

# How far round a spot its light is weighed against (pixels of a 4k sky).
ROUND = 260
SHRINK = 8


def load_hdr(path):
    """A run-length coded Radiance .hdr as floats, height by width by rgb."""
    with open(path, "rb") as file:
        raw = file.read()
    size_at = raw.index(b"\n\n") + 2
    data_at = raw.index(b"\n", size_at)
    size = raw[size_at:data_at].split()
    high, wide = int(size[1]), int(size[3])
    data = np.frombuffer(raw, np.uint8)[data_at + 1:]
    rows = np.zeros((high, 4, wide), np.uint8)
    at = 0
    for y in range(high):
        at += 4
        for channel in range(4):
            row = rows[y, channel]
            x = 0
            while x < wide:
                run = int(data[at])
                if run > 128:
                    row[x:x + run - 128] = data[at + 1]
                    x += run - 128
                    at += 2
                else:
                    row[x:x + run] = data[at + 1:at + 1 + run]
                    x += run
                    at += 1 + run
    rows = rows.transpose(0, 2, 1)
    scale = np.ldexp(1.0, rows[..., 3].astype(int) - 136)
    return (rows[..., :3] * scale[..., None]).astype(np.float32)


def blur(image, reach):
    """A wide blur, worked out small, joined up round the sides."""
    high, wide = image.shape
    small = image.reshape(high // SHRINK, SHRINK, wide // SHRINK, SHRINK).mean((1, 3))
    small = np.concatenate([small[:, -64:], small, small[:, :64]], 1)
    small = np.pad(small, ((64, 64), (0, 0)), "edge")
    kernel = np.exp(-np.arange(-60, 61) ** 2 / (2 * (reach / SHRINK) ** 2))
    kernel /= kernel.sum()
    for axis in (1, 0):
        small = np.apply_along_axis(np.convolve, axis, small, kernel, "same")
    small = Image.fromarray(small[64:-64, 64:-64].astype(np.float32))
    return np.asarray(small.resize((wide, high), Image.BICUBIC))


def main():
    sky = load_hdr(sys.argv[1])
    sky = sky[:sky.shape[0] // 2] + 1e-5
    light = np.log(sky @ np.array([0.3, 0.59, 0.11], np.float32))
    grey = np.log(sky[..., 0] / sky[..., 2])
    low, high = np.percentile(grey, [8, 85])
    cover = np.clip((grey - low) / (high - low), 0, 1)
    light = np.clip(0.5 + (light - blur(light, ROUND)) * 0.55, 0, 1)
    out = np.stack([cover, light, np.zeros_like(cover)], -1)
    out = Image.fromarray((out * 255 + 0.5).astype(np.uint8))
    out.save(sys.argv[2], quality=92, subsampling=0)


if __name__ == "__main__":
    main()
